-- pgTAP: «родитель ждёт ответа 15 минут» и расход ИИ-администратора (0122).
--
-- Ожидание — сообщения родителя после последнего ответа (Р1); отсчёт от
-- первого сообщения ожидания и не раньше передачи (Р2); одно напоминание на
-- ожидание (Р3); часы центра 8–20 и только пишущие центры (Р4); доставка
-- перепроверяет ответ (Р7); center_limits — расход бота и действующие
-- лимиты (Р8). Время — относительно p_now: _at() принимает «сейчас»
-- параметром, сообщения вставляются с явным created_at.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Гранты и заборы ----------------------------------------------------------------------------------

select ok(
  has_function_privilege('bot_worker', 'public.receptionist_unanswered()', 'execute')
  and not has_function_privilege('authenticated', 'public.receptionist_unanswered()', 'execute')
  and not has_function_privilege('anon', 'public.receptionist_unanswered()', 'execute'),
  'receptionist_unanswered() — только bot_worker');
select ok(
  (select bool_and(not has_function_privilege(r, f, 'execute'))
     from unnest(array['public.receptionist_unanswered_at(timestamptz)', 'public.center_ai_receptionist_used(uuid)',
                       'public.receptionist_handoff_intents()']) f,
          unnest(array['anon', 'authenticated', 'service_role', 'bot_worker']) r),
  'Внутренние функции 0122 — никому');
select is_empty(
  $$ select r || ' ' || p from unnest(array['anon', 'authenticated', 'service_role']) r,
                              unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE']) p
      where has_table_privilege(r, 'public.receptionist_unanswered_sent', p) $$,
  'Отметку напоминаний никто не читает и не пишет');
select ok(
  exists (select 1 from public.export_center_excluded_tables() where table_name = 'receptionist_unanswered_sent')
  and exists (select 1 from public.readonly_guard_exempt_tables() where table_name = 'receptionist_unanswered_sent'),
  'Отметка — вне экспорта и в списке исключений readonly (Р5)');


-- 2. Фикстура -----------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01220000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0122@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 2) n;

