-- pgTAP: лимит удержания окон заявками (0115).
--
-- Окна держат первые min(5, четверть свободных окон за горизонт) живых заявок
-- специалиста — старые первыми. Заявки на прошедшее время и за горизонтом
-- места не занимают; отклонение и возраст старше 24 часов освобождают место.
-- created_at разнесён явно: внутри транзакции now() один, и порядок решал бы
-- случайный id.
--
-- reset role не сбрасывает request.jwt.claims — tests_claims() явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(16);


-- Фикстура -------------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
values
  ('00000000-0000-0000-0000-000000000000','a1110000-0000-0000-0000-000000000002','authenticated','authenticated','registrar-0115@test.kg','','','','','','','','');

insert into public.centers (id, name, slug, plan, subscription_until, settings) values
  ('a1110000-0000-0000-0000-0000000000c1','Центр 0115','centr-0115','center', now() + interval '1 year',
   '{"timezone":"Asia/Bishkek","booking_enabled":true,"booking_horizon_days":14,"booking_step_min":30}'::jsonb);

insert into public.teachers (id, center_id, full_name, booking_mode) values
  ('a1110000-0000-0000-0000-000000000011','a1110000-0000-0000-0000-0000000000c1','Каждый день', 'hours'),
  ('a1110000-0000-0000-0000-000000000012','a1110000-0000-0000-0000-0000000000c1','Один день', 'hours');

insert into public.services (id, center_id, name, duration_min, kind) values
  ('a1110000-0000-0000-0000-000000000021','a1110000-0000-0000-0000-0000000000c1','Логопед',45,'individual');

insert into public.memberships (user_id, center_id, role) values
  ('a1110000-0000-0000-0000-000000000002','a1110000-0000-0000-0000-0000000000c1','registrar');

-- «Каждый день» — 9–18 все дни: окон много, лимит 5. «Один день» — 10:00–11:30
-- в день недели «послезавтра»: два окна в неделю, четыре за горизонт, лимит 1.
insert into public.teacher_work_hours (center_id, teacher_id, weekday, starts_at, ends_at)
select 'a1110000-0000-0000-0000-0000000000c1','a1110000-0000-0000-0000-000000000011', d, '09:00', '18:00'
  from generate_series(1, 7) d;
insert into public.teacher_work_hours (center_id, teacher_id, weekday, starts_at, ends_at)
values ('a1110000-0000-0000-0000-0000000000c1','a1110000-0000-0000-0000-000000000012',
        extract(isodow from public.center_today('a1110000-0000-0000-0000-0000000000c1') + 2)::smallint, '10:00', '11:30');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;

create or replace function public.t0115_at(p_days integer, p_time time)
  returns timestamptz language sql stable as $$
  select ((public.center_today('a1110000-0000-0000-0000-0000000000c1') + p_days) + p_time) at time zone 'Asia/Bishkek';
$$;

-- Видно ли окно специалиста «Каждый день» в момент p_at.
create or replace function public.t0115_visible(p_at timestamptz)
  returns boolean language sql stable as $$
  select exists (
    select 1 from public.booking_free_slots('centr-0115', 'a1110000-0000-0000-0000-000000000021',
                                            'a1110000-0000-0000-0000-000000000011') f
     where f.starts_at = p_at);
$$;

create or replace function public.t0115_submit(p_teacher uuid, p_at timestamptz, p_phone text)
  returns uuid language sql as $$
  select public.submit_booking_request('centr-0115', 'a1110000-0000-0000-0000-000000000021', p_teacher,
                                       p_at, 'Ребёнок ' || p_phone, 'Родитель', p_phone);
$$;

select public.tests_claims(null, null);


-- 1. Пять удерживают, шестая — нет ------------------------------------------------------------------

select lives_ok(
  $q$ select public.t0115_submit('a1110000-0000-0000-0000-000000000011', public.t0115_at(3, h::time), '07001110' || lpad(n::text, 2, '0'))
        from (values (1, '09:00'), (2, '10:00'), (3, '11:00'), (4, '12:00'), (5, '13:00'), (6, '14:00')) v(n, h) $q$,
  'Шесть заявок с шести номеров на разные окна проходят');

-- Порядок подачи — явно: 09:00 самая старая, 14:00 самая новая.
update public.booking_requests
   set created_at = now() - make_interval(mins => 70 - 10 * (right(parent_phone, 2))::integer)
 where teacher_id = 'a1110000-0000-0000-0000-000000000011';

select is(
  (select count(*)::int from unnest(array['09:00', '10:00', '11:00', '12:00', '13:00']::time[]) t
    where public.t0115_visible(public.t0115_at(3, t))),
  0, 'Окна пяти старших заявок скрыты');
select ok(public.t0115_visible(public.t0115_at(3, '14:00')),
  'Окно шестой заявки видно: она сверх лимита 5 и окна не держит');

select lives_ok(
  $q$ select public.t0115_submit('a1110000-0000-0000-0000-000000000011', public.t0115_at(3, '14:00'), '0700111007') $q$,
  'Седьмая заявка на окно шестой проходит — две заявки на окно разведёт подтверждение');
