-- =============================================================================
-- 0117_plan_modules.sql — модули по тарифу и ручные решения платформы (этап 20)
--
-- Решения владельца 6.12.2026: тарифы различаются модулями (0116, #275);
-- платформа вручную подключает или закрывает модуль центру с причиной в
-- журнале. Онлайн-запись — с тарифа «Расширенный»; ИИ, подаренный на
-- «Базовом», получает лимит «Расширенного». План — reports/stage-20.md,
-- ревью architect: 6 блокеров, 6 серьёзных, 5 замечаний (пометки А-N).
--
--   А-1/А-2/А-10. Два рода модулей. clinic/academic — модули типа центра:
--       строка center_modules и тумблер владельца, тариф их НЕ смотрит,
--       действует только block платформы. booking/ai — продаваемые
--       (app_modules.sellable): строк center_modules у них нет, доступность —
--       тариф (plan_modules) и решение платформы. Новые центры засевать не
--       нужно; публикацию витрины по-прежнему решает set_booking_enabled.
--   А-6. Гейт записи — одна точка booking_published: её зовут все функции
--       витрины и дайджест листа ожидания. RPC стойки не гейтятся (А-12).
--   А-4. Гейт ИИ — assert_ai_quota (request_voice_note) и assistant_begin до
--       квоты с текстом по причине; bot_voice_pending и ai_job_begin —
--       тихо; insert-гарды по ai на lesson_voice_requests и
--       assistant_requests — инвариант в базе.
--   А-9. center_module_overrides без reason и без apply_audit: причина
--       только в platform_center_actions (0099 Р1/Р6). Модуль — в details.
--   А-11. Ручное решение — под advisory-lock центра и модуля.
--   А-13. until включительно, в поясе центра (center_today).
--   А-16. block клиники закрывает запись всем и чтение — специалистам;
--       owner/admin видят по-прежнему (module_visible, 0104 Р6).
-- =============================================================================


-- 1. Продаваемые модули ----------------------------------------------------------------------------

alter table public.app_modules
  add column if not exists sellable boolean not null default false;

comment on column public.app_modules.sellable is
  'Модуль продаётся тарифом (0117 А-1): доступность — plan_modules и решение платформы, строки center_modules нет. false — модуль типа центра (тумблер владельца).';

insert into public.app_modules (code, title, sort, sellable) values
  ('booking', 'Онлайн-запись', 30, true),
  ('ai',      'ИИ-помощник',   40, true)
on conflict (code) do nothing;

create table if not exists public.plan_modules (
  plan_code   text not null references public.plans (code),
  module_code text not null references public.app_modules (code),
  primary key (plan_code, module_code)
);

comment on table public.plan_modules is
  'Какие продаваемые модули даёт тариф (0117). Данные, не if в SQL. Пишет только миграция. Новый тариф без строк здесь молча теряет онлайн-запись и ИИ — засевать вместе с тарифом. Зеркало — packages/contracts PLAN_MODULES (общий набор с Vitest).';

create index if not exists plan_modules_module_idx on public.plan_modules (module_code);

alter table public.plan_modules enable row level security;
drop policy if exists plan_modules_read_all on public.plan_modules;
create policy plan_modules_read_all on public.plan_modules for select to authenticated using (true);
revoke all on table public.plan_modules from public, anon, authenticated, service_role;
grant select on table public.plan_modules to authenticated;

-- Онлайн-запись — с «Расширенного» (решение владельца); ИИ — у «Расширенного»
-- (лимит 50/200, 0116) и «AI». Пробный и архивные тарифы — всё: у текущих
-- клиентов ничего не пропадает.
insert into public.plan_modules (plan_code, module_code) values
  ('trial',  'booking'), ('trial',  'ai'),
  ('solo',   'booking'), ('solo',   'ai'),
  ('studio', 'booking'), ('studio', 'ai'),
  ('center', 'booking'), ('center', 'ai'),
  ('pro',    'booking'), ('pro',    'ai'),
  ('ai',     'booking'), ('ai',     'ai')
on conflict do nothing;


-- 2. Ручные решения платформы ---------------------------------------------------------------------

create table if not exists public.center_module_overrides (
  id          uuid primary key default gen_random_uuid(),
  center_id   uuid not null references public.centers (id) on delete cascade,
  module_code text not null references public.app_modules (code),
  mode        text not null
    constraint center_module_overrides_mode_check check (mode in ('grant', 'block')),
  until       date,
  created_at  timestamptz not null default now(),
  created_by  uuid default auth.uid() references auth.users (id) on delete set null,
  revoked_at  timestamptz,
  revoked_by  uuid references auth.users (id) on delete set null,
  constraint center_module_overrides_revoked_shape check (revoked_at is not null or revoked_by is null)
);

comment on table public.center_module_overrides is
  'Ручное решение платформы по модулю центра (0117): grant — дать продаваемый модуль сверх тарифа, block — закрыть любой модуль. Живая строка — revoked_at is null; until — последний день действия в поясе центра (включительно), null — бессрочно. Причина — только в platform_center_actions. Пишут только platform_*_module_override.';

create unique index if not exists center_module_overrides_live_key
  on public.center_module_overrides (center_id, module_code) where revoked_at is null;
create index if not exists center_module_overrides_center_idx on public.center_module_overrides (center_id);
create index if not exists center_module_overrides_module_idx on public.center_module_overrides (module_code);
create index if not exists center_module_overrides_created_by_idx on public.center_module_overrides (created_by);
create index if not exists center_module_overrides_revoked_by_idx on public.center_module_overrides (revoked_by);

alter table public.center_module_overrides enable row level security;
drop policy if exists center_module_overrides_select_platform on public.center_module_overrides;
create policy center_module_overrides_select_platform on public.center_module_overrides
  for select to authenticated
  using ((select public.is_platform_admin()));
revoke all on table public.center_module_overrides from public, anon, authenticated, service_role;
grant select on table public.center_module_overrides to authenticated;

-- Забор 0050: под guard; платформа проходит его всегда (0050 Р2).
call public.apply_readonly_guard('center_module_overrides');

-- Решение платформы не переписывается задним числом (как журнал 0099): у
-- закрытой строки не меняется ничего, у живой — только закрытие. Без
-- сессии — каскад on delete set null по created_by/revoked_by.
create or replace function public.center_module_overrides_immutable()
  returns trigger
  language plpgsql
  set search_path = ''
as $$
begin
  if tg_op = 'DELETE' then
    if auth.uid() is null then
      return old;
    end if;
    raise exception 'Решение платформы по модулю не удаляется — снимите его' using errcode = '42501';
  end if;
  if auth.uid() is null
     and (to_jsonb(new) - 'created_by' - 'revoked_by') = (to_jsonb(old) - 'created_by' - 'revoked_by') then
    return new;
  end if;
  if old.revoked_at is null and new.revoked_at is not null
     and (to_jsonb(new) - 'revoked_at' - 'revoked_by') = (to_jsonb(old) - 'revoked_at' - 'revoked_by') then
    return new;
  end if;
  raise exception 'Решение платформы по модулю не изменяется — снимите его и примите новое' using errcode = '42501';
end;
$$;
revoke all on function public.center_module_overrides_immutable() from public, anon, authenticated, service_role;

drop trigger if exists center_module_overrides_immutable on public.center_module_overrides;
create trigger center_module_overrides_immutable
  before update or delete on public.center_module_overrides
  for each row execute function public.center_module_overrides_immutable();


-- 3. Доступность модуля ---------------------------------------------------------------------------

create or replace function public.module_override_active(p_center uuid, p_code text, p_mode text)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select exists (
    select 1 from public.center_module_overrides o
     where o.center_id = p_center and o.module_code = p_code and o.mode = p_mode
       and o.revoked_at is null
       and (o.until is null or o.until >= public.center_today(p_center))
  );
$$;

comment on function public.module_override_active(uuid, text, text) is
  'Действует ли живое решение платформы (0117 А-13): until включительно в поясе центра. Без грантов — оракул по чужим центрам.';
revoke all on function public.module_override_active(uuid, text, text) from public, anon, authenticated, service_role;

create or replace function public.module_available(p_center uuid, p_code text)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select case
    when public.module_override_active(p_center, p_code, 'block') then false
    when not coalesce((select m.sellable from public.app_modules m where m.code = p_code), false) then true
    when public.module_override_active(p_center, p_code, 'grant') then true
    else exists (
      select 1 from public.centers c
      join public.plan_modules pm on pm.plan_code = c.plan and pm.module_code = p_code
       where c.id = p_center
    )
  end;
$$;

comment on function public.module_available(uuid, text) is
  'Разрешён ли модуль центру (0117): block платформы → нет; модуль типа центра → да (тариф не смотрится, А-2); grant → да; иначе plan_modules. Без грантов — оракул по чужим центрам.';
revoke all on function public.module_available(uuid, text) from public, anon, authenticated, service_role;

create or replace function public.center_has_module(p_center uuid, p_code text)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select public.module_available(p_center, p_code)
     and (
       coalesce((select m.sellable from public.app_modules m where m.code = p_code), false)
       or exists (
         select 1 from public.center_modules m
          where m.center_id = p_center and m.module_code = p_code and m.disabled_at is null
       )
     );
$$;

comment on function public.center_has_module(uuid, text) is
  'Модуль действует у центра (0104, 0117): разрешён (module_available) и — для модуля типа центра — включён владельцем. Единая точка гардов, видимости и definer-функций. Без грантов.';
revoke all on function public.center_has_module(uuid, text) from public, anon, authenticated, service_role;

create or replace function public.module_min_plan_name(p_code text)
  returns text
  language sql
  stable
  security definer
  set search_path = ''
as $$
  -- А-7: только продаваемые тарифы — пробный и архивные купить нельзя.
  select p.name
    from public.plans p
    join public.plan_modules pm on pm.plan_code = p.code and pm.module_code = p_code
   where p.is_public and p.code <> 'trial'
   order by p.sort
   limit 1;
$$;

revoke all on function public.module_min_plan_name(text) from public, anon, authenticated, service_role;

create or replace function public.module_denied_text(p_center uuid, p_code text)
  returns text
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select case
    when public.center_has_module(p_center, p_code) then null
    when public.module_override_active(p_center, p_code, 'block') then
      format('Модуль «%s» закрыт администратором платформы. Вопросы — по телефону 0707 001 107', t.title)
    when t.sellable then
      case when public.module_min_plan_name(p_code) is not null
        then format('Модуль «%s» входит в тариф «%s» — смените тариф в «Настройки → Тариф и оплата»', t.title, public.module_min_plan_name(p_code))
        else format('Модуль «%s» не входит в ваш тариф', t.title)
      end
    else format('Модуль «%s» выключен в настройках центра — включите его в «Настройки → Модули»', t.title)
  end
  from (select coalesce(m.title, p_code) as title, coalesce(m.sellable, false) as sellable
          from (select 1) one left join public.app_modules m on m.code = p_code) t;
$$;

comment on function public.module_denied_text(uuid, text) is
  'Почему модуль не действует — по-русски, по причине (0117 А-8): закрыт платформой / входит в тариф … / выключен владельцем; null — действует. Без грантов.';
revoke all on function public.module_denied_text(uuid, text) from public, anon, authenticated, service_role;


-- 4. Гард записи модуля — текст по причине (А-8) --------------------------------------------------

create or replace function public.module_guard()
  returns trigger
  language plpgsql
  security definer
  set search_path = ''
as $$
begin
  if public.center_has_module(new.center_id, tg_argv[0]) then
    return new;
  end if;

  -- Каскад on delete set null (0104 Р3): RI-действие изнутри своего триггера,
  -- все изменённые колонки стали NULL — пропуск.
  if tg_op = 'UPDATE' and pg_trigger_depth() > 1 and not exists (
    select 1
      from jsonb_each(to_jsonb(new)) n
      join jsonb_each(to_jsonb(old)) o on o.key = n.key
     where n.value is distinct from o.value
       and n.value <> 'null'::jsonb
  ) then
    return new;
  end if;

  raise exception '%', coalesce(public.module_denied_text(new.center_id, tg_argv[0]), 'Модуль выключен')
    using errcode = 'PT403';
end;
$$;

revoke all on function public.module_guard() from public, anon, authenticated, service_role;

-- А-4: инвариант «ИИ без модуля не стартует» — в базе. Второй триггер на
-- lesson_voice_requests (a01 там — клиника, 0104), поэтому имя своё.
drop trigger if exists a02_module_guard_ai on public.lesson_voice_requests;
create trigger a02_module_guard_ai
  before insert on public.lesson_voice_requests
  for each row execute function public.module_guard('ai');

drop trigger if exists a02_module_guard_ai on public.assistant_requests;
create trigger a02_module_guard_ai
  before insert on public.assistant_requests
  for each row execute function public.module_guard('ai');


-- 5. Тумблер владельца — только модули типа центра (А-8) -----------------------------------------

create or replace function public.set_center_module(p_code text, p_enabled boolean)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center   uuid := public.current_center();
  v_sellable boolean;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if coalesce(public.my_role(), '') <> 'owner' then
    raise exception 'Модули включает и выключает только владелец' using errcode = '42501';
  end if;
  if not public.center_writable(v_center) then
    raise exception 'Подписка центра истекла — доступно только чтение. Оплатите тариф в настройках центра'
      using errcode = 'PT402';
  end if;
  if p_enabled is null then
    raise exception 'Укажите, включить модуль или выключить' using errcode = '22023';
  end if;
  select m.sellable into v_sellable from public.app_modules m where m.code = p_code;
  if not found then
    raise exception 'Модуль не найден' using errcode = '42704';
  end if;
  if v_sellable then
    raise exception 'Этот модуль даёт тариф — включать его не нужно. Сменить тариф — в «Настройки → Тариф и оплата»'
      using errcode = '22023';
  end if;
  -- До раннего выхода: модуль, закрытый платформой, не «включается» молча.
  if p_enabled and public.module_override_active(v_center, p_code, 'block') then
    raise exception '%', public.module_denied_text(v_center, p_code) using errcode = 'PT403';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('center_module:' || v_center::text || ':' || p_code, 0));

  if p_enabled then
    if exists (select 1 from public.center_modules m
                where m.center_id = v_center and m.module_code = p_code and m.disabled_at is null) then
      return;
    end if;
    insert into public.center_modules (center_id, module_code) values (v_center, p_code);
  else
    update public.center_modules
       set disabled_at = now(), disabled_by = auth.uid()
     where center_id = v_center and module_code = p_code and disabled_at is null;
    if not found then
      return;
    end if;
  end if;

  perform public.emit_event(
    'center.module_changed',
    jsonb_build_object('center_id', v_center, 'module', p_code, 'enabled', p_enabled),
    v_center
  );
