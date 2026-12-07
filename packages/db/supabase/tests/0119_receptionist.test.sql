-- pgTAP: ИИ-администратор в Telegram (0119, этап 22).
--
-- Модуль по тарифу; доступ только bot_worker (без сессии) и сотрудникам;
-- один живой ИИ-чат на Telegram-чат, центр — из связи (Р2); инварианты
-- состояний и ролей сообщений триггерами (Р3); лимит бота и резерв (Р1);
-- цены по флажку (Р5); заявка через витрину (Р6); стирание (Р8); события
-- без текста (Р9); RLS. reset role не сбрасывает claims — tests_claims явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Каталог, гранты, заборы ------------------------------------------------------------------------

select set_eq(
  $$ select plan_code from public.plan_modules where module_code = 'ai_admin' $$,
  array['ai', 'trial'], 'ИИ-администратор — только тариф AI и пробный');
select is(
  (select string_agg(code || ':' || (limits ->> 'ai_receptionist_month'), ',' order by sort)
     from public.plans where code in ('trial', 'base', 'pro', 'ai')),
  'trial:50,base:0,pro:0,ai:1000', 'Свой лимит бота: AI — 1000, пробный — 50, остальные — 0');

select ok(
  (select bool_and(not has_function_privilege('authenticated', f, 'execute')
                   and not has_function_privilege('anon', f, 'execute')
                   and has_function_privilege('bot_worker', f, 'execute'))
     from unnest(array[
       'public.receptionist_open(bigint,text)', 'public.receptionist_consent(bigint,text)',
       'public.receptionist_begin(bigint,bigint,text)',
       'public.receptionist_finish(uuid,text,text,boolean,text,integer,integer)',
       'public.receptionist_prices(bigint)', 'public.receptionist_slots(bigint,uuid,uuid,date,integer)',
       'public.receptionist_book(bigint,uuid,uuid,timestamptz,text,text,text)',
       'public.receptionist_handoff(bigint,text)', 'public.receptionist_stop(bigint)',
       'public.receptionist_outbox_claim()', 'public.receptionist_outbox_done(uuid)',
       'public.receptionist_redact()']) f),
  'RPC бота — только bot_worker');
select ok(
  (select bool_and(has_function_privilege('authenticated', f, 'execute') and not has_function_privilege('bot_worker', f, 'execute'))
     from unnest(array['public.receptionist_take(uuid)', 'public.receptionist_return(uuid)',
                       'public.receptionist_reply(uuid,text)']) f),
  'RPC сотрудника — authenticated, не бот');
select is_empty(
  $$ select t || ' ' || p from unnest(array['receptionist_chats', 'receptionist_messages',
                                            'receptionist_chat_links', 'receptionist_turns']) t,
                              unnest(array['INSERT', 'UPDATE', 'DELETE']) p
      where has_table_privilege('authenticated', 'public.' || t, p) $$,
  'authenticated не пишет ни в одну новую таблицу');
select ok(
  not has_table_privilege('authenticated', 'public.receptionist_chat_links', 'SELECT')
  and not has_table_privilege('authenticated', 'public.receptionist_turns', 'SELECT'),
  'Связи с Telegram и ходы — без грантов (chat_id — не данные центра)');
select ok(
  exists (select 1 from public.export_center_tables() where table_name = 'receptionist_messages')
  and exists (select 1 from public.export_center_excluded_tables() where table_name = 'receptionist_chat_links'),
  'Переписка — в экспорте центра, связи с Telegram — нет');
select ok(
  not exists (select 1 from pg_trigger t where t.tgrelid = 'public.receptionist_messages'::regclass and t.tgname like '%audit%'),
  'На переписке нет аудита: текст стирается через 90 дней (Р8)');


-- 2. Фикстура -----------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01190000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0119@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 4) n;

