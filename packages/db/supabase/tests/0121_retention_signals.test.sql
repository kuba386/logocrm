-- pgTAP: «Могут уйти» и причина передачи ИИ-чата (0121, этап 24).
--
-- students_at_risk: доступ только стойке (finance — нет: у него нет дат),
-- изоляция центров, правила absences/gone_quiet/not_renewed и исключения
-- (заморозка, новичок, окно 90 дней, будущее занятие индивидуальное и
-- групповое, вышедший из группы, отменённое будущее, свой статус без
-- присутствия), итоги и порядок. Причина передачи: колонка, триггер
-- перехода, повышение до complaint, неизвестный код, текст стойке.
-- reset role не сбрасывает claims — tests_claims явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Гранты --------------------------------------------------------------------------------------------

select ok(
  has_function_privilege('authenticated', 'public.students_at_risk(integer)', 'execute')
  and not has_function_privilege('anon', 'public.students_at_risk(integer)', 'execute')
  and not has_function_privilege('bot_worker', 'public.students_at_risk(integer)', 'execute'),
  'students_at_risk — authenticated, не anon и не бот');
select ok(
  has_table_privilege('authenticated', 'public.receptionist_handoff_reasons', 'SELECT')
  and not has_table_privilege('authenticated', 'public.receptionist_handoff_reasons', 'INSERT')
  and not has_table_privilege('authenticated', 'public.receptionist_chats', 'UPDATE'),
  'Справочник причин — только чтение; чаты authenticated не правит');
select ok(
  exists (select 1 from public.readonly_guard_exempt_tables() where table_name = 'receptionist_handoff_reasons'),
  'Справочник причин — в заборе readonly как глобальный');
select ok(
  not has_function_privilege('authenticated', 'public.event_messages(bigint)', 'execute')
  and has_function_privilege('bot_worker', 'public.event_messages(bigint)', 'execute'),
  'event_messages — по-прежнему только bot_worker');


-- 2. Фикстура ------------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01210000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0121@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 6) n;