end;
$$;

revoke all on function public.set_center_module(text, boolean) from public, anon, service_role;
grant execute on function public.set_center_module(text, boolean) to authenticated;


-- 6. Онлайн-запись — одна точка (А-6) ----------------------------------------------------------------

create or replace function public.booking_published(p_center_id uuid)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  -- 0117: + модуль «Онлайн-запись» по тарифу. Ответ наружу тот же, что у
  -- неопубликованного центра — «нет модуля» не отличим от «не публиковал».
  select exists (
    select 1 from public.centers c
     where c.id = p_center_id
       and c.deleted_at is null
       and coalesce((c.settings ->> 'booking_enabled')::boolean, false)
  ) and public.center_writable(p_center_id)
    and public.center_has_module(p_center_id, 'booking');
$$;

comment on function public.booking_published(uuid) is
  'Единственное место, где читается settings.booking_enabled (0057 Р3); с 0117 — и модуль «Онлайн-запись» по тарифу. Её зовут все функции витрины и дайджест листа ожидания.';

revoke all on function public.booking_published(uuid) from public, anon, authenticated, service_role;


-- 7. ИИ — все точки (А-4) -----------------------------------------------------------------------------

-- 7.1. request_voice_note: модуль раньше квоты (тело 0053 + проверка).
create or replace function public.assert_ai_quota(p_center_id uuid)
  returns void
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_limit integer := public.plan_limit(p_center_id, 'ai_notes_month');
  v_used  integer;