-- c1 — пробный (пишущий), c3 — «AI» с истёкшей подпиской (только чтение),
-- c4 — «Базовый» с подарком ИИ-администратора.
insert into public.centers (id, name, slug, settings) values
  ('01220000-0000-0000-0000-0000000000c1', 'Центр 0122', 'centr-0122', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.centers (id, name, slug, plan, subscription_until, settings) values
  ('01220000-0000-0000-0000-0000000000c3', 'Истёк 0122', 'istek-0122', 'ai', now() - interval '1 day', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01220000-0000-0000-0000-0000000000c4', 'Базовый 0122', 'base-0122', 'base', now() + interval '30 days', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.center_module_overrides (center_id, module_code, mode) values
  ('01220000-0000-0000-0000-0000000000c4', 'ai_admin', 'grant');

-- 1 owner c1 · 2 registrar c1 (стойка — получатель уведомлений).
insert into public.memberships (user_id, center_id, role) values
  ('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c1', 'owner'),
  ('01220000-0000-0000-0000-0000000000a2', '01220000-0000-0000-0000-0000000000c1', 'registrar');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;

-- «Сейчас» теста — полдень по Бишкеку сегодня; 21:00 — граница окна.
create temporary table t_now as
select ((current_date::timestamp + time '12:00') at time zone 'Asia/Bishkek') as noon,
       ((current_date::timestamp + time '21:00') at time zone 'Asia/Bishkek') as nine_pm;

select tests_claims(null, null);

-- Чаты — прямыми вставками без сессии: состояние и время передачи задаёт тест.
--   A — бот передал (asked), родитель пишет дальше;
--   B — бот ответил, потом сотрудник сам взял разговор (не ожидание);
--   C — бот сказал «передал», сотрудник взял в ту же секунду (ожидание, ревью п.3);
--   D — бот ответил ценой, потом сам передал (unsure) — ответ перед передачей не считается;
--   E — центр только для чтения; F — чат у бота; G — граница 21:00; H — старше суток.
insert into public.receptionist_chats (id, center_id) values
  ('01220000-0000-0000-0000-0000000000e1', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e2', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e3', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e4', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e5', '01220000-0000-0000-0000-0000000000c3'),
  ('01220000-0000-0000-0000-0000000000e6', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e7', '01220000-0000-0000-0000-0000000000c1'),
  ('01220000-0000-0000-0000-0000000000e8', '01220000-0000-0000-0000-0000000000c1');

-- Сообщения родителя и бота — пока чат у бота (бот пишет только в active).
insert into public.receptionist_messages (id, center_id, receptionist_chat_id, role, text, intent, created_at)
select m.id::uuid, c.center_id, c.id, m.role, m.text, m.intent, (select noon from t_now) + m.at
  from (values
    ('01220000-0000-0000-0000-00000000a101', '01220000-0000-0000-0000-0000000000e1', 'parent', 'позовите человека', null, interval '-20 minutes'),
    ('01220000-0000-0000-0000-00000000b101', '01220000-0000-0000-0000-0000000000e2', 'parent', 'сколько стоит?', null, interval '-60 minutes'),
    ('01220000-0000-0000-0000-00000000b102', '01220000-0000-0000-0000-0000000000e2', 'bot', '1500 сом', 'pricing_question', interval '-59 minutes'),
    ('01220000-0000-0000-0000-00000000c101', '01220000-0000-0000-0000-0000000000e3', 'parent', 'хочу перенести', null, interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000c102', '01220000-0000-0000-0000-0000000000e3', 'bot', 'Передал администратору', 'reschedule_request', interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000d101', '01220000-0000-0000-0000-0000000000e4', 'parent', 'а диагностика?', null, interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000d102', '01220000-0000-0000-0000-0000000000e4', 'bot', 'Подскажу', 'pricing_question', interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000e101', '01220000-0000-0000-0000-0000000000e5', 'parent', 'ау', null, interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000f101', '01220000-0000-0000-0000-0000000000e6', 'parent', 'ау', null, interval '-40 minutes'),
    ('01220000-0000-0000-0000-00000000a801', '01220000-0000-0000-0000-0000000000e8', 'parent', 'вчера', null, interval '-25 hours')
  ) m(id, chat, role, text, intent, at)
  join public.receptionist_chats c on c.id = m.chat::uuid;
insert into public.receptionist_messages (id, center_id, receptionist_chat_id, role, text, created_at)
select '01220000-0000-0000-0000-00000000a701', '01220000-0000-0000-0000-0000000000c1',
       '01220000-0000-0000-0000-0000000000e7', 'parent', 'вечер', (select nine_pm from t_now) - interval '60 minutes';

-- Передачи: бот — с причиной, сотрудник — без (триггер ставит staff).
update public.receptionist_chats set state = 'handed_off', handoff_reason = 'asked'
 where id in ('01220000-0000-0000-0000-0000000000e1', '01220000-0000-0000-0000-0000000000e7', '01220000-0000-0000-0000-0000000000e8');
update public.receptionist_chats set state = 'handed_off', handoff_reason = 'unsure'
 where id = '01220000-0000-0000-0000-0000000000e4';
update public.receptionist_chats set state = 'handed_off'
 where id in ('01220000-0000-0000-0000-0000000000e2', '01220000-0000-0000-0000-0000000000e3', '01220000-0000-0000-0000-0000000000e5');
select is(
  (select string_agg(right(id::text, 2) || ':' || handoff_reason, ',' order by id) from public.receptionist_chats where state = 'handed_off'),
  'e1:asked,e2:staff,e3:staff,e4:unsure,e5:staff,e7:asked,e8:asked',
  'Фикстура: причины передачи как задумано');
update public.receptionist_chats c set handed_off_at = (select noon from t_now) + v.at
  from (values
    ('01220000-0000-0000-0000-0000000000e1', interval '-19 minutes'),
    ('01220000-0000-0000-0000-0000000000e2', interval '-30 minutes'),
    ('01220000-0000-0000-0000-0000000000e3', interval '-39 minutes'),
    ('01220000-0000-0000-0000-0000000000e4', interval '-39 minutes'),
    ('01220000-0000-0000-0000-0000000000e5', interval '-39 minutes'),
    ('01220000-0000-0000-0000-0000000000e8', interval '-26 hours')
  ) v(id, at)
 where c.id = v.id::uuid;
update public.receptionist_chats set handed_off_at = (select nine_pm from t_now) - interval '59 minutes'
 where id = '01220000-0000-0000-0000-0000000000e7';

create or replace function public.tests_sent(p_chat text)
  returns integer language sql as $$
  select count(*)::integer from public.receptionist_unanswered_sent where receptionist_chat_id = p_chat::uuid
$$;


-- 3. Отбор ожиданий (Р1–Р4) -----------------------------------------------------------------------------

-- A: второе «алло?» через 8 минут — отсчёт от первого сообщения (ревью п.1).
insert into public.receptionist_messages (id, center_id, receptionist_chat_id, role, text, created_at)
values ('01220000-0000-0000-0000-00000000a102', '01220000-0000-0000-0000-0000000000c1',
        '01220000-0000-0000-0000-0000000000e1', 'parent', 'алло?', (select noon from t_now) - interval '12 minutes');

select is(public.receptionist_unanswered_at((select noon from t_now) - interval '6 minutes'), 2,
  'За 6 минут до полудня — C и D (ждут с −39 минут)');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e1'), 0,
  'A: 13 минут после передачи — рано, хотя второе «алло?» свежее');
select is(public.receptionist_unanswered_at((select noon from t_now)), 1, 'В полдень — A');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e1'), 1, 'A: бот передал, родитель ждёт — напоминание');
select is((select message_id::text from public.receptionist_unanswered_sent where receptionist_chat_id = '01220000-0000-0000-0000-0000000000e1'),
  '01220000-0000-0000-0000-00000000a101', 'A: ключ — первое сообщение ожидания, не последнее «алло?»');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e2'), 0, 'B: бот ответил, сотрудник сам взял разговор — не ожидание');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e3'), 1, 'C: «передал» и взятие сотрудником в ту же секунду — ожидание');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e4'), 1, 'D: ответ бота перед его же передачей ответом не считается');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e5'), 0, 'E: центр только для чтения — без напоминания (Р4)');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e6'), 0, 'F: разговор у бота — не стойке');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e8'), 0, 'H: сообщение старше суток — без напоминания');

