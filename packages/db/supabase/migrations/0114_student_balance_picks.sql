-- =============================================================================
-- 0114_student_balance_picks.sql — student_balance: абонемент ребёнка одним проходом
--
-- Повод (прод, 02.12.2026, после 0113): select count(*) from student_balance
-- под владельцем kadamlogo — ~200 мс на 46 учеников и 118 абонементов. Вью
-- (0087) звала student_balance_pick(s.id) на каждого ученика, а та — на
-- каждый абонемент subscription_state → subscription_visible_to_caller:
-- my_role(), can_payments(), current_center(), parent_of_student — заново на
-- строку. Один проход по центру с одной проверкой роли — ~10–25 мс; на
-- данных прода результат совпал со старым построчно (46 из 46).
--
-- Решения (ревью архитектора плана: дыр в изоляции нет, 5 замечаний — все
-- закрыты):
--   Р1. student_balance_picks() — definer, роль один раз: can_payments()
--       (owner/admin/registrar/finance — ровно те, кому RLS subscriptions
--       отдаёт строки) видят абонементы центра, parent — по
--       parent_of_student, прочие — пусто. То же множество, что RLS плюс
--       subscription_visible_to_caller (0026). Прямой вызов через rpc новых
--       данных не открывает.
--   Р2. Правило выбора — то же, что в student_balance_pick (0015): только
--       active/exhausted/frozen; не frozen раньше frozen, ends_at по
--       возрастанию (NULL последним), затем created_at, id. Копии правила:
--       0015 student_balance_pick (эталон для забора pgTAP 0114, экраны её
--       больше не читают) и 0077 bot_balance. МЕНЯЕШЬ ЗДЕСЬ — МЕНЯЙ ТАМ.
--   Р3. Состояние — subscription_state_unchecked (0015), источник истины;
--       считается один раз на абонемент (materialized), фильтр и выбор —
--       поверх.
--   Р4. Наружу — только то, что нужно вью: без lesson_price_tiyin, чтобы у
--       денег не появился второй путь в обход принятых RPC.
--   Р5. lessons_left — тело subscription_lessons_left (0010): NULL и для
--       безлимита, и для «нет абонемента» (известная двусмысленность, не
--       меняем — различает active_subscription_id).
--
-- Принято: запрос по одному ученику (карточка) теперь обходит абонементы
-- всего центра — как уже делают lesson_debt_account() и
-- student_subscriptions_overdue(). На 118 абонементах это ~10–25 мс.
-- =============================================================================


-- 1. student_balance_picks (Р1–Р5) ---------------------------------------------------------------

create or replace function public.student_balance_picks()
  returns table (
    student_id      uuid,
    subscription_id uuid,
    ends_at         date,
    state           text,
    lessons_left    integer
  )
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
#variable_conflict use_column
declare
  v_center uuid := public.current_center();
  v_staff  boolean;
  v_parent boolean;
begin
  if auth.uid() is null or v_center is null then
    return;
  end if;

  v_staff  := public.can_payments();
  v_parent := not v_staff and coalesce(public.my_role(), '') = 'parent';
  if not (v_staff or v_parent) then
    return;
  end if;

  return query
    with c as materialized (
      select s.student_id, s.id, s.ends_at, s.created_at,
             s.lessons_total, s.lessons_used, s.lessons_written_off,
             public.subscription_state_unchecked(s.id) as state
        from public.subscriptions s
       where s.center_id = v_center
         and s.deleted_at is null
         and s.status <> 'cancelled'
         and (v_staff or public.parent_of_student(s.student_id))
    )
    select distinct on (c.student_id)
           c.student_id, c.id, c.ends_at, c.state,
           case when c.lessons_total is null then null
                else c.lessons_total - c.lessons_used - c.lessons_written_off end
      from c
     where c.state in ('active', 'exhausted', 'frozen')
     order by c.student_id, (c.state = 'frozen') asc, c.ends_at asc nulls last, c.created_at, c.id;
end;
$$;
comment on function public.student_balance_picks() is
  '0114: абонемент каждого ребёнка центра для student_balance одним проходом. owner/admin/registrar/finance — весь центр, parent — свои дети, прочие — пусто. Правило выбора — копия student_balance_pick (0015) и bot_balance (0077): меняешь одно — меняй все.';

revoke all on function public.student_balance_picks() from public, anon, service_role;
grant execute on function public.student_balance_picks() to authenticated;

comment on function public.student_balance_pick(uuid) is
  '0015: абонемент ребёнка по правилу выбора. С 0114 экраны её не читают — эталон для забора pgTAP 0114 (student_balance = это вычисление по ролям).';


-- 2. student_balance — тело 0087, абонемент из student_balance_picks ---------------------------------

-- из 0087_lesson_debt_settlement.sql
create or replace view public.student_balance
  with (security_invoker = true)
as
  select
    s.id                                        as student_id,
    s.center_id,
    b.subscription_id                           as active_subscription_id,
    b.lessons_left                              as lessons_left,
    b.ends_at,
    coalesce(a.debt_tiyin, 0)::integer          as debt_tiyin,
    coalesce(a.overdrawn_tiyin, 0)::integer     as overdrawn_tiyin,
    b.state,
    coalesce(o.overdue_tiyin, 0)::integer       as subscription_overdue_tiyin,
    o.payer_id                                  as subscription_overdue_payer_id,
    coalesce(a.credit_tiyin, 0)::integer        as lesson_credit_tiyin
  from public.students_brief() s
  left join public.student_balance_picks() b on b.student_id = s.id
  left join public.lesson_debt_account() a on a.student_id = s.id
  left join public.student_subscriptions_overdue() o on o.student_id = s.id;

-- create or replace сохраняет ACL; повторяем явно (правило 0010).
revoke all on table public.student_balance from public, anon, authenticated;
grant select on table public.student_balance to authenticated;