select ok(public.t0115_visible(public.t0115_at(3, '14:00')),
  'Новая заявка не вытесняет старшие: окно 14:00 по-прежнему видно');


-- 2. Отклонение и возраст освобождают место ---------------------------------------------------------

select public.tests_claims('a1110000-0000-0000-0000-000000000002', 'a1110000-0000-0000-0000-0000000000c1');
set local role authenticated;
select lives_ok(
  $q$ select public.decline_booking_request((select id from public.booking_requests where parent_phone = '+996700111002'), 'тест') $q$,
  'Стойка отклоняет заявку на 10:00');
reset role;
select public.tests_claims(null, null);

select ok(public.t0115_visible(public.t0115_at(3, '10:00')), 'Окно отклонённой заявки снова видно');
select ok(not public.t0115_visible(public.t0115_at(3, '14:00')),
  'Освободившееся место заняла шестая заявка — окно 14:00 скрыто');

update public.booking_requests set created_at = now() - interval '25 hours' where parent_phone = '+996700111003';
select ok(public.t0115_visible(public.t0115_at(3, '11:00')), 'Заявка старше 24 часов окно не держит');
select ok(not public.t0115_visible(public.t0115_at(3, '14:00')),
  'Место устаревшей заняла седьмая заявка — 14:00 по-прежнему скрыто');


-- 3. Прошедшие и дальние заявки места не занимают ---------------------------------------------------

-- Живые заявки моложе суток: 09, 12, 13, 14 (шестая), 14 (седьмая) — ровно пять.
-- Самые старые по подаче — прошедшая и за горизонтом; будь они в счёте, восьмая
-- заявка на 15:00 выпала бы из лимита и её окно было бы видно.
insert into public.booking_requests (center_id, service_id, teacher_id, starts_at, ends_at, child_name, parent_name, parent_phone, created_at)
values
  ('a1110000-0000-0000-0000-0000000000c1','a1110000-0000-0000-0000-000000000021','a1110000-0000-0000-0000-000000000011',
   now() - interval '2 hours', now() - interval '75 minutes', 'Прошедшая', 'Родитель', '+996700111091', now() - interval '3 hours'),
  ('a1110000-0000-0000-0000-0000000000c1','a1110000-0000-0000-0000-000000000021','a1110000-0000-0000-0000-000000000011',
   public.t0115_at(20, '09:00'), public.t0115_at(20, '09:45'), 'Дальняя', 'Родитель', '+996700111092', now() - interval '3 hours');

select public.tests_claims('a1110000-0000-0000-0000-000000000002', 'a1110000-0000-0000-0000-0000000000c1');
set local role authenticated;
select lives_ok(
  $q$ select public.decline_booking_request((select id from public.booking_requests where parent_phone = '+996700111006'), 'тест') $q$,
  'Стойка отклоняет шестую заявку — на 14:00 остаётся седьмая');
reset role;
select public.tests_claims(null, null);

select lives_ok(
  $q$ select public.t0115_submit('a1110000-0000-0000-0000-000000000011', public.t0115_at(3, '15:00'), '0700111008') $q$,
  'Восьмая заявка на 15:00');
select ok(not public.t0115_visible(public.t0115_at(3, '15:00')),
  'Восьмая держит окно: прошедшая и дальняя заявки места в лимите не заняли');


-- 4. Специалист с малым числом окон — лимит четверть ------------------------------------------------

select lives_ok(
  $q$ select public.t0115_submit('a1110000-0000-0000-0000-000000000012', public.t0115_at(d, '10:00'), '07001112' || lpad(d::text, 2, '0'))
        from unnest(array[2, 9]) d $q$,
  'Две заявки к специалисту с четырьмя окнами за горизонт');
update public.booking_requests set created_at = now() - interval '30 minutes' where parent_phone = '+996700111202';

select results_eq(
  $q$ select (f.starts_at at time zone 'Asia/Bishkek')::date - public.center_today('a1110000-0000-0000-0000-0000000000c1')
        from public.booking_free_slots('centr-0115', 'a1110000-0000-0000-0000-000000000021', 'a1110000-0000-0000-0000-000000000012') f
       where (f.starts_at at time zone 'Asia/Bishkek')::time = '10:00'
       order by f.starts_at $q$,
  $q$ values (9) $q$,
  'Лимит 1 (четверть от четырёх окон): старшая заявка держит своё окно, вторая — нет');


-- 5. Каталог ----------------------------------------------------------------------------------------

select ok(
  (select not p.prosecdef from pg_proc p where p.oid = 'public.booking_slots_unchecked(uuid,uuid,uuid,date,date)'::regprocedure)
  and (select bool_and(not has_function_privilege(r, 'public.booking_slots_unchecked(uuid,uuid,uuid,date,date)', 'EXECUTE'))
         from unnest(array['public', 'anon', 'authenticated', 'service_role', 'public_booking', 'bot_worker']) r),
  'Генератор по-прежнему SECURITY INVOKER и без грантов');

select * from finish();
rollback;