-- c1 — пробный (ИИ-администратор есть), c2 — «Расширенный» (нет), c3 — второй пробный.
insert into public.centers (id, name, slug, settings) values
  ('01190000-0000-0000-0000-0000000000c1', 'Центр 0119', 'centr-0119', '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb),
  ('01190000-0000-0000-0000-0000000000c3', 'Второй 0119', 'vtoroi-0119', '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb);
insert into public.centers (id, name, slug, plan, subscription_until, settings) values
  ('01190000-0000-0000-0000-0000000000c2', 'Расширенный 0119', 'pro-0119', 'pro', now() + interval '30 days',
   '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb);

insert into public.services (id, center_id, name, duration_min, default_price_tiyin, show_price_to_clients) values
  ('01190000-0000-0000-0000-000000000051', '01190000-0000-0000-0000-0000000000c1', 'Логопед', 45, 150000, true),
  ('01190000-0000-0000-0000-000000000052', '01190000-0000-0000-0000-0000000000c1', 'Диагностика', 60, 200000, false);
insert into public.teachers (id, center_id, full_name) values
  ('01190000-0000-0000-0000-0000000000b1', '01190000-0000-0000-0000-0000000000c1', 'Специалист 0119');

-- 1 owner c1 · 2 registrar c1 · 3 teacher c1 · 4 parent c1.
insert into public.payers (id, center_id, full_name, phone) values
  ('01190000-0000-0000-0000-0000000000d1', '01190000-0000-0000-0000-0000000000c1', 'Мама 0119', '+996700011901');
insert into public.memberships (user_id, center_id, role, teacher_id, payer_id) values
  ('01190000-0000-0000-0000-0000000000a1', '01190000-0000-0000-0000-0000000000c1', 'owner',     null, null),
  ('01190000-0000-0000-0000-0000000000a2', '01190000-0000-0000-0000-0000000000c1', 'registrar', null, null),
  ('01190000-0000-0000-0000-0000000000a3', '01190000-0000-0000-0000-0000000000c1', 'teacher',   '01190000-0000-0000-0000-0000000000b1', null),
  ('01190000-0000-0000-0000-0000000000a4', '01190000-0000-0000-0000-0000000000c1', 'parent',    null, '01190000-0000-0000-0000-0000000000d1');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;


-- 3. Вход и согласие ----------------------------------------------------------------------------------

select tests_claims(null, null);

select is((public.receptionist_open(7001190, 'centr-0119') ->> 'available')::boolean, true, 'Центр на пробном — доступен');
select is(public.receptionist_open(7001190, 'pro-0119'), '{"available": false}'::jsonb,
  'Без модуля — тот же ответ, что у неизвестного slug');
select is(public.receptionist_open(7001190, 'net-takogo-0119'), '{"available": false}'::jsonb, 'Неизвестный slug');
select throws_ok($q$ select public.receptionist_open(-5, 'centr-0119') $q$, '22023', null, 'Групповой чат (chat_id < 0) — отказ');
select is((select count(*)::int from public.receptionist_chats), 0, 'До согласия чата нет');

select tests_claims('01190000-0000-0000-0000-0000000000a1', '01190000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.receptionist_open(7001190, 'centr-0119') $q$, '42501', null,
  'RPC бота с сессией — отказ');
select tests_claims(null, null);

select throws_ok($q$ select public.receptionist_consent(7001190, 'pro-0119') $q$, '22023', null,
  'Согласие с центром без модуля — отказ');
select lives_ok($q$ select public.receptionist_consent(7001190, 'centr-0119') $q$, 'Согласие — чат открыт');

-- Прямой insert чата центру без модуля — отказ триггера, не функции (А-5).
select throws_ok(
  $q$ insert into public.receptionist_chats (center_id) values ('01190000-0000-0000-0000-0000000000c2') $q$,
  'PT403', null, 'Чат без модуля не вставляется — гард в базе');


-- 4. Ход: сообщение, контекст, повтор, ответ -------------------------------------------------------------

create temporary table t_turn as
select public.receptionist_begin(7001190, 101, 'Здравствуйте, сколько стоит логопед?') as r;

select is((select r ->> 'status' from t_turn), 'ok', 'Ход начат');
select ok((select (r -> 'services') @> '[{"name": "Логопед"}]'::jsonb from t_turn), 'Контекст: услуги центра');
select is_empty(
  $$ select k from t_turn, jsonb_array_elements(r -> 'services') e, jsonb_object_keys(e) k
      where k not in ('id', 'name', 'duration_min') $$,
  'В контекст модели у услуг только id, название и длительность — без цен');
select is((public.receptionist_begin(7001190, 101, 'Здравствуйте, сколько стоит логопед?') ->> 'status'), 'duplicate',
  'Повтор того же апдейта Telegram — не пишется и не платится');
select is(
  (select count(*)::int from public.receptionist_turns where status = 'running'), 1, 'Резерв хода — один');

select set_eq(
  $$ select name || '=' || price from public.receptionist_prices(7001190) $$,
  array['Логопед=1500,00 сом'],
  'Цены — только услуг с флажком, сумму форматирует база (Р5)');

select is(
  public.receptionist_finish((select (r ->> 'turn_id')::uuid from t_turn), 'Логопед — 1500 сом за занятие.', 'pricing_question',
    true, 'gpt-4o-mini', 400, 60),
  true, 'Ответ бота записан — можно отправлять');
select is((select status from public.receptionist_turns), 'done', 'Ход с моделью — done, в счёт лимита');
select ok(
  (select count(*) = 1 from public.ai_usage where kind = 'receptionist' and center_id = '01190000-0000-0000-0000-0000000000c1'),
  'Расход записан в ai_usage');
select is(
  public.receptionist_finish((select (r ->> 'turn_id')::uuid from t_turn), 'ещё раз', null, true, 'gpt-4o-mini', 1, 1),
  false, 'Повторный finish закрытого хода — false, без исключения');

-- Ревью SQL п.4: на втором ходе в историю не идут ответ с ценой и сообщения сотрудника.
create temporary table t_turn1b as select public.receptionist_begin(7001190, 110, 'А по субботам работаете?') as r;
select is_empty(
  $$ select h from t_turn1b, jsonb_array_elements(r -> 'history') h where h ->> 'text' ~ '1500' $$,
  'Ответ бота с ценой в историю для модели не попадает');
select public.receptionist_finish((select (r ->> 'turn_id')::uuid from t_turn1b), 'Напишите удобное время.', 'other', false, null, 0, 0);


-- 5. Инварианты состояний и ролей --------------------------------------------------------------------------

select throws_ok(
  $q$ insert into public.receptionist_messages (center_id, receptionist_chat_id, role, text)
      select center_id, id, 'staff', 'я сотрудник' from public.receptionist_chats limit 1 $q$,
  '42501', null, 'Бот (без сессии) не пишет сообщение сотрудника');

-- Сотрудник берёт разговор между begin и finish — ответ модели не записывается.
create temporary table t_turn2 as select public.receptionist_begin(7001190, 102, 'А можно записаться?') as r;
select tests_claims('01190000-0000-0000-0000-0000000000a2', '01190000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.receptionist_take((select id from public.receptionist_chats limit 1)) $q$,
  'Регистратор берёт разговор');
select tests_claims(null, null);
select is(
  public.receptionist_finish((select (r ->> 'turn_id')::uuid from t_turn2), 'Конечно!', 'booking_request', true, 'gpt-4o-mini', 10, 5),
  false, 'Ответ модели после «Взять разговор» не записан (А-5)');
select is((public.receptionist_begin(7001190, 103, 'Ау?') ->> 'status'), 'handed_off',
  'В разговоре сотрудника бот молчит');
select is(
  (select count(*)::int from public.events where type = 'receptionist.parent_message'
      and center_id = '01190000-0000-0000-0000-0000000000c1'),
  1, 'Стойке — уведомление о новом сообщении');
select is_empty(
  $$ select 1 from public.events e where e.type like 'receptionist.%' and e.payload::text ~ 'Ау|записаться' $$,
  'В событиях нет текста переписки (Р9)');

select tests_claims('01190000-0000-0000-0000-0000000000a2', '01190000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.receptionist_reply((select id from public.receptionist_chats limit 1), 'Здравствуйте! Я администратор.') $q$,
  'Регистратор отвечает');
select tests_claims('01190000-0000-0000-0000-0000000000a3', '01190000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.receptionist_reply((select id from public.receptionist_chats limit 1), 'я специалист') $q$,
  '42501', null, 'Специалист не отвечает в ИИ-чате');
select tests_claims(null, null);

create temporary table t_claim as select * from public.receptionist_outbox_claim();
select is((select count(*)::int from t_claim), 1, 'Ответ сотрудника — в очереди бота');
select is((select count(*)::int from public.receptionist_outbox_claim()), 0,
  'Захваченное сообщение второй прогон не берёт (аренда, ревью SQL п.2)');
select lives_ok($q$ select public.receptionist_outbox_done((select message_id from t_claim limit 1)) $q$,
  'Бот отметил доставку');
update public.receptionist_messages set delivery_claimed_at = null where role = 'staff';
select is((select count(*)::int from public.receptionist_outbox_claim()), 0, 'Доставленное в очередь не возвращается');

-- Недоставляемое (бот заблокирован) после 5 попыток не держит очередь.
select tests_claims('01190000-0000-0000-0000-0000000000a2', '01190000-0000-0000-0000-0000000000c1');
select public.receptionist_reply((select id from public.receptionist_chats limit 1), 'второй ответ');
select tests_claims(null, null);
update public.receptionist_messages set delivery_attempts = 5 where role = 'staff' and delivered_at is null;
select is((select count(*)::int from public.receptionist_outbox_claim()), 0, 'После 5 попыток сообщение помечено недоставленным');
select ok((select bool_and(delivery_failed_at is not null) from public.receptionist_messages where role = 'staff' and delivered_at is null),
  'delivery_failed_at проставлен');

select throws_ok(
  $q$ select public.receptionist_book(7001190, '01190000-0000-0000-0000-000000000051', '01190000-0000-0000-0000-0000000000b1',
        now() + interval '2 days', 'Ребёнок', 'Мама', '0700011999') $q$,
  '22023', null, 'Запись в разговоре сотрудника — отказ');

update public.receptionist_chats set state = 'closed'
 where center_id = '01190000-0000-0000-0000-0000000000c1';
select throws_ok(
  $q$ update public.receptionist_chats set state = 'active' where center_id = '01190000-0000-0000-0000-0000000000c1' $q$,
  '22023', null, 'Закрытый разговор не открывается обратно (closed — конечное)');


-- 6. Один живой чат на Telegram-чат (Р2) -----------------------------------------------------------------

select lives_ok($q$ select public.receptionist_consent(7001190, 'vtoroi-0119') $q$, 'Согласие со вторым центром');
select is(
  (select count(*)::int from public.receptionist_chat_links where telegram_chat_id = 7001190 and closed_at is null),
  1, 'Живой ИИ-чат у Telegram-чата один');
select is(
  (select c.center_id from public.receptionist_chats c
     join public.receptionist_chat_links l on l.receptionist_chat_id = c.id and l.closed_at is null
    where l.telegram_chat_id = 7001190),
  '01190000-0000-0000-0000-0000000000c3'::uuid, 'Сообщения теперь идут второму центру, первый закрыт');
select is(
  (select jsonb_array_length(public.receptionist_begin(7001190, 201, 'Добрый день') -> 'history')), 1,
  'Контекст нового центра не содержит переписки прежнего');


-- 7. Лимит бота --------------------------------------------------------------------------------------------

-- Лимит пробного — 50. Забиваем резервами 49 и проверяем отказ на 51-м.
insert into public.receptionist_turns (center_id, receptionist_chat_id, status)
select c.center_id, c.id, 'done' from public.receptionist_chats c, generate_series(1, 49)
 where c.center_id = '01190000-0000-0000-0000-0000000000c3' and c.state <> 'closed';
select is((public.receptionist_begin(7001190, 202, 'ещё вопрос') ->> 'status'), 'limit',
  'Лимит бота исчерпан — передача человеку без модели');
select is(
  (select state from public.receptionist_chats where center_id = '01190000-0000-0000-0000-0000000000c3' and state <> 'closed'),
  'handed_off', 'Чат передан сотруднику');


-- 8. RLS -------------------------------------------------------------------------------------------------

select tests_claims('01190000-0000-0000-0000-0000000000a2', '01190000-0000-0000-0000-0000000000c1');
set local role authenticated;
select ok((select count(*) from public.receptionist_messages) > 0, 'Регистратор читает переписку своего центра');
reset role;
select tests_claims('01190000-0000-0000-0000-0000000000a3', '01190000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.receptionist_messages), 0, 'Специалист переписку не видит');
reset role;
select tests_claims('01190000-0000-0000-0000-0000000000a4', '01190000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.receptionist_chats), 0, 'Родитель чатов не видит');
reset role;


-- 9. Стирание через 90 дней --------------------------------------------------------------------------------

select tests_claims(null, null);
update public.receptionist_messages set created_at = now() - interval '91 days'
 where id = (select id from public.receptionist_messages where text is not null order by created_at limit 1);
select is(public.receptionist_redact(), 1, 'Стирается только старше 90 дней');
select ok(
  (select count(*) = 1 from public.receptionist_messages where text is null and redacted_at is not null),
  'Строка осталась, текст стёрт');

-- 10. Подарок ИИ-администратора поверх тарифа (ревью SQL п.6) ----------------------------------------------

insert into public.platform_admins (email) values ('u1-0119@test.kg');
update auth.users set email_confirmed_at = now() where id = '01190000-0000-0000-0000-0000000000a1';
select tests_claims('01190000-0000-0000-0000-0000000000a1', null);
select is(public.plan_limit('01190000-0000-0000-0000-0000000000c2', 'ai_receptionist_month'), 0, '«Расширенный»: лимит бота 0');
select public.platform_set_module_override('01190000-0000-0000-0000-0000000000c2', 'ai_admin', 'grant', 'пилот бота');
select is(public.plan_limit('01190000-0000-0000-0000-0000000000c2', 'ai_receptionist_month'), 1000,
  'Подарок ИИ-администратора — лимит тарифа AI');

-- 11. /stop закрывает чат и связь ---------------------------------------------------------------------------
select tests_claims(null, null);
select is(public.receptionist_stop(7001190), true, '/stop закрыл ИИ-разговор');
select is((public.receptionist_begin(7001190, 301, 'вы тут?') ->> 'status'), 'no_chat', 'После /stop бот не ведёт ИИ-разговор');

select * from finish();
rollback;