begin
  -- 0117 (А-4): модуль раньше квоты — на Базовом отказ «входит в тариф …»,
  -- а не «лимит 0 из 0». assert_ai_quota зовёт только request_voice_note.
  if not public.center_has_module(p_center_id, 'ai') then
    -- 0053 Р7: текст по адресату — экран тарифа видят только owner/admin.
    if public.module_override_active(p_center_id, 'ai', 'block')
       or coalesce(public.my_role(), '') in ('owner', 'admin') then
      raise exception '%', public.module_denied_text(p_center_id, 'ai') using errcode = 'PT403';
    end if;
    raise exception 'ИИ-помощник не входит в тариф центра — сообщите владельцу центра' using errcode = 'PT403';
  end if;
  if v_limit < 0 then
    return;
  end if;
  v_used := public.center_ai_notes_used(p_center_id);
  if v_used < v_limit then
    return;
  end if;

  -- Р7: текст по адресату, имя тарифа — не код.
  if coalesce(public.my_role(), '') in ('owner', 'admin') then
    raise exception 'Лимит голосовых резюме на этот месяц исчерпан: % из % по тарифу %. Подайте заявку на другой тариф на экране «Тариф и оплата» или подождите до следующего месяца',
      v_used, v_limit, public.center_plan_name(p_center_id)
      using errcode = '23514';
  end if;
  raise exception 'Лимит голосовых резюме на этот месяц исчерпан: % из % по тарифу %. Сообщите владельцу центра — лимит снимает смена тарифа',
    v_used, v_limit, public.center_plan_name(p_center_id)
    using errcode = '23514';
