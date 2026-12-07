-- pgTAP: здоровье центров для пульта владельца (0120, этап 23).
--
-- Доступ только платформе; причины риска по правилам Р1/Р4 (просрочка, нет
-- даты, истекает, конец пробного, тихий, не начал); подарок и прайс равны
-- platform_summary (Р2); активность по своим следам без админа платформы
-- (Р3); деньги ИИ — только ai_usage, ходы бота — счётчик (Р5); месяц в
-- поясе центра (Р6); удалённые строки не считаются (Р10); в выдаче нет
-- email и времён входа (Р12).
-- reset role не сбрасывает claims — tests_claims явно перед каждым блоком.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Гранты и форма выдачи ------------------------------------------------------------------------

select ok(
  has_function_privilege('authenticated', 'public.platform_center_health()', 'execute')
  and not has_function_privilege('anon', 'public.platform_center_health()', 'execute')
  and not has_function_privilege('service_role', 'public.platform_center_health()', 'execute'),
  'platform_center_health: только authenticated (проверка прав — внутри)');

select ok(
  pg_get_function_result('public.platform_center_health()'::regprocedure) !~* '(email|sign_in|phone)',
  'В выдаче нет email, телефонов и времён входа — только агрегаты (Р12)');


-- 2. Фикстура -------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email, email_confirmed_at,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01200000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0120@test.kg', now(), '', '', '', '', '', '', '', ''
  from generate_series(1, 6) n;

-- 1 — администратор платформы (и участник c1), 2 — owner c1, 3 — teacher c1,
-- 4 — посторонний, 5 — родитель через бота (отвязан), 6 — родитель с кабинетом и Telegram.
insert into public.platform_admins (email) values ('u1-0120@test.kg');

