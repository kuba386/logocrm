-- =============================================================================
-- 0113_rls_initplan.sql — сессионные функции в политиках RLS: один раз на запрос
--
-- Повод (прод, 02.12.2026): политики вызывают current_center(), my_role()
-- (→ role_in, поиск в memberships) и др. на КАЖДОЙ строке. Под сессией
-- владельца kadamlogo select count(*) from subscriptions — 85–90 мс на 118
-- строк, то же условие с (select …) — 0,5–1,2 мс. student_balance — 240–265
-- мс, дашборд — 3,3 с. Advisor auth_rls_initplan этого не видит: он ловит
-- только прямые auth.*, а у нас проверки в своих функциях.
--
-- Решения (ревью архитектора плана: 7 дыр — все закрыты):
--   Р1. Обёртка (SELECT f()) — InitPlan: значение считается один раз за
--       выполнение плана. Функции STABLE, без аргументов, зависят только от
--       сессии (JWT, memberships в снимке запроса) — результат тот же, что
--       при вызове на каждой строке. Вызовы с аргументом из строки
--       (parent_of_student(student_id), can_front_desk(center_id), role_in(…),
--       clinical_*) не трогаются.
--   Р2. Только схема public: политики storage миграциями не создаются, их
--       владелец — supabase_storage_admin (ALTER упал бы только на prod).
--   Р3. Шаблон — литеральные \(\) и флаг 'g', lookbehind (?<!SELECT ):
--       уже обёрнутое не трогается, вызовы с аргументом не совпадают.
--   Р4. search_path '' — только внутри DO-блока (pg_get_expr квалифицирует
--       public.* и auth.*), исходный восстанавливается в конце блока.
--   Р5. Внутри миграции, с raise exception (сработает и в CI, и на prod):
--       каждая изменённая политика после снятия обёрток равна исходной байт
--       в байт; md5 набора (таблица, имя, команда, permissive, роли) и
--       число политик до и после совпадают; необёрнутых вызовов не осталось.
--   Р6. ALTER POLICY берёт ACCESS EXCLUSIVE на таблицу до COMMIT:
--       lock_timeout 5s (падать быстро и повторять), обход в фиксированном
--       порядке (таблица, политика). Выкатывать в тихое время.
--   Р7. Генераторы apply_tenant_rls (из 0004) и apply_role_rls (из 0028)
--       перевыпущены дословно, только с обёрткой. apply_module_guard (0104)
--       уже обёрнут. Забор 0113 держит точную форму для будущих миграций.
--
-- Принято: менять request.jwt.claims и читать таблицы с RLS в ОДНОМ SQL-
-- операторе нельзя — InitPlan посчитан до первой строки. Сейчас так никто не
-- делает: подмена claims (0072, 0076, 0077, 0097) — отдельный оператор.
-- =============================================================================

set local lock_timeout = '5s';


-- 1. Генераторы политик (Р7) ---------------------------------------------------------------------

-- из 0004_staff.sql
create or replace procedure public.apply_tenant_rls(
  tbl           text,
  p_soft_delete boolean default true
)
  language plpgsql
  set search_path = ''
as $$
declare
  v_tenant text := 'center_id = (select public.current_center()) and (select public.my_role()) in (''owner'', ''admin'')';
  v_using  text;
begin
  execute format('alter table public.%I enable row level security', tbl);
  execute format('drop policy if exists tenant_admin on public.%I', tbl);

  -- deleted_at is null только в USING: в WITH CHECK он запретил бы сам
  -- soft delete (update ... set deleted_at = now()).
  v_using := case when p_soft_delete then v_tenant || ' and deleted_at is null' else v_tenant end;

  execute format(
    'create policy tenant_admin on public.%I for all to authenticated using (%s) with check (%s)',
    tbl, v_using, v_tenant
  );
end;
$$;

comment on procedure public.apply_tenant_rls(text, boolean) is
  'call apply_tenant_rls(''students'') — RLS для owner/admin. Второй аргумент false для таблиц без deleted_at. 0113: сессионные функции — в (select …).';

revoke execute on procedure public.apply_tenant_rls(text, boolean) from public, anon, authenticated;

-- из 0028_roles_policies.sql
create or replace procedure public.apply_role_rls(
  tbl           text,
  p_role        text,
  p_mode        text,
  p_soft_delete boolean
)
  language plpgsql
  set search_path = ''
as $$
declare
  v_tenant text;
  v_using  text;
begin
  if p_role not in ('registrar', 'finance') then
    raise exception 'apply_role_rls: роль % не из списка отдельных политик', p_role;
  end if;
  if p_mode not in ('read', 'insert', 'write') then
    raise exception 'apply_role_rls: режим % — только read/insert/write', p_mode;
  end if;

  v_tenant := format('center_id = (select public.current_center()) and (select public.my_role()) = %L', p_role);
  v_using  := case when p_soft_delete then v_tenant || ' and deleted_at is null' else v_tenant end;

  execute format('alter table public.%I enable row level security', tbl);

  execute format('drop policy if exists tenant_%s_select on public.%I', p_role, tbl);
  execute format('drop policy if exists tenant_%s_insert on public.%I', p_role, tbl);
  execute format('drop policy if exists tenant_%s_update on public.%I', p_role, tbl);

  execute format(
    'create policy tenant_%s_select on public.%I for select to authenticated using (%s)',
    p_role, tbl, v_using);

  if p_mode in ('insert', 'write') then
    execute format(
      'create policy tenant_%s_insert on public.%I for insert to authenticated with check (%s)',
      p_role, tbl, v_using);
  end if;
  if p_mode = 'write' then
    execute format(
      'create policy tenant_%s_update on public.%I for update to authenticated using (%s) with check (%s)',
      p_role, tbl, v_using, v_using);
  end if;