end;
$$;

revoke all on function public.assert_ai_quota(uuid) from public, anon, authenticated, service_role;

-- 7.2. assistant_begin (тело 0064 + проверка модуля до квоты).
create or replace function public.assistant_begin()
  returns jsonb
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
  v_role   text := coalesce(public.my_role(), '');
  v_limit  integer;
  v_used   integer;
  v_id     uuid;
  v_tz     text;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if v_role not in ('owner', 'admin', 'registrar', 'finance', 'teacher') then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  -- Р4: платный вызов не для замороженного/удалённого центра.
  if not public.center_writable(v_center) then
    raise exception 'Ассистент недоступен: подписка центра не оплачена или центр удалён' using errcode = 'PT402';
  end if;

  -- 0117 (А-4): модуль «ИИ-помощник» — до квоты, текст по причине.
  if not public.center_has_module(v_center, 'ai') then
    if public.module_override_active(v_center, 'ai', 'block') or v_role in ('owner', 'admin') then
      raise exception '%', public.module_denied_text(v_center, 'ai') using errcode = 'PT403';
    end if;
    raise exception 'ИИ-помощник не входит в тариф центра — сообщите владельцу центра' using errcode = 'PT403';
  end if;

  v_limit := public.plan_limit(v_center, 'ai_questions_month');
  if v_limit is null then
    raise exception 'У центра не задан тариф — обратитесь к администратору платформы' using errcode = '23514';
  end if;

  if v_limit >= 0 then
    -- Тот же ключ, что у лимитов 0049/0053 (hashtextextended, не hashtext):
    -- одна очередь на центр для всех платных счётчиков.
    perform pg_advisory_xact_lock(hashtextextended('center_limit:' || v_center::text, 0));
    v_used := public.center_ai_questions_used(v_center) + public.assistant_questions_reserved(v_center);
    if v_used >= v_limit then
      if v_role in ('owner', 'admin') then
        raise exception 'Лимит вопросов ассистенту на этот месяц исчерпан: % из % по тарифу %. Подайте заявку на другой тариф на экране «Тариф и оплата» или подождите до следующего месяца',
          v_used, v_limit, public.center_plan_name(v_center)
          using errcode = '23514';
      end if;
      raise exception 'Лимит вопросов ассистенту на этот месяц исчерпан: % из %. Сообщите владельцу центра — лимит снимает смена тарифа',
        v_used, v_limit
        using errcode = '23514';
    end if;
  end if;

  insert into public.assistant_requests (center_id, created_by)
  values (v_center, auth.uid())
  returning id into v_id;

  v_tz := public.center_timezone(v_center);

  -- Р12: дата — из базы. Р3: инструменты — по карте роли.
  return jsonb_build_object(
    'request_id', v_id,
    'today',      public.center_today(v_center),
    'timezone',   v_tz,
    'intents',    to_jsonb(public.assistant_intents_for(v_role))
  );
end;
$$;

revoke execute on function public.assistant_begin() from public, anon;
grant  execute on function public.assistant_begin() to authenticated;

-- 7.3. bot_voice_pending (тело 0104 + ai).
create or replace function public.bot_voice_pending(p_lesson_id uuid, p_student_id uuid)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select exists (
    select 1 from public.lesson_voice_requests r
     where r.lesson_id = p_lesson_id
       and r.student_id = p_student_id
       and r.cancelled_at is null
       -- 0104: при выключенной «Клинике» диктовка не держит текстовую заметку.
       and public.center_has_module(r.center_id, 'clinic')
       -- 0117 (А-4): без «ИИ-помощника» бот не ждёт голос — сразу текстом.
       and public.center_has_module(r.center_id, 'ai')
       and (
         (r.consumed_at is null and r.expires_at > now())
         or (
           r.consumed_at is not null
           and r.consumed_at > now() - interval '24 hours'
           and not exists (select 1 from public.lesson_notes n where n.conduct_key = r.id)
           and not exists (
             select 1 from public.ai_jobs j
             join public.events e on e.id = j.event_id
            where e.type = 'lesson.voice_received'
              and (e.payload ->> 'voice_request_id')::uuid = r.id
              and j.status = 'failed'
           )
         )
       )
  );