select is(public.receptionist_unanswered_at((select noon from t_now)), 0, 'Повторный прогон — ничего нового (Р3)');
select is(
  (select count(*)::int from public.events where type = 'receptionist.unanswered'
      and center_id = '01220000-0000-0000-0000-0000000000c1'), 3, 'Событий — ровно по одному на ожидание');
select is_empty(
  $$ select 1 from public.events e where e.type = 'receptionist.unanswered'
       and e.payload::text ~ 'позовите|алло|перенести|диагностика' $$,
  'В событии нет текста переписки');
select ok(
  (select bool_and(payload ? 'message_id' and payload ? 'receptionist_chat_id') from public.events where type = 'receptionist.unanswered'),
  'В payload — чат и сообщение');

-- Новое «алло?» в том же ожидании — без второго события.
insert into public.receptionist_messages (center_id, receptionist_chat_id, role, text, created_at)
values ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e1', 'parent', 'ау?', (select noon from t_now) + interval '1 minute');
select is(public.receptionist_unanswered_at((select noon from t_now) + interval '20 minutes'), 0,
  'Новые сообщения того же ожидания — не новое напоминание');

-- Граница окна: 21:00 — уже нет, 20:59 — да (ревью п.11).
select is(public.receptionist_unanswered_at((select nine_pm from t_now)), 0, 'G: 21:00 по часам центра — молчим');
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e7'), 0, 'G: отметки нет');
select is(public.receptionist_unanswered_at((select nine_pm from t_now) - interval '1 minute'), 1, 'G: 20:59 — напоминание');


-- 4. Доставка перепроверяет ответ (Р7) --------------------------------------------------------------------

select ok(
  (select count(*) > 0 from public.event_messages(
     (select e.id from public.events e where e.type = 'receptionist.unanswered'
         and e.payload ->> 'receptionist_chat_id' = '01220000-0000-0000-0000-0000000000e1'))),
  'A: пока ответа нет — стойке есть что доставить');
select ok(
  (select bool_and(m.message ~ 'ждёт ответа') from public.event_messages(
     (select e.id from public.events e where e.type = 'receptionist.unanswered'
         and e.payload ->> 'receptionist_chat_id' = '01220000-0000-0000-0000-0000000000e1')) m),
  'Текст уведомления — из шаблона 0122');

select tests_claims('01220000-0000-0000-0000-0000000000a2', '01220000-0000-0000-0000-0000000000c1');
select public.receptionist_reply('01220000-0000-0000-0000-0000000000e1', 'Здравствуйте, я администратор');
select tests_claims(null, null);
update public.receptionist_messages set created_at = (select noon from t_now) + interval '21 minutes'
 where receptionist_chat_id = '01220000-0000-0000-0000-0000000000e1' and role = 'staff';