end;
$$;

comment on procedure public.apply_role_rls(text, text, text, boolean) is
  'call apply_role_rls(''students'', ''registrar'', ''write'', true) — политики одной из новых ролей: read / insert / write. DELETE не выдаётся никогда; прямой update deleted_at закрыт. Флаг deleted_at обязателен: без дефолта. 0113: сессионные функции — в (select …).';

revoke execute on procedure public.apply_role_rls(text, text, text, boolean) from public, anon, authenticated;


-- 2. Существующие политики public (Р1–Р6) --------------------------------------------------------

do $$
declare
  v_path    text := current_setting('search_path');
  -- Необёрнутый вызов: не после «SELECT », литеральные пустые скобки.
  v_bare    constant text := '(?<!SELECT )\m(public\.(current_center|my_role|my_teacher_id|my_payer_id|can_finance|can_front_desk|can_payments|is_platform_admin)|auth\.uid)\(\)';
  -- Обёртка так, как её печатает pg_get_expr.
  v_wrapped constant text := '\( SELECT ((public\.(current_center|my_role|my_teacher_id|my_payer_id|can_finance|can_front_desk|can_payments|is_platform_admin)|auth\.uid)\(\)) AS \w+\)';
  v_sig_before text;
  v_sig_after  text;
  v_n_before   integer;
  v_n_after    integer;
  v_changed    integer := 0;
  v_left       integer;
  r            record;
  v_q          text;
  v_w          text;
  v_nq         text;
  v_nw         text;
  v_sql        text;
begin
  perform set_config('search_path', '', true);

  select md5(string_agg(c.relname || '|' || p.polname || '|' || p.polcmd::text || '|' || p.polpermissive::text || '|' || p.polroles::text,
                        ',' order by c.relname, p.polname)),
         count(*)
    into v_sig_before, v_n_before
    from pg_catalog.pg_policy p
    join pg_catalog.pg_class c on c.oid = p.polrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public';

  for r in
    select c.relname, p.polname, p.polrelid,
           pg_catalog.pg_get_expr(p.polqual, p.polrelid) as q,
           pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) as w
      from pg_catalog.pg_policy p
      join pg_catalog.pg_class c on c.oid = p.polrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
     order by c.relname, p.polname
  loop
    v_nq := pg_catalog.regexp_replace(r.q, v_bare, '(SELECT \1())', 'g');
    v_nw := pg_catalog.regexp_replace(r.w, v_bare, '(SELECT \1())', 'g');
    continue when v_nq is not distinct from r.q and v_nw is not distinct from r.w;

    v_sql := pg_catalog.format('alter policy %I on public.%I', r.polname, r.relname);
    if r.q is not null then
      v_sql := v_sql || pg_catalog.format(' using (%s)', v_nq);
    end if;
    if r.w is not null then
      v_sql := v_sql || pg_catalog.format(' with check (%s)', v_nw);
    end if;
    execute v_sql;
    v_changed := v_changed + 1;

    -- Р5: изменилась только обёртка.
    select pg_catalog.pg_get_expr(p.polqual, p.polrelid), pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid)
      into v_q, v_w
      from pg_catalog.pg_policy p
     where p.polrelid = r.polrelid and p.polname = r.polname;
    if pg_catalog.regexp_replace(v_q, v_wrapped, '\1', 'g') is distinct from pg_catalog.regexp_replace(r.q, v_wrapped, '\1', 'g')
       or pg_catalog.regexp_replace(v_w, v_wrapped, '\1', 'g') is distinct from pg_catalog.regexp_replace(r.w, v_wrapped, '\1', 'g') then
      raise exception '0113: политика %.% изменилась не только обёрткой', r.relname, r.polname;
    end if;
  end loop;

  select md5(string_agg(c.relname || '|' || p.polname || '|' || p.polcmd::text || '|' || p.polpermissive::text || '|' || p.polroles::text,
                        ',' order by c.relname, p.polname)),
         count(*)
    into v_sig_after, v_n_after
    from pg_catalog.pg_policy p
    join pg_catalog.pg_class c on c.oid = p.polrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public';

  if v_sig_after is distinct from v_sig_before or v_n_after <> v_n_before then
    raise exception '0113: набор политик изменился (было %, стало %)', v_n_before, v_n_after;
  end if;

  select count(*) into v_left
    from pg_catalog.pg_policy p
    join pg_catalog.pg_class c on c.oid = p.polrelid
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public'
     and coalesce(pg_catalog.pg_get_expr(p.polqual, p.polrelid), '') || ' '
         || coalesce(pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid), '') ~ v_bare;
  if v_left > 0 then
    raise exception '0113: осталось политик с необёрнутыми вызовами: %', v_left;
  end if;

  raise notice '0113: обёрнуто политик — % из %', v_changed, v_n_before;
  perform set_config('search_path', v_path, true);
end;
$$;
