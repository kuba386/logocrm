-- 0120 — Этап 23: здоровье центров для пульта владельца (/admin).
--
-- Одна read-only функция platform_center_health(): строка на живой центр —
-- срок, подарок, прайс, активность за 7/30 дней, охват родителей и
-- Telegram, расход ИИ за месяц и риск по правилам (не модель).
-- Новых таблиц и индексов нет.
--
-- Решения после ревью architect (7.12.2026, 12 находок):
--   Р1  Просрочка и «нет даты» — свои причины из center_write_state(), без
--       своего сравнения дат (0050 Р11). expiring — только у живых центров
--       с 0..7 днями; quiet — только у тех, кто может писать.
--   Р2  paid по centers.plan врёт для подарка: отдельные on_paid_plan и
--       gifted (grant после последней подтверждённой оплаты — логика 0099
--       platform_gifted_since_payment, повторена в запросе, без повторной
--       проверки прав на строку). list_price_tiyin — то же условие, что
--       platform_summary.mrr_tiyin: сумма по строкам равна итогу.
--   Р3  Активность сотрудников — по своим следам (lessons.created_by,
--       attendance.marked_by, payments.created_by), а не по
--       auth.users.last_sign_in_at: он не обновляется при продлении токена.
--       Администраторы платформы в счёт не входят. В выдаче только число.
--   Р4  quiet и unused — только у центров старше 7 дней (centers.created_at:
--       продление пробного срока двигает срок, не возраст). Trial до конца —
--       своя причина trial_ending (≤ 3 дней), а не expiring: иначе вся
--       вторая неделя пробного периода горела бы риском.
--       unused — нет ни одного живого неотменённого занятия.
--   Р5  Деньги ИИ — только sum(ai_usage.cost_tiyin): ход бота уже пишет туда
--       строку kind='receptionist'. receptionist_turns — только счётчик
--       status='done' (семантика лимита в receptionist_begin).
--   Р6  Месяц — формула лимита 0053/0119 в поясе центра; 7/30 дней —
--       скользящие окна от now(), пояс им не нужен.
--   Р7  Платёж как активность — по created_at (внесённый задним числом —
--       сегодняшняя работа). Счётчик — kind='payment' без отмены по
--       voids_payment_id.
--   Р8  Родители: distinct coalesce(payer_id, user_id); parents_tg — с живым
--       telegram_accounts, parents_web — не bot_accounts; знаменатель
--       payers_total.
--   Р9  Один проход на источник: CTE с group by center_id по окну 30 дней,
--       затем left join. Пояс считается один раз в base.
--   Р10 Фильтры deleted_at: centers, lessons (и отметки удалённых занятий),
--       students (+ status <> 'archived'), payers.
--   Р11 lessons_done_7d — starts_at в [now()-7d, now()], status='done'.
--   Р12 security definer, is_platform_admin() первой строкой, гранты как у
--       platform_* 0052/0099; из auth.users в выдачу ничего не уходит.

