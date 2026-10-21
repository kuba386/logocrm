-- =============================================================================
-- 0115_booking_hold_limit.sql — онлайн-запись: лимит удержания окон заявками
--
-- Ревью написанного SQL этапа 19 (0109), пункт 5: заявка держит окно 24 часа,
-- лимит центра — 20 заявок в час с любых номеров; один человек мог спрятать
-- почти всю витрину. Решение владельца 21.10.2026 — лимит на специалиста.
-- Ревью архитектора плана — учтено ниже.
--
--   Р1. Окна держат не больше min(5, четверть свободных окон специалиста за
--       горизонт) неразобранных заявок. Абсолютный лимит не защищал
--       специалиста с малым числом окон (один день в неделю — шесть окон).
--       Ключ — специалист: телефон не проверяется, а лимит на центр собрал бы
--       все удержания на самом востребованном специалисте.
--   Р2. Место в лимите занимают только заявки, которые ещё могут пересечь
--       окно (конец после now + 30 минут, начало в горизонте), старые
--       первыми. Заявка на прошедшее время или за горизонтом место не держит.
--   Р3. Заявки сверх лимита не отклоняются: подача проходит, заявка ждёт
--       стойку без удержания — как заявка старше 24 часов (0109 Р5). Две
--       заявки на одно окно разводит подтверждение («Слот уже занят»).
--
-- Записано, не чинится:
--   - Порядок в лимите — по created_at (начало транзакции), а не по моменту
--     под замком специалиста: подача, ждавшая замок, может встать в лимит
--     раньше уже прошедшей. Окно ожидания — не дольше statement_timeout
--     public_booking (5 секунд).
--   - Лимит центра 20 заявок в час (0057 Р8) сам даёт отказ в обслуживании —
--     закрывается капчей на витрине, не в SQL.
-- =============================================================================


create or replace function public.booking_slots_unchecked(
  p_center_id  uuid,
  p_service_id uuid,
  p_teacher_id uuid,
  p_from       date,
  p_to         date
)
  returns table (teacher_id uuid, starts_at timestamptz, ends_at timestamptz)
  language plpgsql
  stable
  security invoker
  set search_path = ''
as $$
declare
  v_duration integer;
  v_tz       text;
  v_today    date;
  v_horizon  integer;
  v_step     integer;
begin
  -- Только вне пользовательской сессии: витрина (public_booking), подача
  -- заявки и дайджест (bot_worker). Грантов нет ни у кого; SECURITY INVOKER —
  -- ошибочный будущий грант упрётся в отсутствие табличных прав, а не отдаст
  -- окна любого центра по p_center_id (ревью SQL).
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  select s.duration_min into v_duration
    from public.services s
   where s.id = p_service_id and s.center_id = p_center_id
     and s.is_active and s.deleted_at is null and s.kind = 'individual';
  if v_duration is null then
    return;
  end if;

  if not exists (
    select 1 from public.teachers t
     where t.id = p_teacher_id and t.center_id = p_center_id
       and t.is_active and t.deleted_at is null and t.booking_mode = 'hours'
  ) then
    return;
  end if;

  v_tz := public.center_timezone(p_center_id);
  v_today := (now() at time zone v_tz)::date;
  select b.horizon_days, b.step_min into v_horizon, v_step
    from public.booking_settings_unchecked(p_center_id) b;
  v_horizon := coalesce(v_horizon, 14);
  v_step := coalesce(v_step, 30);

  return query
    with cand as (
      -- Локальное начало окна: дата + начало интервала + k шагов; окно целиком
      -- внутри интервала (длина интервала в минутах ≥ k·шаг + длительность).
      -- 0115: всегда весь горизонт — от него считается лимит удержания, и он
      -- не должен зависеть от того, какой день спросили.
      select (g.day_ts::date + h.starts_at + make_interval(mins => k.n * v_step)) at time zone v_tz as s
        from generate_series(v_today::timestamp, (v_today + v_horizon)::timestamp, interval '1 day') as g(day_ts)
        join public.teacher_work_hours h
          on h.teacher_id = p_teacher_id
         and h.center_id = p_center_id
         and h.deleted_at is null
         and h.weekday = extract(isodow from g.day_ts)::smallint
        cross join lateral (
          select (extract(epoch from (h.ends_at - h.starts_at)) / 60)::integer as len
        ) l
        cross join lateral generate_series(
          0, case when l.len < v_duration then -1 else (l.len - v_duration) / v_step end
        ) as k(n)
    ),
    free as materialized (
      select c.s
        from cand c
       where c.s >= now() + interval '30 minutes'
         -- Форма предиката EXCLUDE lessons_teacher_no_overlap (0006): тот же
         -- gist-индекс, замена занимает заменяющего, групповое занятие — тоже.
         and not exists (
           select 1 from public.lessons l
            where l.effective_teacher_id = p_teacher_id
              and l.deleted_at is null
              and l.status <> 'cancelled'
              and tstzrange(l.starts_at, l.ends_at) && tstzrange(c.s, c.s + make_interval(mins => v_duration))
         )
    ),
    -- 0115 Р1: окна держат не больше 5 заявок и не больше четверти свободных
    -- окон специалиста за горизонт — иначе пять заявок с выдуманных номеров
    -- прятали бы почти все окна специалиста, работающего один день в неделю.
    cap as (
      select least(5, greatest(1, count(*) / 4)) as n from free
    ),
    -- 0115 Р2: место в лимите занимают только заявки, которые ещё могут
    -- пересечь окно: моложе 24 часов, конец после now + 30 минут, начало до
    -- конца горизонта. Старые первыми — новые не вытесняют удержания родителей.
    holds as materialized (
      select r.starts_at, r.ends_at,
             row_number() over (order by r.created_at, r.id) as rn
        from public.booking_requests r
       where r.teacher_id = p_teacher_id
         and r.status = 'new'
         and r.created_at > now() - interval '24 hours'
         and r.ends_at > now() + interval '30 minutes'
         and r.starts_at < (v_today + v_horizon + 1)::timestamp at time zone v_tz
    )
    select p_teacher_id, f.s, f.s + make_interval(mins => v_duration)
      from free f
     where (f.s at time zone v_tz)::date between p_from and p_to
       -- Заявка из лимита держит окно за весь свой интервал (0109 Б7).
       and not exists (
         select 1 from holds h, cap
          where h.rn <= cap.n
            and tstzrange(h.starts_at, h.ends_at) && tstzrange(f.s, f.s + make_interval(mins => v_duration))
       )
     order by f.s;
end;
$$;

comment on function public.booking_slots_unchecked(uuid, uuid, uuid, date, date) is
  'Свободные окна специалиста в режиме hours (0109 Р4; 0115 — лимит удержания) — единственная копия правила окна: витрина, подача заявки и дайджест зовут только её. Окна держат первые min(5, четверть свободных окон за горизонт) живых заявок моложе 24 часов, которые ещё могут пересечь окно. Пустой результат на чужую/неактивную/групповую услугу и специалиста не в режиме hours. Внутренняя: SECURITY INVOKER (зовут definer-функции), грантов нет, отказ при auth.uid() is not null.';

revoke all on function public.booking_slots_unchecked(uuid, uuid, uuid, date, date) from public, anon, authenticated, service_role;


create index if not exists booking_requests_teacher_queue_idx
  on public.booking_requests (teacher_id, created_at, id) where status = 'new';