$$;

revoke all on function public.bot_voice_pending(uuid, uuid)
  from public, anon, authenticated, service_role, bot_worker;

-- 7.4. ai_job_begin (тело 0104 + ai после клиники).
create or replace function public.ai_job_begin(p_event_id bigint)
  returns jsonb
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_event   public.events;
  v_request public.lesson_voice_requests;
  v_job     public.ai_jobs;
  v_goals   jsonb;
  v_total   integer;
  v_limit   integer;
  v_used    integer;
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  -- Р3/Р7 (0042): событие принимается только живое, своё и захваченное.
  select * into v_event from public.events
   where id = p_event_id
     and type = 'lesson.voice_received'
     and processed_at is null
     and claimed_at is not null;
  if not found then
    return null;
  end if;

  select * into v_request from public.lesson_voice_requests
   where id = (v_event.payload ->> 'voice_request_id')::uuid;
  if not found then
    return null;
  end if;

  -- Р8 (0042): свежесть считается от диктовки, не от токена.
  if v_request.consumed_at is null or v_request.consumed_at < now() - interval '24 hours' then
    return null;
  end if;

  -- Б3 (0042): всё, на чём упадёт запись, проверяется ЗДЕСЬ — до Whisper
  -- и модели. Иначе отказ приходит после двух платных вызовов, работа
  -- становится терминальной, и диктовка не восстанавливается никогда.
  if v_request.center_id <> v_event.center_id then
    return null;
  end if;
  if not exists (
    select 1 from public.students s
     where s.id = v_request.student_id and s.deleted_at is null
  ) then
    return null;
  end if;
  if not exists (
    select 1 from public.lessons l
     where l.id = v_request.lesson_id and l.deleted_at is null and l.status <> 'cancelled'
  ) then
    return null;
  end if;
  if exists (
    select 1 from public.lesson_notes n
     where n.lesson_id = v_request.lesson_id and n.student_id = v_request.student_id
       and n.deleted_at is null
       and (n.status = 'approved'
            or (n.source = 'voice' and n.conduct_key is distinct from v_request.id))
  ) then
    return null;
  end if;

  -- 0051 Р8/Р9: подписка истекла между диктовкой и обработкой — деньги
  -- платформы не тратятся, специалист узнаёт один раз. После проверок выше
  -- (работа, которую всё равно отбросили бы, сообщения не заслуживает) и до
  -- insert в ai_jobs (следа в очереди работ нет). «Один раз» держит
  -- частичный unique events_voice_blocked_once, а не if — два параллельных
  -- прогона n8n иначе эмитили бы оба.
  -- 0104 (ADR-013 Р5): «Клинику» выключили после диктовки — цели ребёнка
  -- не уходят в модель, деньги не тратятся. Тихо: окно — минуты между
  -- report_voice_note и обработкой, bot_voice_pending уже не держит заметку.
  if not public.center_has_module(v_event.center_id, 'clinic') then
    return null;
  end if;
  -- 0117 (А-4): «ИИ-помощник» закрыт тарифом или платформой после диктовки —
  -- последний рубеж, тихо, как клиника выше.
  if not public.center_has_module(v_event.center_id, 'ai') then
    return null;
  end if;

  if not public.center_writable(v_event.center_id) then
    begin
      perform public.emit_event_unchecked(
        'subscription.voice_blocked',
        jsonb_build_object(
          'center_id',        v_event.center_id,
          'voice_request_id', v_request.id,
          'reason_code',      'subscription_expired'
        ),
        v_event.center_id
      );
    exception when unique_violation then
      null;
    end;
    return null;
  end if;

  -- 0053 Р2–Р4: квота голосовых резюме. Замок тем же ключом, что лимиты 0049,
  -- до счёта и до insert ai_jobs; тарифа или ключа нет — null без события
  -- (fail closed); резерв — работы в полёте кроме своей (перезахват).
  -- Перехват сужен до 23514 (единственный исход plan_limit при отсутствии
  -- тарифа/ключа, 0049) — иначе настоящая поломка тонет молча без следа.
  perform pg_advisory_xact_lock(hashtextextended('center_limit:' || v_event.center_id::text, 0));
  begin
    v_limit := public.plan_limit(v_event.center_id, 'ai_notes_month');
  exception when sqlstate '23514' then
    return null;
  end;
  if v_limit >= 0 then
    v_used := public.center_ai_notes_used(v_event.center_id);
    if v_used + public.ai_notes_reserved(v_event.center_id, p_event_id) >= v_limit then
      begin
        perform public.emit_event_unchecked(
          'ai.quota_exceeded',
          jsonb_build_object(
            'center_id',        v_event.center_id,
            'voice_request_id', v_request.id,
            'used',             v_used,
            'limit',            v_limit
          ),
          v_event.center_id
        );
      exception when unique_violation then
        null;
      end;
      return null;
    end if;
  end if;

  select * into v_job from public.ai_jobs where event_id = p_event_id for update;

  if found then
    -- Р4 (0042): сделанное и терминальное не переигрывается — n8n сразу ack.
    if v_job.status in ('done', 'failed') then
      return null;
    end if;
    -- В2 (0042): пока прогон свеж, работа занята. Без этого
    -- release_stale_claims возвращает событие за спину живому обработчику,
    -- и Whisper с моделью оплачиваются второй раз. Порог меньше того, с
    -- которым очередь возвращает пачки (10 минут), — иначе окна не
    -- остаётся вовсе.
    if v_job.started_at > now() - interval '8 minutes' then
      return null;
    end if;
    update public.ai_jobs
       set attempts = attempts + 1, started_at = now()
     where event_id = p_event_id;
  else
    -- В7 (0042): голый insert на гонке двух прогонов падал бы на первичном
    -- ключе, и воркер разобрал бы это как сбой — терминал по причине,
    -- которой нет.
    insert into public.ai_jobs (event_id, center_id)
    values (p_event_id, v_event.center_id)
    on conflict (event_id) do nothing
    returning * into v_job;

    if v_job.event_id is null then
      return null;
    end if;
  end if;

  -- 0048 Р1–Р6: активные цели ребёнка диктовки, обезличенно, в
  -- детерминированном порядке, не больше 50, с полным числом отдельно.
  -- Один проход: предикат «активная цель» написан один раз, список и
  -- полное число не могут разойтись при следующей правке фильтра.
  select coalesce(jsonb_agg(jsonb_build_object(
           'goal_id',     x.id,
           'title',       x.title,
           'area',        x.area,
           'sound',       x.sound,
           'stage_title', x.stage_title
         ) order by x.stage_sort, x.created_at, x.id) filter (where x.rn <= 50), '[]'::jsonb),
         coalesce(max(x.total), 0)::integer
    into v_goals, v_total
    from (
      select g.id, g.title, g.area, g.sound, st.title as stage_title, st.sort as stage_sort, g.created_at,
             row_number() over (order by st.sort, g.created_at, g.id) as rn,
             count(*) over () as total
        from public.goals g
        join public.goal_stages st on st.id = g.stage_id
       where g.student_id = v_request.student_id
         and g.center_id = v_request.center_id
         and g.deleted_at is null
         and g.status = 'active'
    ) x;

  return jsonb_build_object(
    'file_id',             v_event.payload ->> 'file_id',
    'center_id',           v_request.center_id,
    'lesson_id',           v_request.lesson_id,
    'student_id',          v_request.student_id,
    'student_goals',       v_goals,
    'student_goals_total', v_total
  );