insert into public.centers (id, name, slug, settings) values
  ('01210000-0000-0000-0000-0000000000c1', 'Центр 0121', 'centr-0121', '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb),
  ('01210000-0000-0000-0000-0000000000c2', 'Чужой 0121', 'chuzhoi-0121', '{"timezone":"Asia/Bishkek"}'::jsonb);

insert into public.teachers (id, center_id, full_name) values
  ('01210000-0000-0000-0000-0000000000b1', '01210000-0000-0000-0000-0000000000c1', 'Специалист 0121'),
  ('01210000-0000-0000-0000-0000000000b2', '01210000-0000-0000-0000-0000000000c2', 'Чужой специалист 0121');
insert into public.services (id, center_id, name, default_price_tiyin) values
  ('01210000-0000-0000-0000-000000000051', '01210000-0000-0000-0000-0000000000c1', 'Логопед 0121', 70000),
  ('01210000-0000-0000-0000-000000000052', '01210000-0000-0000-0000-0000000000c2', 'Логопед чужой', 70000);
insert into public.payers (id, center_id, full_name, phone) values
  ('01210000-0000-0000-0000-0000000000d1', '01210000-0000-0000-0000-0000000000c1', 'Мама 0121', '+996700012101'),
  ('01210000-0000-0000-0000-0000000000d2', '01210000-0000-0000-0000-0000000000c2', 'Мама чужая', '+996700012102');

-- 1 owner · 2 registrar · 3 teacher · 4 finance · 5 parent (c1) · 6 owner c2.
insert into public.memberships (user_id, center_id, role, teacher_id, payer_id) values
  ('01210000-0000-0000-0000-0000000000a1', '01210000-0000-0000-0000-0000000000c1', 'owner',     null, null),
  ('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1', 'registrar', null, null),
  ('01210000-0000-0000-0000-0000000000a3', '01210000-0000-0000-0000-0000000000c1', 'teacher',   '01210000-0000-0000-0000-0000000000b1', null),
  ('01210000-0000-0000-0000-0000000000a4', '01210000-0000-0000-0000-0000000000c1', 'finance',   null, null),
  ('01210000-0000-0000-0000-0000000000a5', '01210000-0000-0000-0000-0000000000c1', 'parent',    null, '01210000-0000-0000-0000-0000000000d1'),
  ('01210000-0000-0000-0000-0000000000a6', '01210000-0000-0000-0000-0000000000c2', 'owner',     null, null);

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;

-- Дети c1 (e01–e13) и c2 (e20). Номер ребёнка = сдвиг в часах: занятия
-- специалиста не пересекаются (EXCLUDE 0006).
insert into public.students (id, center_id, full_name, payer_id)
select ('01210000-0000-0000-0000-000000000e' || lpad(n::text, 2, '0'))::uuid,
       '01210000-0000-0000-0000-0000000000c1', 'Ребёнок ' || lpad(n::text, 2, '0'), '01210000-0000-0000-0000-0000000000d1'
  from generate_series(1, 17) n;
insert into public.students (id, center_id, full_name, payer_id) values
  ('01210000-0000-0000-0000-000000000e20', '01210000-0000-0000-0000-0000000000c2', 'Чужой 20', '01210000-0000-0000-0000-0000000000d2');

create function pg_temp.sid(n integer) returns uuid language sql immutable as $$
  select ('01210000-0000-0000-0000-000000000e' || lpad(n::text, 2, '0'))::uuid
$$;

-- Индивидуальное занятие ребёнка n через d дней (минус — в прошлом).
create function pg_temp.les(p_n integer, p_days integer, p_status text default 'planned') returns uuid
  language plpgsql as $$
declare
  v_id uuid := gen_random_uuid();
  v_c  uuid := case when p_n = 20 then '01210000-0000-0000-0000-0000000000c2'::uuid else '01210000-0000-0000-0000-0000000000c1'::uuid end;
  v_t  uuid := case when p_n = 20 then '01210000-0000-0000-0000-0000000000b2'::uuid else '01210000-0000-0000-0000-0000000000b1'::uuid end;
  v_s  uuid := case when p_n = 20 then '01210000-0000-0000-0000-000000000052'::uuid else '01210000-0000-0000-0000-000000000051'::uuid end;
  v_at timestamptz := date_trunc('day', now()) + make_interval(days => p_days, hours => p_n);
begin
  insert into public.lessons (id, center_id, teacher_id, service_id, student_id, status, starts_at, ends_at)
  values (v_id, v_c, v_t, v_s, (case when p_n = 20 then '01210000-0000-0000-0000-000000000e20'::uuid else pg_temp.sid(p_n) end),
          p_status, v_at, v_at + interval '45 minutes');
  return v_id;
end;
$$;

-- Отметка ребёнка n на занятии.
create function pg_temp.mark(p_n integer, p_lesson uuid, p_code text) returns void
  language sql as $$
  insert into public.attendance (center_id, lesson_id, student_id, status_id)
  select l.center_id, l.id, l.student_id, st.id
    from public.lessons l
    join public.attendance_statuses st on st.center_id = l.center_id and st.code = p_code
   where l.id = p_lesson
$$;

-- Свой статус центра: не визит и не пропуск («Перенос»).
insert into public.attendance_statuses (center_id, code, name, deducts_lesson, pays_teacher, counts_absence, is_present)
values ('01210000-0000-0000-0000-0000000000c1', 'moved', 'Перенос', false, false, false, false);

-- e01: два пропуска подряд, есть будущее занятие → только absences.
select pg_temp.mark(1, pg_temp.les(1, -10), 'present');
select pg_temp.mark(1, pg_temp.les(1, -5), 'absent');
select pg_temp.mark(1, pg_temp.les(1, -2), 'sick');
select pg_temp.les(1, 3);

-- e02: пропуски с неотмеченным прошедшим занятием между ними → серии нет (0071).
select pg_temp.mark(2, pg_temp.les(2, -9), 'absent');
select pg_temp.les(2, -6);
select pg_temp.mark(2, pg_temp.les(2, -3), 'absent');
select pg_temp.les(2, 3);

-- e03: был 20 дней назад, будущего нет → gone_quiet.
select pg_temp.mark(3, pg_temp.les(3, -20), 'present');

-- e04: пакет на 1 занятие израсходован, ends_at впереди, будущего нет → not_renewed.
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at, ends_at) values
  ('01210000-0000-0000-0000-000000005504', '01210000-0000-0000-0000-0000000000c1', pg_temp.sid(4),
   '01210000-0000-0000-0000-0000000000d1', 1, 70000, 70000, current_date - 30, current_date + 20);
select pg_temp.mark(4, pg_temp.les(4, -5), 'present');

-- e05: то же, но абонемент ушёл в архив → всё равно not_renewed.
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at, ends_at) values
  ('01210000-0000-0000-0000-000000005505', '01210000-0000-0000-0000-0000000000c1', pg_temp.sid(5),
   '01210000-0000-0000-0000-0000000000d1', 1, 70000, 70000, current_date - 30, current_date + 20);