-- c1 живой (Токио — ловит сдвиг месяца), c2 тихий, c3 новый, c4 истекает,
-- c5 без даты, c6 просрочен, c7 пробный без занятий, c8 удалён.
insert into public.centers (id, name, slug, plan, subscription_until, created_at, settings) values
  ('01200000-0000-0000-0000-0000000000c1', 'Ц0120 живой',    'c0120-live',    'pro', now() + interval '30 days', now() - interval '60 days', '{"timezone":"Asia/Tokyo"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c2', 'Ц0120 тихий',    'c0120-quiet',   'pro', now() + interval '30 days', now() - interval '20 days', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c3', 'Ц0120 новый',    'c0120-new',     'pro', now() + interval '30 days', now() - interval '1 day',   '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c4', 'Ц0120 истекает', 'c0120-expire',  'pro', now() + interval '3 days',  now() - interval '60 days', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c5', 'Ц0120 без даты', 'c0120-nodate',  'pro', null,                       now() - interval '60 days', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c6', 'Ц0120 просрочен','c0120-expired', 'pro', now() - interval '30 days', now() - interval '90 days', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.centers (id, name, slug, trial_ends_at, created_at, settings) values
  ('01200000-0000-0000-0000-0000000000c7', 'Ц0120 пробный',  'c0120-trial', now() + interval '6 days', now() - interval '10 days', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01200000-0000-0000-0000-0000000000c8', 'Ц0120 удалён',   'c0120-del',   now() + interval '6 days', now() - interval '10 days', '{"timezone":"Asia/Bishkek"}'::jsonb);

insert into public.memberships (user_id, center_id, role) values
  ('01200000-0000-0000-0000-0000000000a1', '01200000-0000-0000-0000-0000000000c1', 'owner'),
  ('01200000-0000-0000-0000-0000000000a2', '01200000-0000-0000-0000-0000000000c1', 'owner'),
  ('01200000-0000-0000-0000-0000000000a3', '01200000-0000-0000-0000-0000000000c1', 'teacher');

insert into public.teachers (id, center_id, full_name) values
  ('01200000-0000-0000-0000-0000000000b1', '01200000-0000-0000-0000-0000000000c1', 'Специалист 0120'),
  ('01200000-0000-0000-0000-0000000000b4', '01200000-0000-0000-0000-0000000000c4', 'Специалист 0120-4'),
  ('01200000-0000-0000-0000-0000000000b7', '01200000-0000-0000-0000-0000000000c7', 'Специалист 0120-7');
insert into public.payers (id, center_id, full_name, phone) values
  ('01200000-0000-0000-0000-0000000000d1', '01200000-0000-0000-0000-0000000000c1', 'Мама 1', '+996700012001'),
  ('01200000-0000-0000-0000-0000000000d2', '01200000-0000-0000-0000-0000000000c1', 'Мама 2', '+996700012002'),
  ('01200000-0000-0000-0000-0000000000d4', '01200000-0000-0000-0000-0000000000c4', 'Мама 4', '+996700012004'),
  ('01200000-0000-0000-0000-0000000000d7', '01200000-0000-0000-0000-0000000000c7', 'Мама 7', '+996700012007');
insert into public.students (id, center_id, full_name, payer_id) values
  ('01200000-0000-0000-0000-000000000e01', '01200000-0000-0000-0000-0000000000c1', 'Аня',  '01200000-0000-0000-0000-0000000000d1'),
  ('01200000-0000-0000-0000-000000000e02', '01200000-0000-0000-0000-0000000000c1', 'Боря', '01200000-0000-0000-0000-0000000000d1'),
  ('01200000-0000-0000-0000-000000000e03', '01200000-0000-0000-0000-0000000000c1', 'Вера', '01200000-0000-0000-0000-0000000000d2'),
  ('01200000-0000-0000-0000-000000000e04', '01200000-0000-0000-0000-0000000000c4', 'Гоша', '01200000-0000-0000-0000-0000000000d4'),
  ('01200000-0000-0000-0000-000000000e07', '01200000-0000-0000-0000-0000000000c7', 'Даша', '01200000-0000-0000-0000-0000000000d7');
update public.students set status = 'archived' where id = '01200000-0000-0000-0000-000000000e02';
update public.students set deleted_at = now()  where id = '01200000-0000-0000-0000-000000000e03';

-- c1: проведённое вчера (создал teacher), проведённое и удалённое, будущее «проведённое»
-- (не в окне), занятие, созданное админом платформы (не сотрудник центра).
insert into public.lessons (id, center_id, teacher_id, student_id, status, starts_at, ends_at, created_by) values
  ('01200000-0000-0000-0000-000000000101', '01200000-0000-0000-0000-0000000000c1', '01200000-0000-0000-0000-0000000000b1',
   '01200000-0000-0000-0000-000000000e01', 'done',
   date_trunc('hour', now()) - interval '1 day', date_trunc('hour', now()) - interval '1 day' + interval '45 minutes',
   '01200000-0000-0000-0000-0000000000a3'),
  ('01200000-0000-0000-0000-000000000102', '01200000-0000-0000-0000-0000000000c1', '01200000-0000-0000-0000-0000000000b1',
   '01200000-0000-0000-0000-000000000e01', 'done',
   date_trunc('hour', now()) - interval '2 days', date_trunc('hour', now()) - interval '2 days' + interval '45 minutes',
   '01200000-0000-0000-0000-0000000000a3'),
  ('01200000-0000-0000-0000-000000000103', '01200000-0000-0000-0000-0000000000c1', '01200000-0000-0000-0000-0000000000b1',
   '01200000-0000-0000-0000-000000000e01', 'done',
   date_trunc('hour', now()) + interval '2 days', date_trunc('hour', now()) + interval '2 days' + interval '45 minutes',
   '01200000-0000-0000-0000-0000000000a1');
update public.lessons set deleted_at = now() where id = '01200000-0000-0000-0000-000000000102';

-- c4: активность есть — риск только из-за срока.
insert into public.lessons (center_id, teacher_id, student_id, status, starts_at, ends_at) values
  ('01200000-0000-0000-0000-0000000000c4', '01200000-0000-0000-0000-0000000000b4', '01200000-0000-0000-0000-000000000e04', 'planned',
   date_trunc('hour', now()) + interval '1 day', date_trunc('hour', now()) + interval '1 day' + interval '45 minutes');

-- c1: платёж внесён сегодня задним числом — это активность (Р7).
insert into public.payments (center_id, payer_id, student_id, amount_tiyin, kind, paid_at, created_by) values
  ('01200000-0000-0000-0000-0000000000c1', '01200000-0000-0000-0000-0000000000d1', '01200000-0000-0000-0000-000000000e01',
   30000, 'payment', now() - interval '40 days', '01200000-0000-0000-0000-0000000000a2');

-- Родители c1: 5 — бот-аккаунт с отвязанным Telegram, 6 — кабинет и живой Telegram. Teacher — с Telegram.
insert into public.bot_accounts (user_id) values ('01200000-0000-0000-0000-0000000000a5');
insert into public.memberships (user_id, center_id, role, payer_id) values
  ('01200000-0000-0000-0000-0000000000a5', '01200000-0000-0000-0000-0000000000c1', 'parent', '01200000-0000-0000-0000-0000000000d1'),
  ('01200000-0000-0000-0000-0000000000a6', '01200000-0000-0000-0000-0000000000c1', 'parent', '01200000-0000-0000-0000-0000000000d2');
insert into public.telegram_accounts (user_id, chat_id, unlinked_at) values
  ('01200000-0000-0000-0000-0000000000a5', 7012005, now()),
  ('01200000-0000-0000-0000-0000000000a6', 7012006, null),
  ('01200000-0000-0000-0000-0000000000a3', 7012003, null);

-- Расход ИИ c1 (Токио): минута до и минута после начала месяца в поясе центра (Р6).
insert into public.ai_usage (center_id, kind, model, tokens_in, tokens_out, cost_tiyin, created_at) values
  ('01200000-0000-0000-0000-0000000000c1', 'question', 'gpt-4o-mini', 1, 1, 100,
   date_trunc('month', now() at time zone 'Asia/Tokyo') at time zone 'Asia/Tokyo' - interval '1 minute'),
  ('01200000-0000-0000-0000-0000000000c1', 'question', 'gpt-4o-mini', 1, 1, 7,
   date_trunc('month', now() at time zone 'Asia/Tokyo') at time zone 'Asia/Tokyo' + interval '1 minute');

-- Бот c7: ход done и его строка ai_usage — деньги один раз (Р5); rule и failed в счёт не идут.
insert into public.receptionist_chats (id, center_id) values
  ('01200000-0000-0000-0000-0000000000f7', '01200000-0000-0000-0000-0000000000c7');
insert into public.receptionist_turns (center_id, receptionist_chat_id, status, cost_tiyin) values
  ('01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000f7', 'done', 5),
  ('01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000f7', 'rule', 0),
  ('01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000f7', 'failed', 0);
insert into public.ai_usage (center_id, kind, model, tokens_in, tokens_out, cost_tiyin) values
  ('01200000-0000-0000-0000-0000000000c7', 'receptionist', 'gpt-4o-mini', 1, 1, 5);

update public.centers set deleted_at = now() where id = '01200000-0000-0000-0000-0000000000c8';

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;



-- 3. Доступ ---------------------------------------------------------------------------------------

select tests_claims('01200000-0000-0000-0000-0000000000a2', '01200000-0000-0000-0000-0000000000c1');
set local role authenticated;
select throws_ok($q$ select * from public.platform_center_health() $q$, '42501', null,
  'Владелец центра не видит пульт платформы');
reset role;

select tests_claims('01200000-0000-0000-0000-0000000000a4', null);
set local role authenticated;
select throws_ok($q$ select * from public.platform_center_health() $q$, '42501', null,
  'Посторонний вошедший — 42501');
reset role;

select tests_claims(null, null);
select throws_ok($q$ select * from public.platform_center_health() $q$, '42501', null,
  'Без сессии — 42501');


-- 4. Причины риска --------------------------------------------------------------------------------

select tests_claims('01200000-0000-0000-0000-0000000000a1', null);
-- Снимок выдачи; reload() перечитывает его после изменения фикстуры.
create temp table h on commit drop as
  select x.*
    from public.platform_center_health() with ordinality as x;
create or replace function pg_temp.reload() returns void language sql as $$
  delete from h;
  insert into h select x.* from public.platform_center_health() with ordinality as x;
$$;

select is((select risk from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 'ok',
  'Живой центр с занятием вчера — ok');
select is((select risk_reasons from h where center_id = '01200000-0000-0000-0000-0000000000c2'), array['quiet'],
  'Платный, 20 дней, без активности — quiet');
select is((select risk from h where center_id = '01200000-0000-0000-0000-0000000000c3'), 'ok',
  'Платный, создан вчера, без активности — не quiet (Р4)');
select is((select risk_reasons from h where center_id = '01200000-0000-0000-0000-0000000000c4'), array['expiring'],
  'Срок через 3 дня без заявки — expiring');
select is((select risk_reasons from h where center_id = '01200000-0000-0000-0000-0000000000c5'), array['no_date'],
  'Платный без даты — no_date, а не ok и не quiet (Р1)');
select is((select risk_reasons from h where center_id = '01200000-0000-0000-0000-0000000000c6'), array['expired'],
  'Просрочен месяц назад — expired, а не вечный expiring и не quiet (Р1)');
select is((select risk_reasons from h where center_id = '01200000-0000-0000-0000-0000000000c7'), array['unused'],
  'Пробный 10 дней без занятий, 6 дней до конца — unused, без trial_ending');
select ok(not exists (select 1 from h where center_id = '01200000-0000-0000-0000-0000000000c8'),
  'Удалённый центр в выдаче отсутствует');
select ok(
  (select max(ordinality) from h where risk <> 'ok') < (select min(ordinality) from h where risk = 'ok'),
  'Под угрозой — первыми');

-- Открытая заявка снимает expiring.
insert into public.platform_payments (center_id, claimed_plan, claimed_months, claimed_amount_tiyin, source)
select '01200000-0000-0000-0000-0000000000c4', 'pro', 1, p.price_tiyin, 'mbank' from public.plans p where p.code = 'pro';
select pg_temp.reload();
select is((select risk from h where center_id = '01200000-0000-0000-0000-0000000000c4'), 'ok',
  'Срок через 3 дня, но заявка на оплату открыта — не expiring');

-- Отменённое и удалённое занятие не гасят unused, запланированное — гасит.
insert into public.lessons (id, center_id, teacher_id, student_id, status, starts_at, ends_at) values
  ('01200000-0000-0000-0000-000000000701', '01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000b7',
   '01200000-0000-0000-0000-000000000e07', 'cancelled',
   date_trunc('hour', now()) + interval '1 day', date_trunc('hour', now()) + interval '1 day' + interval '45 minutes'),
  ('01200000-0000-0000-0000-000000000702', '01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000b7',
   '01200000-0000-0000-0000-000000000e07', 'planned',
   date_trunc('hour', now()) + interval '2 days', date_trunc('hour', now()) + interval '2 days' + interval '45 minutes');
update public.lessons set deleted_at = now() where id = '01200000-0000-0000-0000-000000000702';
select pg_temp.reload();
select is((select risk from h where center_id = '01200000-0000-0000-0000-0000000000c7'), 'unused',
  'Отменённое и удалённое занятие — всё ещё unused');

insert into public.lessons (center_id, teacher_id, student_id, status, starts_at, ends_at) values
  ('01200000-0000-0000-0000-0000000000c7', '01200000-0000-0000-0000-0000000000b7', '01200000-0000-0000-0000-000000000e07', 'planned',
   date_trunc('hour', now()) + interval '3 days', date_trunc('hour', now()) + interval '3 days' + interval '45 minutes');
select pg_temp.reload();
select is((select risk from h where center_id = '01200000-0000-0000-0000-0000000000c7'), 'ok',
  'Запланированное занятие — пробный центр начал работу');


-- 5. Цифры центра c1 ------------------------------------------------------------------------------

select is((select lessons_done_7d from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 1,
  'Проведённые за 7 дней: удалённое и будущее «проведённое» не считаются (Р10, Р11)');
select is((select payments_7d from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 1,
  'Платёж задним числом, внесённый сегодня, — в окне 7 дней (Р7)');
select is((select staff_active_7d from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 2,
  'Активны teacher и owner; админ платформы не считается (Р3)');
select is((select staff_total from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 2,
  'Сотрудников двое — админ платформы не в счёт');
select is((select staff_telegram from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 1,
  'Telegram у одного сотрудника');
select is((select students_active from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 1,
  'Архивный и удалённый ученик не считаются');
select is(
  (select array[payers_total, parents_web, parents_tg] from h where center_id = '01200000-0000-0000-0000-0000000000c1'),
  array[2, 1, 1],
  'Плательщиков 2; кабинет — один (бот-аккаунт не кабинет); Telegram — один (отвязанный не в счёт) (Р8)');
select is((select ai_cost_tiyin_month from h where center_id = '01200000-0000-0000-0000-0000000000c1'), 7::bigint,
  'Месяц ИИ — в поясе центра (Токио): строка за минуту до начала месяца не попадает (Р6)');
select is(
  (select array[ai_cost_tiyin_month, receptionist_turns_month::bigint] from h where center_id = '01200000-0000-0000-0000-0000000000c7'),
  array[5, 1]::bigint[],
  'Ход бота: деньги один раз из ai_usage, ходы — только done (Р5)');


-- 6. Подарок и прайс ------------------------------------------------------------------------------

select is((select gifted from h where center_id = '01200000-0000-0000-0000-0000000000c3'), false,
  'Без ручного продления — не подарок');
select lives_ok(
  $q$ select public.platform_grant_subscription('01200000-0000-0000-0000-0000000000c3', 'pro',
        (now() + interval '60 days')::date,
        (select subscription_until from public.centers where id = '01200000-0000-0000-0000-0000000000c3'),
        'пилот 0120') $q$,
  'Платформа продлевает центр без оплаты');
select pg_temp.reload();
select is((select gifted from h where center_id = '01200000-0000-0000-0000-0000000000c3'), true,
  'Продление без подтверждённой оплаты — gifted (Р2)');
select is(
  (select sum(list_price_tiyin)::bigint from h), (public.platform_summary() ->> 'mrr_tiyin')::bigint,
  'Сумма прайсов по строкам равна mrr в сводке — один источник цифры (Р2)');
select is((select list_price_tiyin from h where center_id = '01200000-0000-0000-0000-0000000000c6'), 0,
  'Просроченный центр в прайс не входит');


select * from finish();
rollback;