end;
$$;

revoke all on function public.ai_job_begin(bigint) from public, anon, authenticated, service_role;
grant execute on function public.ai_job_begin(bigint) to bot_worker;

-- 7.5. Лимит подарка ИИ (А-5) — тело 0049 + подстановка.
create or replace function public.plan_limit(p_center_id uuid, p_key text)
  returns integer
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_limits jsonb;
  v_value  integer;
begin
  select p.limits into v_limits
    from public.centers c
    join public.plans p on p.code = c.plan
   where c.id = p_center_id;

  if v_limits is null or jsonb_typeof(v_limits -> p_key) <> 'number' then
    raise exception 'У центра не задан тариф — обратитесь к администратору платформы'
      using errcode = '23514';
  end if;

  v_value := (v_limits ->> p_key)::integer;

  -- 0117 (А-5, решение владельца 6.12.2026): «ИИ-помощник», подаренный
  -- платформой поверх тарифа без ИИ (лимит 0), получает лимит самого
  -- дешёвого продаваемого тарифа с этим модулем — иначе подарок пуст.
  if v_value = 0 and p_key in ('ai_notes_month', 'ai_questions_month')
     and public.module_override_active(p_center_id, 'ai', 'grant') then
    select (p.limits ->> p_key)::integer into v_value
      from public.plans p
      join public.plan_modules pm on pm.plan_code = p.code and pm.module_code = 'ai'
     where p.is_public and p.code <> 'trial' and jsonb_typeof(p.limits -> p_key) = 'number'
     order by p.sort
     limit 1;
    v_value := coalesce(v_value, 0);
  end if;

  return v_value;
end;
$$;

revoke all on function public.plan_limit(uuid, text) from public, anon, authenticated, service_role;



-- 8. Пульт платформы --------------------------------------------------------------------------------

alter table public.platform_center_actions drop constraint platform_center_actions_action_check;
alter table public.platform_center_actions add constraint platform_center_actions_action_check
  check (action in ('grant', 'trial', 'delete', 'restore', 'module_grant', 'module_block', 'module_clear'));

create or replace function public.platform_set_module_override(
  p_center_id uuid,
  p_module    text,
  p_mode      text,
  p_reason    text,
  p_until     date default null
)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_reason   text;
  v_sellable boolean;
  v_title    text;
  v_before   public.center_module_overrides;
begin
  if not public.is_platform_admin() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  v_reason := public.platform_reason(p_reason);

  if p_mode is null or p_mode not in ('grant', 'block') then
    raise exception 'Выберите: подключить или закрыть модуль' using errcode = '22023';
  end if;
  select m.sellable, m.title into v_sellable, v_title from public.app_modules m where m.code = p_module;
  if not found then
    raise exception 'Модуль не найден' using errcode = '42704';
  end if;
  if p_mode = 'grant' and not v_sellable then
    raise exception 'Модуль «%» не продаётся тарифом — его включает владелец центра', v_title using errcode = '22023';
  end if;
  if not exists (select 1 from public.centers c where c.id = p_center_id) then
    raise exception 'Центр не найден' using errcode = '42704';
  end if;
  if p_until is not null and p_until < public.center_today(p_center_id) then
    raise exception 'Дата окончания уже прошла' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('module_override:' || p_center_id::text || ':' || p_module, 0));

  select * into v_before from public.center_module_overrides o
   where o.center_id = p_center_id and o.module_code = p_module and o.revoked_at is null;

  update public.center_module_overrides
     set revoked_at = now(), revoked_by = auth.uid()
   where center_id = p_center_id and module_code = p_module and revoked_at is null;

  insert into public.center_module_overrides (center_id, module_code, mode, until)
  values (p_center_id, p_module, p_mode, p_until);

  insert into public.platform_center_actions (center_id, action, reason, details)
  values (p_center_id, 'module_' || p_mode, v_reason, jsonb_build_object(
    'module', p_module,
    'until',  p_until,
    'before', case when v_before.id is null then null
                   else jsonb_build_object('mode', v_before.mode, 'until', v_before.until) end));