select pg_temp.mark(5, pg_temp.les(5, -5), 'present');
-- 0090: в архив — только оплаченный за отработанное пакет.
insert into public.payments (center_id, payer_id, student_id, subscription_id, amount_tiyin, kind)
values ('01210000-0000-0000-0000-0000000000c1', '01210000-0000-0000-0000-0000000000d1', pg_temp.sid(5),
        '01210000-0000-0000-0000-000000005505', 70000, 'payment');
update public.subscriptions set deleted_at = now() where id = '01210000-0000-0000-0000-000000005505';

-- e06: заморожен сегодня, был 20 дней назад → не сигнал.
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at) values
  ('01210000-0000-0000-0000-000000005506', '01210000-0000-0000-0000-0000000000c1', pg_temp.sid(6),
   '01210000-0000-0000-0000-0000000000d1', 8, 560000, 70000, current_date - 40);
select pg_temp.mark(6, pg_temp.les(6, -20), 'present');
insert into public.subscription_freezes (center_id, subscription_id, period) values
  ('01210000-0000-0000-0000-0000000000c1', '01210000-0000-0000-0000-000000005506', daterange(current_date - 3, current_date + 10));

-- e07: новичок без отметок → не сигнал.
-- e08: последний визит 120 дней назад → вне окна, не сигнал.
select pg_temp.mark(8, pg_temp.les(8, -120), 'present');

-- e09 в группе с будущим занятием; e10 из группы вышел вчера.
select pg_temp.mark(9, pg_temp.les(9, -20), 'present');
select pg_temp.mark(10, pg_temp.les(10, -20), 'present');
insert into public.groups (id, center_id, name) values
  ('01210000-0000-0000-0000-000000009901', '01210000-0000-0000-0000-0000000000c1', 'Группа 0121');
insert into public.group_students (group_id, student_id, center_id, joined_at, left_at) values
  ('01210000-0000-0000-0000-000000009901', pg_temp.sid(9),  '01210000-0000-0000-0000-0000000000c1', current_date - 60, null),
  ('01210000-0000-0000-0000-000000009901', pg_temp.sid(10), '01210000-0000-0000-0000-0000000000c1', current_date - 60, current_date - 1);
insert into public.lessons (id, center_id, teacher_id, service_id, group_id, status, starts_at, ends_at) values
  ('01210000-0000-0000-0000-00000000ff01', '01210000-0000-0000-0000-0000000000c1', '01210000-0000-0000-0000-0000000000b1',
   '01210000-0000-0000-0000-000000000051', '01210000-0000-0000-0000-000000009901', 'planned',
   date_trunc('day', now()) + interval '4 days 23 hours', date_trunc('day', now()) + interval '4 days 23 hours 45 minutes');

-- e11: единственное будущее занятие отменено → gone_quiet.
select pg_temp.mark(11, pg_temp.les(11, -20), 'present');
select pg_temp.les(11, 3, 'cancelled');

-- e12: свежая отметка своим статусом без присутствия, визит 30 дней назад → gone_quiet.
select pg_temp.mark(12, pg_temp.les(12, -30), 'present');
select pg_temp.mark(12, pg_temp.les(12, -3), 'moved');

-- e13: архивный ученик с пропусками → не сигнал.
select pg_temp.mark(13, pg_temp.les(13, -5), 'absent');
select pg_temp.mark(13, pg_temp.les(13, -2), 'absent');
update public.students set status = 'archived' where id = pg_temp.sid(13);

-- e14: пакет закончился 200 дней назад, теперь платит разово и был 5 дней
-- назад, не записан → не «не продлил» (абонемент вне окна) и не «тихий».
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at, ends_at) values
  ('01210000-0000-0000-0000-000000005514', '01210000-0000-0000-0000-0000000000c1', pg_temp.sid(14),
   '01210000-0000-0000-0000-0000000000d1', 8, 560000, 70000, current_date - 300, current_date - 200);
select pg_temp.mark(14, pg_temp.les(14, -5), 'present');

-- e15: абонемент истёк вчера, последнее списание с него 5 дней назад → not_renewed.
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at, ends_at) values
  ('01210000-0000-0000-0000-000000005515', '01210000-0000-0000-0000-0000000000c1', pg_temp.sid(15),
   '01210000-0000-0000-0000-0000000000d1', 8, 560000, 70000, current_date - 30, current_date - 1);
select pg_temp.mark(15, pg_temp.les(15, -5), 'present');

-- e16: на паузе с пропусками → не сигнал (только status = active).
select pg_temp.mark(16, pg_temp.les(16, -5), 'absent');
select pg_temp.mark(16, pg_temp.les(16, -2), 'absent');
update public.students set status = 'paused' where id = pg_temp.sid(16);