create or replace function public.platform_center_health()
  returns table (
    center_id                uuid,
    name                     text,
    plan                     text,
    plan_name                text,
    is_trial                 boolean,
    on_paid_plan             boolean,
    gifted                   boolean,
    write_state              text,
    days_left                integer,
    open_claims              integer,
    list_price_tiyin         integer,
    age_days                 integer,
    lessons_done_7d          integer,
    lessons_done_30d         integer,
    attendance_7d            integer,
    payments_7d              integer,
    staff_active_7d          integer,
    last_activity_at         timestamptz,
    students_active          integer,
    payers_total             integer,
    parents_web              integer,
    parents_tg               integer,
    staff_total              integer,
    staff_telegram           integer,
    ai_cost_tiyin_month      bigint,
    receptionist_turns_month integer,
    risk                     text,
    risk_reasons             text[]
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
    with base as (
      select c.id, c.name, c.plan, c.created_at,
             public.center_timezone(c.id) as tz,
             public.center_write_state(c.id) as ws,
             case when c.plan = 'trial' then c.trial_ends_at else c.subscription_until end as until
        from public.centers c
       where c.deleted_at is null
    ),
    -- Р3: служебные действия владельца платформы не раздувают активность.
    platform_users as (
      select u.id
        from auth.users u
        join public.platform_admins pa on pa.email = lower(u.email)
    ),
    les as (
      select l.center_id,
             count(*) filter (where l.status = 'done' and l.starts_at >= now() - interval '7 days'  and l.starts_at <= now())::integer as done_7d,
             count(*) filter (where l.status = 'done' and l.starts_at >= now() - interval '30 days' and l.starts_at <= now())::integer as done_30d,
             max(greatest(l.created_at, l.updated_at)) as last_at
        from public.lessons l
       where l.deleted_at is null
         and (l.starts_at >= now() - interval '30 days' or l.updated_at >= now() - interval '30 days')
       group by l.center_id
    ),
    att as (
      select a.center_id,
             count(*) filter (where a.marked_at >= now() - interval '7 days')::integer as cnt_7d,
             max(a.marked_at) as last_at
        from public.attendance a
        join public.lessons l on l.id = a.lesson_id and l.deleted_at is null
       where a.marked_at >= now() - interval '30 days'
       group by a.center_id
    ),
    pay as (
      select p.center_id,
             count(*) filter (where p.created_at >= now() - interval '7 days'
                                and p.kind = 'payment'
                                and not exists (select 1 from public.payments v
                                                 where v.voids_payment_id = p.id and v.center_id = p.center_id))::integer as cnt_7d,
             max(p.created_at) as last_at
        from public.payments p
       where p.created_at >= now() - interval '30 days'
       group by p.center_id
    ),
    stu as (
      select s.center_id,
             count(*) filter (where s.status <> 'archived')::integer as active,
             max(s.created_at) filter (where s.created_at >= now() - interval '30 days') as last_at
        from public.students s
       where s.deleted_at is null
       group by s.center_id
    ),
    actors as (
      select x.center_id, count(distinct x.user_id)::integer as cnt
        from (
          select l.center_id, l.created_by as user_id
            from public.lessons l
           where l.deleted_at is null and l.created_at >= now() - interval '7 days'
          union
          select a.center_id, a.marked_by
            from public.attendance a
           where a.marked_at >= now() - interval '7 days'
          union
          select p.center_id, p.created_by
            from public.payments p
           where p.created_at >= now() - interval '7 days'
        ) x
       where x.user_id is not null
         and not exists (select 1 from platform_users pu where pu.id = x.user_id)
       group by x.center_id
    ),
    payers_live as (
      select p.center_id, count(*)::integer as cnt
        from public.payers p
       where p.deleted_at is null
       group by p.center_id
    ),
    parents as (
      select m.center_id,
             count(distinct coalesce(m.payer_id, m.user_id)) filter (
               where not exists (select 1 from public.bot_accounts ba where ba.user_id = m.user_id))::integer as web,
             count(distinct coalesce(m.payer_id, m.user_id)) filter (
               where exists (select 1 from public.telegram_accounts t
                              where t.user_id = m.user_id and t.unlinked_at is null))::integer as tg
        from public.memberships m
       where m.role = 'parent'
       group by m.center_id
    ),
    staff as (
      select m.center_id,
             count(distinct m.user_id)::integer as total,
             count(distinct m.user_id) filter (
               where exists (select 1 from public.telegram_accounts t
                              where t.user_id = m.user_id and t.unlinked_at is null))::integer as tg
        from public.memberships m
       where m.role <> 'parent'
         and not exists (select 1 from platform_users pu where pu.id = m.user_id)
       group by m.center_id
    ),
    -- Р6: граница месяца — та же формула, что у лимитов 0053/0119.
    ai as (
      select b.id as center_id,
             (select coalesce(sum(u.cost_tiyin), 0)::bigint
                from public.ai_usage u
               where u.center_id = b.id
                 and u.created_at >= date_trunc('month', now() at time zone b.tz) at time zone b.tz) as cost,
             (select count(*)::integer
                from public.receptionist_turns t
               where t.center_id = b.id and t.status = 'done'
                 and t.created_at >= date_trunc('month', now() at time zone b.tz) at time zone b.tz) as turns
        from base b
    ),
    claims as (
      select pp.center_id, count(*)::integer as open_cnt
        from public.platform_payments pp
       where pp.confirmed_at is null and pp.rejected_at is null and pp.withdrawn_at is null
       group by pp.center_id
    ),
    gift as (
      select b.id as center_id,
             exists (
               select 1 from public.platform_center_actions ca
                where ca.center_id = b.id and ca.action = 'grant'
                  and ca.created_at > coalesce((select max(pp.confirmed_at) from public.platform_payments pp
                                                 where pp.center_id = b.id), '-infinity'::timestamptz)
             ) as gifted
        from base b
    ),
    calc as (
      select b.id, b.name, b.plan, coalesce(pl.name, b.plan) as plan_name,
             b.plan = 'trial' as is_trial,
             b.plan <> 'trial' as on_paid_plan,
             b.plan <> 'trial' and g.gifted as gifted,
             b.ws,
             case when b.until is null then null
                  else ((b.until at time zone b.tz)::date - (now() at time zone b.tz)::date)::integer end as days_left,
             coalesce(cl.open_cnt, 0) as open_claims,
             -- Р2: условие platform_summary.mrr_tiyin (0052) буквально.
             case when b.plan <> 'trial' and b.ws = 'ok' then coalesce(pl.price_tiyin, 0) else 0 end as list_price,
             floor(extract(epoch from now() - b.created_at) / 86400)::integer as age_days,
             coalesce(les.done_7d, 0) as done_7d,
             coalesce(les.done_30d, 0) as done_30d,
             coalesce(att.cnt_7d, 0) as att_7d,
             coalesce(pay.cnt_7d, 0) as pay_7d,
             coalesce(act.cnt, 0) as staff_7d,
             nullif(greatest(coalesce(les.last_at, '-infinity'::timestamptz), coalesce(att.last_at, '-infinity'::timestamptz),
                             coalesce(pay.last_at, '-infinity'::timestamptz), coalesce(stu.last_at, '-infinity'::timestamptz)),
                    '-infinity'::timestamptz) as last_at,
             coalesce(stu.active, 0) as students_active,
             coalesce(pv.cnt, 0) as payers_total,
             coalesce(par.web, 0) as parents_web,
             coalesce(par.tg, 0) as parents_tg,
             coalesce(st.total, 0) as staff_total,
             coalesce(st.tg, 0) as staff_tg,
             ai.cost as ai_cost,
             ai.turns as ai_turns,
             -- Р4: unused — ни одного живого неотменённого занятия за всё время.
             not exists (
               select 1 from public.lessons l
                where l.center_id = b.id and l.deleted_at is null and l.status <> 'cancelled'
             ) as no_lessons
        from base b
        left join public.plans pl on pl.code = b.plan
        left join les            on les.center_id = b.id
        left join att            on att.center_id = b.id
        left join pay            on pay.center_id = b.id
        left join stu            on stu.center_id = b.id
        left join actors act     on act.center_id = b.id
        left join payers_live pv on pv.center_id = b.id
        left join parents par    on par.center_id = b.id
        left join staff st       on st.center_id = b.id
        left join claims cl      on cl.center_id = b.id
        join ai                  on ai.center_id = b.id
        join gift g              on g.center_id = b.id
    ),
    reasons as (
      select c.*,
             array_remove(array[
               case when c.days_left is null then 'no_date' end,
               case when c.days_left is not null and c.ws <> 'ok' then 'expired' end,
               case when c.ws = 'ok' and not c.is_trial and c.days_left between 0 and 7
                         and c.open_claims = 0 then 'expiring' end,
               case when c.ws = 'ok' and c.is_trial and c.days_left between 0 and 3
                         and c.open_claims = 0 then 'trial_ending' end,
               case when c.ws = 'ok' and not c.is_trial and c.age_days > 7
                         and (c.last_at is null or c.last_at < now() - interval '7 days') then 'quiet' end,
               case when c.ws = 'ok' and c.is_trial and c.age_days > 7 and c.no_lessons then 'unused' end
             ]::text[], null) as rr
        from calc c
    )
    select r.id, r.name, r.plan, r.plan_name, r.is_trial, r.on_paid_plan, r.gifted, r.ws,
           r.days_left, r.open_claims, r.list_price, r.age_days,
           r.done_7d, r.done_30d, r.att_7d, r.pay_7d, r.staff_7d, r.last_at,
           r.students_active, r.payers_total, r.parents_web, r.parents_tg,
           r.staff_total, r.staff_tg, r.ai_cost, r.ai_turns,
           coalesce(r.rr[1], 'ok'), r.rr
      from reasons r
     order by (cardinality(r.rr) = 0), r.days_left nulls first, r.name;
end;
$$;

comment on function public.platform_center_health() is
  'Здоровье живых центров для /admin (0120): срок и подарок, прайс по условию platform_summary.mrr_tiyin, активность 7/30 дней по своим следам, охват родителей и Telegram, расход ИИ за месяц в поясе центра, риск по правилам (no_date, expired, expiring, trial_ending, quiet, unused). Из auth.users — только агрегаты.';

revoke all on function public.platform_center_health() from public, anon, service_role;
grant execute on function public.platform_center_health() to authenticated;