end;
$$;

comment on function public.platform_set_module_override(uuid, text, text, text, date) is
  'Ручное решение платформы по модулю центра (0117): grant — продаваемый модуль сверх тарифа, block — закрыть любой. Прежняя живая строка закрывается той же транзакцией под advisory-lock (А-11). Причина — только в журнале.';
revoke all on function public.platform_set_module_override(uuid, text, text, text, date) from public, anon, service_role;
grant execute on function public.platform_set_module_override(uuid, text, text, text, date) to authenticated;

create or replace function public.platform_clear_module_override(p_center_id uuid, p_module text, p_reason text)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_reason text;
  v_before public.center_module_overrides;
begin
  if not public.is_platform_admin() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  v_reason := public.platform_reason(p_reason);

  perform pg_advisory_xact_lock(hashtextextended('module_override:' || p_center_id::text || ':' || coalesce(p_module, ''), 0));

  update public.center_module_overrides
     set revoked_at = now(), revoked_by = auth.uid()
   where center_id = p_center_id and module_code = p_module and revoked_at is null
  returning * into v_before;
  if not found then
    raise exception 'Ручного решения по этому модулю нет' using errcode = '23514';
  end if;

  insert into public.platform_center_actions (center_id, action, reason, details)
  values (p_center_id, 'module_clear', v_reason, jsonb_build_object(
    'module', p_module,
    'before', jsonb_build_object('mode', v_before.mode, 'until', v_before.until)));
end;
$$;

comment on function public.platform_clear_module_override(uuid, text, text) is
  'Снять ручное решение платформы по модулю (0117): центр возвращается к тарифу. Журнал module_clear.';
revoke all on function public.platform_clear_module_override(uuid, text, text) from public, anon, service_role;
grant execute on function public.platform_clear_module_override(uuid, text, text) to authenticated;

create or replace function public.platform_center_modules(p_center_id uuid)
  returns table (
    module_code   text,
    title         text,
    sellable      boolean,
    in_plan       boolean,
    enabled       boolean,
    override_mode text,
    override_until date,
    override_expired boolean
  )
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
begin
  if not public.is_platform_admin() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  return query
    select m.code, m.title, m.sellable,
           (not m.sellable) or exists (
             select 1 from public.centers c
             join public.plan_modules pm on pm.plan_code = c.plan and pm.module_code = m.code
              where c.id = p_center_id),
           public.center_has_module(p_center_id, m.code),
           o.mode, o.until,
           (o.id is not null and o.until is not null and o.until < public.center_today(p_center_id))
      from public.app_modules m
      left join public.center_module_overrides o
        on o.center_id = p_center_id and o.module_code = m.code and o.revoked_at is null
     order by m.sort;
end;
$$;

comment on function public.platform_center_modules(uuid) is
  'Модули центра для /admin (0117): в тарифе ли, действует ли, ручное решение и истёк ли его срок (из SQL, А-13).';
revoke all on function public.platform_center_modules(uuid) from public, anon, service_role;
grant execute on function public.platform_center_modules(uuid) to authenticated;


-- 9. Состояние модулей для веба (А-3, А-14) -------------------------------------------------------

create or replace function public.module_state()
  returns table (
    module_code   text,
    title         text,
    sellable      boolean,
    enabled       boolean,
    source        text,
    until         date,
    min_plan_name text
  )
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
begin
  if auth.uid() is null or v_center is null or not public.is_member(v_center) then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  -- source: block — закрыт платформой; grant — подключён платформой сверх
  -- тарифа; plan — даёт тариф; owner — включён владельцем; owner_off —
  -- выключен владельцем; none — не входит в тариф. Без reason и created_by.
  return query
    select m.code, m.title, m.sellable,
           public.center_has_module(v_center, m.code),
           case
             when public.module_override_active(v_center, m.code, 'block') then 'block'
             when m.sellable and public.module_override_active(v_center, m.code, 'grant')
                  and not exists (select 1 from public.centers c
                                  join public.plan_modules pm on pm.plan_code = c.plan and pm.module_code = m.code
                                   where c.id = v_center) then 'grant'
             when m.sellable and public.module_available(v_center, m.code) then 'plan'
             when m.sellable then 'none'
             when exists (select 1 from public.center_modules cm
                           where cm.center_id = v_center and cm.module_code = m.code and cm.disabled_at is null) then 'owner'
             else 'owner_off'
           end,
           -- Срок — только когда итог решает платформа (block/grant), не тариф.
           (select o.until from public.center_module_overrides o
             where o.center_id = v_center and o.module_code = m.code and o.revoked_at is null
               and (o.until is null or o.until >= public.center_today(v_center))
               and (o.mode = 'block'
                    or not exists (select 1 from public.centers c
                                   join public.plan_modules pm on pm.plan_code = c.plan and pm.module_code = m.code
                                    where c.id = v_center))),
           case when m.sellable then public.module_min_plan_name(m.code) end
      from public.app_modules m
     order by m.sort;
end;
$$;

comment on function public.module_state() is
  'Модули текущего центра для веба (0117 А-3): enabled — итог center_has_module, source — почему так, until — срок действующего решения платформы. Меню, вкладки клиники и экран модулей берут это, а не строки center_modules.';