-- e20 (c2): пропуски подряд и тишина — не должен попасть к c1.
select pg_temp.mark(20, pg_temp.les(20, -5), 'absent');
select pg_temp.mark(20, pg_temp.les(20, -2), 'absent');


-- 3. Доступ ----------------------------------------------------------------------------------------------

select tests_claims(null, null);
select throws_ok($q$ select public.students_at_risk() $q$, '42501', null, 'Без сессии — отказ');
select tests_claims('01210000-0000-0000-0000-0000000000a3', '01210000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.students_at_risk() $q$, '42501', null, 'Специалист — отказ');
select tests_claims('01210000-0000-0000-0000-0000000000a4', '01210000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.students_at_risk() $q$, '42501', null, 'Финансист — отказ: у него нет дат занятий (0031)');
select tests_claims('01210000-0000-0000-0000-0000000000a5', '01210000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.students_at_risk() $q$, '42501', null, 'Родитель — отказ');
select tests_claims('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.students_at_risk() $q$, 'Регистратор видит список');


-- 4. Правила ----------------------------------------------------------------------------------------------

select tests_claims('01210000-0000-0000-0000-0000000000a1', '01210000-0000-0000-0000-0000000000c1');
create temporary table r as select public.students_at_risk(50) as j;
create temporary table rr as
  select (e ->> 'student_id')::uuid as student_id,
         array(select jsonb_array_elements_text(e -> 'reasons') order by 1) as reasons,
         o as ord
    from r, jsonb_array_elements(j -> 'top') with ordinality as x(e, o);

select is((select reasons from rr where student_id = pg_temp.sid(1)), array['absences'],
  'Два пропуска подряд при будущем занятии — только absences («Болел» тоже пропуск, как в 0071)');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(2) $$,
  'Неотмеченное прошедшее занятие между пропусками рвёт серию (0071)');
select is((select reasons from rr where student_id = pg_temp.sid(3)), array['gone_quiet'],
  'Не был 14+ дней и не записан — gone_quiet');
select is((select reasons from rr where student_id = pg_temp.sid(4)), array['not_renewed'],
  'Пакет израсходован, срок ещё не вышел, не записан — not_renewed');
select is((select reasons from rr where student_id = pg_temp.sid(5)), array['not_renewed'],
  'Архивный абонемент не прячет ребёнка из not_renewed');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(6) $$, 'Заморожен сегодня — не сигнал');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(7) $$, 'Новичок без отметок — не сигнал');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(8) $$, 'Последняя отметка 120 дней назад — вне окна');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(9) $$,
  'Будущее групповое занятие — через lesson_participants, не сигнал');
select is((select reasons from rr where student_id = pg_temp.sid(10)), array['gone_quiet'],
  'Вышел из группы — её будущие занятия не его');
select is((select reasons from rr where student_id = pg_temp.sid(11)), array['gone_quiet'],
  'Отменённое будущее занятие не считается записью');
select is((select reasons from rr where student_id = pg_temp.sid(12)), array['gone_quiet'],
  'Свой статус без присутствия — не визит (is_present, 0055)');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(13) $$, 'Архивный ученик — не сигнал');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(14) $$,
  'Пакет закончился 200 дней назад, платит разово — не «не продлил»');
select is((select reasons from rr where student_id = pg_temp.sid(15)), array['not_renewed'],
  'Абонемент истёк, списание с него в окне — not_renewed');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(16) $$, 'Ученик на паузе — не сигнал');
select is_empty($$ select 1 from rr where student_id = pg_temp.sid(17) $$, 'Ребёнок без отметок — не сигнал');
select is_empty($$ select 1 from rr where student_id = '01210000-0000-0000-0000-000000000e20' $$,
  'Ребёнок другого центра не попадает в список');


-- 5. Итоги и порядок ------------------------------------------------------------------------------------

select is((select (j ->> 'total')::int from r), 8, 'Всего: e01, e03, e04, e05, e10, e11, e12, e15');
select is((select j -> 'by_reason' from r),
  '{"absences": 1, "gone_quiet": 4, "not_renewed": 3}'::jsonb, 'Счётчики по причинам считает база');
select is((select student_id from rr where ord = 1), pg_temp.sid(1), 'Пропуски — первыми');
select is((select jsonb_array_length(public.students_at_risk(2) -> 'top')), 2, 'p_top режет только top');
select is((select (public.students_at_risk(2) ->> 'total')::int), 8, '…но не total');
select is((select jsonb_array_length(public.students_at_risk(1000) -> 'top')), 8, 'Огромный p_top не ломает выдачу (потолок 50)');
select is((select jsonb_array_length(public.students_at_risk(-1) -> 'top')), 0, 'Отрицательный p_top — пустой top');