select is(
  (select count(*)::int from public.event_messages(
     (select e.id from public.events e where e.type = 'receptionist.unanswered'
         and e.payload ->> 'receptionist_chat_id' = '01220000-0000-0000-0000-0000000000e1'))),
  0, 'A: сотрудник ответил до доставки — уведомление не уходит');

-- Новое ожидание после ответа сотрудника — новое напоминание с новым ключом.
insert into public.receptionist_messages (id, center_id, receptionist_chat_id, role, text, created_at)
values ('01220000-0000-0000-0000-00000000a103', '01220000-0000-0000-0000-0000000000c1',
        '01220000-0000-0000-0000-0000000000e1', 'parent', 'спасибо, а ещё вопрос', (select noon from t_now) + interval '22 minutes');
select is(public.receptionist_unanswered_at((select noon from t_now) + interval '36 minutes'), 0, 'Через 14 минут после нового — рано');
select is(public.receptionist_unanswered_at((select noon from t_now) + interval '38 minutes'), 1, 'Новое ожидание — новое напоминание');
select ok(
  exists (select 1 from public.receptionist_unanswered_sent where message_id = '01220000-0000-0000-0000-00000000a103'),
  'Ключ нового ожидания — первое сообщение после ответа');

-- C вернули боту — доставка пустая.
update public.receptionist_chats set state = 'active' where id = '01220000-0000-0000-0000-0000000000e3';
select is(
  (select count(*)::int from public.event_messages(
     (select e.id from public.events e where e.type = 'receptionist.unanswered'
         and e.payload ->> 'receptionist_chat_id' = '01220000-0000-0000-0000-0000000000e3'))),
  0, 'C: разговор вернули боту — уведомление не уходит');

-- Удаление чата уносит отметки (каскад, ревью п.7).
delete from public.receptionist_chats where id = '01220000-0000-0000-0000-0000000000e4';
select is(public.tests_sent('01220000-0000-0000-0000-0000000000e4'), 0, 'Отметки удалённого чата удалены каскадом');

-- Запуск ботом: с сессией — отказ.
select tests_claims('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.receptionist_unanswered() $q$, '42501', null, 'receptionist_unanswered() с сессией — отказ');
select tests_claims(null, null);
select lives_ok($q$ select public.receptionist_unanswered() $q$, 'Без сессии (бот) — работает');


-- 5. center_limits: расход бота и действующие лимиты (Р8) ------------------------------------------------

insert into public.receptionist_turns (center_id, receptionist_chat_id, status, created_at) values
  ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e6', 'done',    now()),
  ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e6', 'done',    now()),
  ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e6', 'running', now()),
  ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e6', 'rule',    now()),
  ('01220000-0000-0000-0000-0000000000c1', '01220000-0000-0000-0000-0000000000e6', 'done',    public.center_month_start('01220000-0000-0000-0000-0000000000c1') - interval '1 second');

select tests_claims('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c1');
select is((public.center_limits() -> 'usage' ->> 'ai_receptionist_month')::int, 2,
  'Расход бота — ходы done текущего месяца; резерв, правила и прошлый месяц не считаются');
select is((public.center_limits() -> 'limits' ->> 'ai_receptionist_month')::int, 50, 'Лимит бота пробного — 50');
select tests_claims(null, null);

insert into public.memberships (user_id, center_id, role) values
  ('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c4', 'owner');
select tests_claims('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c4');
select is((public.center_limits() -> 'limits' ->> 'ai_receptionist_month')::int, 1000,
  'Подарок ИИ-администратора на «Базовом» — лимит тарифа AI, не 0');
select tests_claims(null, null);

-- Тариф без ключа лимита — явный 0, не исключение (ревью п.2).
update public.plans set limits = limits - 'ai_receptionist_month' where code = 'trial';
select tests_claims('01220000-0000-0000-0000-0000000000a1', '01220000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.center_limits() $q$, 'Тариф без ключа лимита бота — экран открывается');
select is((public.center_limits() -> 'limits' ->> 'ai_receptionist_month')::int, 0, 'и показывает 0, не «без ограничения»');
select tests_claims(null, null);

select * from finish();
rollback;