revoke all on function public.module_state() from public, anon, service_role;
grant execute on function public.module_state() to authenticated;


-- 10. Заборы readonly и экспорта (А-9) --------------------------------------------------------------

create or replace function public.readonly_guard_exempt_tables()
  returns table (table_name text, reason text)
  language sql
  immutable
  set search_path = ''
as $$
  values
    ('audit_log',               'Р2: аудит действия платформы, снимающего блокировку'),
    ('events',                  'Р2/Р3: события платформы и закрытие работы воркера'),
    ('notification_log',        'Р3: закрытие доставки'),
    ('lesson_reminders_sent',   'Р3: отметка воркера'),
    ('center_digest_runs',      'Р3: отметка воркера'),
    ('ai_jobs',                 'Р3: закрытие работы ИИ'),
    ('ai_usage',                'Р3: учёт уже потраченного'),
    ('lesson_confirmations',    'Р3: пишет только bot_worker'),
    ('centers',                 'Р12: нет center_id; название и пояс правятся, тариф и срок держит centers_protect_plan (0049)'),
    ('plans',                   'Р7: справочник платформы, пишет только миграция'),
    ('platform_admins',         'Р7: справочник платформы, пишет только миграция'),
    ('notification_event_types','Р7: справочник, пишет только миграция'),
    ('telegram_accounts',       'Р12: нет center_id; привязать и отвязать Telegram не зависит от оплаты'),
    ('telegram_link_codes',     'Р12: нет center_id; код привязки Telegram'),
    ('platform_payments',       'Р2/Р12: заявка на оплату — путь разблокировки (0051)'),
    ('subscription_reminders_sent', 'Р3: отметка планировщика (0052)'),
    ('funnel_stages',           'А (0055): глобальный справочник без center_id, пишет только миграция'),
    ('speech_conclusions',      'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('clinical_forms',          'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('referral_targets',        'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('teacher_schedule_sent',   'Р3: отметка планировщика (0097)'),
    ('debt_reminder_runs',      'Р3: отметка планировщика (0097)'),
    ('subscription_period_reminders_sent', 'Р3: отметка планировщика (0097)'),
    ('bot_accounts',            'Р12: нет center_id; бот-аккаунт родителя пишет только бот (0098)'),
    ('center_kinds',            'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('app_modules',             'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('center_kind_modules',     'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('booking_modes',           'Р1 (0109): глобальный справочник без center_id, пишет только миграция'),
    ('waitlist_statuses',       'Р7 (0109): глобальный справочник без center_id, пишет только миграция'),
    ('waitlist_digest_runs',    'Р3: отметка планировщика (0109)'),
    ('plan_modules',            'А-9 (0117): глобальный справочник без center_id, пишет только миграция')
$$;

revoke all on function public.readonly_guard_exempt_tables() from public, anon, authenticated, service_role;

create or replace function public.export_center_excluded_tables()
  returns table (table_name text, reason text)
  language sql
  immutable
  set search_path = ''
as $$
  values
    ('audit_log',                 'Своя функция export_center_audit() — за диапазон дат, у платящего центра самая большая таблица'),
    ('invitations',                'Р2: token — единственный секрет 7-дневного приглашения (0004); утечка = вход в центр ролью из приглашения'),
    ('lesson_voice_requests',      'Р2: путь к файлу голосового в Storage — секрет по факту (0041)'),
    ('ai_jobs',                    'Внутренняя очередь ИИ-обработки, не данные центра — результат уже в lesson_notes/monthly_reports'),
    ('ai_usage',                   'Внутренний учёт расхода ИИ (0053 Р3), не данные о ребёнке'),
    ('assistant_requests',         'Внутренний учёт попыток ассистента (0064): текста вопроса нет, расход — в ai_usage, тоже исключён'),
    ('bot_pending_actions',        'Контекст шага в Telegram-боте (0071 Р16): chat_id специалиста — не данные центра, результат действия уже в attendance/lesson_notes'),
    ('center_digest_runs',         'Отметка воркера (0050 Р3)'),
    ('events',                     'Внутренняя очередь доставки, не данные центра'),
    ('lesson_confirmations',       'Пишет только bot_worker (0050 Р3), техническая отметка подтверждения'),
    ('lesson_reminders_sent',      'Отметка воркера (0050 Р3)'),
    ('notification_log',           'Журнал доставки, не данные центра — что отправлено, не что произошло'),
    ('saved_filters',              'Личные наборы фильтров сотрудника (0094 Р6), не данные центра: имя — свободный текст, владельцу центра его видеть незачем'),
    ('subscription_reminders_sent', 'Отметка воркера (0052 Р3)'),
    ('teacher_schedule_sent',      'Отметка планировщика (0097)'),
    ('debt_reminder_runs',         'Отметка планировщика (0097)'),
    ('subscription_period_reminders_sent', 'Отметка планировщика (0097)'),
    ('payer_telegram_invites',     'Хеш одноразовой ссылки на бота (0098 Б6): след выдачи — в events, не данные центра'),
    ('platform_center_actions',    'Журнал ручных действий платформы (0099 Р1): причины пишет платформа, это не данные центра'),
    ('waitlist_digest_runs',       'Отметка планировщика (0109)'),
    ('center_module_overrides',    'Ручные решения платформы по модулям (0117 А-9): как журнал 0099 Р1 — не данные центра')
$$;

revoke all on function public.export_center_excluded_tables() from public, anon, authenticated, service_role;