select tests_claims('01210000-0000-0000-0000-0000000000a6', '01210000-0000-0000-0000-0000000000c2');
select is((select (public.students_at_risk() ->> 'total')::int), 1, 'Владелец c2 видит только своего ребёнка');
select tests_claims('01210000-0000-0000-0000-0000000000a1', '01210000-0000-0000-0000-0000000000c1');


-- 6. Причина передачи ИИ-чата -----------------------------------------------------------------------------

select tests_claims(null, null);
select lives_ok($q$ select public.receptionist_consent(7001210, 'centr-0121') $q$, 'ИИ-чат открыт');
create temporary table chat as
  select id from public.receptionist_chats where center_id = '01210000-0000-0000-0000-0000000000c1';

select is(public.receptionist_handoff(7001210, 'complaint'), true, 'Жалоба — передача человеку');
select is((select state || ':' || handoff_reason from public.receptionist_chats where id = (select id from chat)),
  'handed_off:complaint', 'Причина записана в чат');
create temporary table ev as
  select max(id) as id from public.events
   where type = 'receptionist.handoff' and center_id = '01210000-0000-0000-0000-0000000000c1';
select is((select payload ->> 'reason' from public.events where id = (select id from ev)), 'complaint', 'Событие — с причиной complaint');
select ok(
  (select bool_and(m.message like '%родитель недоволен%') and count(*) > 0
     from public.event_messages((select id from ev)) m),
  'Стойка читает «родитель недоволен» — текст из справочника');
select is(
  (select count(*)::int from public.receptionist_handoff_reasons where code in ('limit', 'unavailable', 'unsure', 'asked')
      and why_text in ('— закончился лимит ИИ-администратора', '— ИИ-администратор сейчас недоступен',
                       '— бот не понял вопрос', '— родитель попросил человека')),
  4, 'Старые причины — те же тексты, что в 0119');

select is(public.receptionist_handoff(7001210, 'complaint'), true, 'Повторная жалоба в переданном чате');
select is(
  (select count(*)::int from public.events where type = 'receptionist.handoff' and center_id = '01210000-0000-0000-0000-0000000000c1'),
  1, 'Повторная жалоба не шлёт второе событие');

select tests_claims('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.receptionist_return((select id from chat)) $q$, 'Вернуть разговор ИИ');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), null,
  'Возврат ИИ сбрасывает причину');
select lives_ok($q$ select public.receptionist_take((select id from chat)) $q$,
  '«Взять разговор» без причины не падает на check');
select tests_claims(null, null);
select throws_ok(
  $q$ update public.receptionist_chats set handoff_reason = null where id = (select id from chat) $q$,
  '23514', null, 'У переданного разговора причина обязательна (check строгий)');
select tests_claims('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), 'staff',
  'Взял сотрудник — причина staff');

select tests_claims(null, null);
select is(public.receptionist_handoff(7001210, 'complaint'), true, 'Жалоба в разговоре сотрудника');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), 'complaint',
  'Жалоба повышает причину в уже переданном чате');
select is(
  (select count(*)::int from public.events where type = 'receptionist.handoff' and center_id = '01210000-0000-0000-0000-0000000000c1'),
  2, 'Повышение — одно новое событие стойке');

select tests_claims('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1');
select public.receptionist_return((select id from chat));
select lives_ok($q$ select public.receptionist_reply((select id from chat), 'Здравствуйте!') $q$,
  'Ответ сотрудника в разговоре ИИ');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), 'staff',
  'Ответ сотрудника — причина staff');
select public.receptionist_return((select id from chat));
select tests_claims(null, null);
select is(public.receptionist_handoff(7001210, 'drop table'), true, 'Неизвестная причина не бросает');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), 'unsure',
  'Неизвестная причина приводится к unsure');

select tests_claims('01210000-0000-0000-0000-0000000000a2', '01210000-0000-0000-0000-0000000000c1');
select public.receptionist_return((select id from chat));
select tests_claims(null, null);
select throws_ok(
  $q$ update public.receptionist_chats set handoff_reason = 'complaint' where id = (select id from chat) $q$,
  '23514', null, 'Причина у разговора, который ведёт ИИ, — нарушение формы (check)');
select lives_ok(
  $q$ update public.receptionist_chats set state = 'closed' where id = (select id from chat) $q$,
  'Закрытие сбрасывает причину триггером — check не мешает');
select is((select handoff_reason from public.receptionist_chats where id = (select id from chat)), null,
  'У закрытого разговора причины нет');

select * from finish();
rollback;
