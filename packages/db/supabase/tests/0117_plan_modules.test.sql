-- pgTAP: модули по тарифу и ручные решения платформы (0117, этап 20).
--
-- Засев plan_modules; модули типа центра от тарифа не зависят (А-2);
-- онлайн-запись закрывается одной точкой booking_published (А-6); ИИ —
-- отказ по причине до квоты (А-4); подарок ИИ на «Базовом» — лимит
-- «Расширенного» (А-5); тумблер владельца (А-8); RPC платформы, срок
-- включительно в поясе центра (А-13), гонка (А-11), заборы (А-9).
-- reset role не сбрасывает claims — tests_claims явно перед каждым блоком.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Каталог и заборы -----------------------------------------------------------------------------

select is(
  (select string_agg(code, ',' order by sort) from public.app_modules where sellable), 'booking,ai,ai_admin',
  'Продаваемые модули — booking, ai и ai_admin (0119); clinic/academic — модули типа центра');

select set_eq(
  $$ select plan_code from public.plan_modules where module_code = 'booking' $$,
  array['trial', 'solo', 'studio', 'center', 'pro', 'ai'],
  'Онлайн-запись: все тарифы, кроме «Базового» (решение владельца)');
select set_eq(
  $$ select plan_code from public.plan_modules where module_code = 'ai' $$,
  array['trial', 'solo', 'studio', 'center', 'pro', 'ai'],
  'ИИ: все тарифы, кроме «Базового»');
select is_empty(
  $$ select pm.module_code from public.plan_modules pm
       join public.app_modules m on m.code = pm.module_code where not m.sellable $$,
  'plan_modules — только продаваемые модули: клиника от тарифа не зависит (А-2)');

select ok(
  not has_function_privilege('authenticated', 'public.module_available(uuid,text)', 'execute')
  and not has_function_privilege('anon', 'public.module_available(uuid,text)', 'execute')
  and not has_function_privilege('authenticated', 'public.module_denied_text(uuid,text)', 'execute')
  and not has_function_privilege('authenticated', 'public.module_override_active(uuid,text,text)', 'execute')
  and has_function_privilege('authenticated', 'public.module_state()', 'execute')
  and not has_function_privilege('anon', 'public.module_state()', 'execute'),
  'Помощники без грантов (оракул по чужим центрам); module_state — только authenticated');

select ok(
  has_table_privilege('authenticated', 'public.center_module_overrides', 'SELECT')
  and not has_table_privilege('authenticated', 'public.center_module_overrides', 'INSERT')
  and not has_table_privilege('authenticated', 'public.center_module_overrides', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.center_module_overrides', 'DELETE')
  and not has_table_privilege('anon', 'public.center_module_overrides', 'SELECT'),
  'center_module_overrides: у authenticated только select, у anon ничего');
select is_empty(
  $$ select policyname from pg_policies
      where schemaname = 'public' and tablename = 'center_module_overrides' and cmd <> 'SELECT' $$,
  'center_module_overrides: политик на запись нет');
select ok(
  exists (select 1 from pg_trigger t where t.tgrelid = 'public.center_module_overrides'::regclass
             and t.tgname = 'a00_readonly_guard' and not t.tgisinternal),
  'center_module_overrides под readonly guard');
select ok(
  exists (select 1 from public.export_center_excluded_tables() x where x.table_name = 'center_module_overrides')
  and exists (select 1 from public.readonly_guard_exempt_tables() x where x.table_name = 'plan_modules'),
  'Решения платформы — вне экспорта центра; plan_modules — в exempt readonly');
select ok(
  not exists (select 1 from pg_trigger t where t.tgrelid = 'public.center_module_overrides'::regclass
                 and t.tgname like '%audit%'),
  'center_module_overrides без аудита: owner/admin центра читают audit_log (А-9)');
select is(
  (select count(*)::int from pg_trigger t
    where t.tgname = 'a02_module_guard_ai' and not t.tgisinternal
      and t.tgrelid in ('public.lesson_voice_requests'::regclass, 'public.assistant_requests'::regclass)),
  2, 'Гард ИИ на lesson_voice_requests и assistant_requests — инвариант в базе (А-4)');


-- 2. Фикстура -------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email, email_confirmed_at,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01170000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0117@test.kg', now(), '', '', '', '', '', '', '', ''
  from generate_series(1, 4) n;

insert into public.platform_admins (email) values ('u3-0117@test.kg');

-- c1 — «Базовый», c2 — «Расширенный», c3 — пробный. Обе платные — оплачены.
insert into public.centers (id, name, slug, plan, subscription_until, settings) values
  ('01170000-0000-0000-0000-0000000000c1', 'Центр 0117 Базовый', 'centr-0117-base', 'base', now() + interval '30 days',
   '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb),
  ('01170000-0000-0000-0000-0000000000c2', 'Центр 0117 Расширенный', 'centr-0117-pro', 'pro', now() + interval '30 days',
   '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb);
insert into public.centers (id, name, slug, settings) values
  ('01170000-0000-0000-0000-0000000000c3', 'Центр 0117 Пробный', 'centr-0117-trial',
   '{"timezone":"Asia/Bishkek","booking_enabled":true}'::jsonb);

-- 1 owner c1 · 2 teacher c1 · 3 администратор платформы · 4 owner c2.
insert into public.memberships (user_id, center_id, role) values
  ('01170000-0000-0000-0000-0000000000a1', '01170000-0000-0000-0000-0000000000c1', 'owner'),
  ('01170000-0000-0000-0000-0000000000a4', '01170000-0000-0000-0000-0000000000c2', 'owner');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;


-- 3. Доступность по тарифу ------------------------------------------------------------------------

select ok(
  not public.center_has_module('01170000-0000-0000-0000-0000000000c1', 'booking')
  and not public.center_has_module('01170000-0000-0000-0000-0000000000c1', 'ai'),
  '«Базовый»: ни записи, ни ИИ');
select ok(
  public.center_has_module('01170000-0000-0000-0000-0000000000c2', 'booking')
  and public.center_has_module('01170000-0000-0000-0000-0000000000c2', 'ai'),
  '«Расширенный»: запись и ИИ');
select ok(
  public.center_has_module('01170000-0000-0000-0000-0000000000c3', 'booking')
  and public.center_has_module('01170000-0000-0000-0000-0000000000c3', 'ai'),
  'Центр, созданный после 0117, на пробном — всё без засева строк (А-1)');
select ok(
  public.center_has_module('01170000-0000-0000-0000-0000000000c1', 'clinic'),
  '«Базовый»: клиника на месте — тариф её не смотрит (А-2)');

select is(
  (select is_open from public.booking_center_info('centr-0117-base')), false,
  'Витрина центра на «Базовом» закрыта');
select is(
  (select is_open from public.booking_center_info('centr-0117-pro')), true,
  'Витрина центра на «Расширенном» открыта');
select is(
  (select is_open from public.booking_center_info('centr-0117-trial')), true,
  'Витрина центра на пробном открыта');
select throws_ok(
  $q$ insert into public.assistant_requests (center_id) values ('01170000-0000-0000-0000-0000000000c1') $q$,
  'PT403', null,
  'Инвариант в базе: прямой insert в assistant_requests без модуля ИИ — отказ гарда a02 (А-4)');
select throws_ok(
  $q$ select public.submit_booking_request('centr-0117-base', gen_random_uuid(), gen_random_uuid(),
        now() + interval '2 days', 'Ребёнок', 'Мама', '+996700011701') $q$,
  '22023', 'Запись сейчас недоступна',
  'Заявка на «Базовом» — тот же отказ, что у неопубликованного центра (А-6)');
select throws_ok(
  $q$ select public.submit_booking_request('net-takogo-0117', gen_random_uuid(), gen_random_uuid(),
        now() + interval '2 days', 'Ребёнок', 'Мама', '+996700011701') $q$,
  '22023', 'Запись сейчас недоступна',
  'Неизвестный slug — тот же текст и SQLSTATE');


-- 4. Владелец: тумблер и ИИ -----------------------------------------------------------------------

select tests_claims('01170000-0000-0000-0000-0000000000a1', '01170000-0000-0000-0000-0000000000c1');

select throws_ok(
  $q$ select public.set_center_module('booking', true) $q$,
  '22023', null, 'Продаваемый модуль владелец не включает — его даёт тариф (А-8)');
select throws_like(
  $q$ select public.assistant_begin() $q$,
  '%входит в тариф «Расширенный»%',
  'Ассистент на «Базовом»: отказ про тариф до квоты, «Расширенный», а не «Пробный»/«Solo» (А-4, А-7)');
select is(
  (select source from public.module_state() where module_code = 'booking'), 'none',
  'module_state: запись на «Базовом» — none');
select is(
  (select min_plan_name from public.module_state() where module_code = 'booking'), 'Расширенный',
  'module_state: минимальный тариф для записи — «Расширенный»');
select throws_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant', 'подарок') $q$,
  '42501', null, 'Владелец центра не вызывает RPC платформы');

select is(
  public.plan_limit('01170000-0000-0000-0000-0000000000c1', 'ai_notes_month'), 0,
  'Лимит заметок «Базового» — 0');


-- 5. Платформа: подключить, закрыть, срок, гонка ---------------------------------------------------

select tests_claims('01170000-0000-0000-0000-0000000000a3', null);

select throws_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant', 'х') $q$,
  '22023', null, 'Причина короче 3 символов — отказ');
select throws_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'clinic', 'grant', 'подарок') $q$,
  '22023', null, 'grant модуля типа центра — отказ: его включает владелец');
select throws_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant', 'подарок',
        public.center_today('01170000-0000-0000-0000-0000000000c1') - 1) $q$,
  '22023', null, 'Срок в прошлом — отказ (А-13)');

select lives_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant', 'пилот на месяц',
        public.center_today('01170000-0000-0000-0000-0000000000c1')) $q$,
  'Подключить запись центру на «Базовом» до сегодняшнего дня включительно');
select ok(
  public.center_has_module('01170000-0000-0000-0000-0000000000c1', 'booking'),
  'Срок «сегодня» в поясе центра — действует');
select tests_claims(null, null);
select is(
  (select is_open from public.booking_center_info('centr-0117-base')), true,
  'Витрина центра на «Базовом» с подарком открылась');
select tests_claims('01170000-0000-0000-0000-0000000000a3', null);

select lives_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant', 'продлили пилот') $q$,
  'Повторное решение по тому же модулю');
select is(
  (select count(*)::int from public.center_module_overrides
    where center_id = '01170000-0000-0000-0000-0000000000c1' and module_code = 'booking' and revoked_at is null),
  1, 'Живое решение одно — прежнее закрыто (А-11)');

select lives_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c1', 'ai', 'grant', 'подарок ИИ') $q$,
  'Подарить ИИ центру на «Базовом»');
select is(
  public.plan_limit('01170000-0000-0000-0000-0000000000c1', 'ai_notes_month'), 50,
  'Подарок ИИ на «Базовом» — лимит «Расширенного», 50 (А-5)');
select is(
  public.plan_limit('01170000-0000-0000-0000-0000000000c1', 'ai_questions_month'), 200,
  'Подарок ИИ на «Базовом» — вопросы тоже по «Расширенному», 200');

select lives_ok(
  $q$ select public.platform_set_module_override('01170000-0000-0000-0000-0000000000c2', 'clinic', 'block', 'нарушение условий') $q$,
  'Закрыть клинику центру на «Расширенном»');
select ok(
  not public.center_has_module('01170000-0000-0000-0000-0000000000c2', 'clinic'),
  'block закрывает модуль типа центра, даже если владелец его включил');
select ok(
  public.module_denied_text('01170000-0000-0000-0000-0000000000c2', 'clinic') like '%закрыт администратором платформы%',
  'Текст отказа клиники — про платформу, а не «включите в Настройки → Модули» (А-8)');

select is(
  (select count(*)::int from public.platform_center_actions
    where center_id = '01170000-0000-0000-0000-0000000000c1' and action = 'module_grant'
      and details ->> 'module' = 'booking'),
  2, 'Журнал платформы: два решения по записи, модуль — в details');
select is_empty(
  $$ select 1 from public.events e
      where e.center_id in ('01170000-0000-0000-0000-0000000000c1', '01170000-0000-0000-0000-0000000000c2')
        and e.payload::text like '%пилот%' $$,
  'Причина не попадает в events (0099 Р6)');
select is_empty(
  $$ select 1 from public.audit_log a where a.table_name = 'center_module_overrides' $$,
  'Решения платформы не пишутся в audit_log центра (А-9)');


-- 6. Владелец видит итог без причины ---------------------------------------------------------------

select tests_claims('01170000-0000-0000-0000-0000000000a4', '01170000-0000-0000-0000-0000000000c2');

select is(
  (select source from public.module_state() where module_code = 'clinic'), 'block',
  'module_state владельца: клиника закрыта платформой');
select throws_ok(
  $q$ select public.set_center_module('clinic', true) $q$,
  'PT403', null, 'Включить клинику, закрытую платформой, нельзя — до раннего выхода (А-8)');
select lives_ok(
  $q$ select public.set_center_module('clinic', false) $q$,
  'Выключить — можно всегда');

select tests_claims('01170000-0000-0000-0000-0000000000a1', '01170000-0000-0000-0000-0000000000c1');
select is(
  (select source from public.module_state() where module_code = 'booking'), 'grant',
  'module_state владельца «Базового»: запись подключена платформой');
set local role authenticated;
select is(
  (select count(*)::int from public.center_module_overrides), 0,
  'Владелец центра не читает решения платформы напрямую — даже по своему центру (RLS)');
reset role;
select tests_claims('01170000-0000-0000-0000-0000000000a3', null);
set local role authenticated;
select ok(
  (select count(*)::int from public.center_module_overrides) >= 3,
  'Администратор платформы читает решения');
reset role;


-- 7. Срок истёк, снятие, смена тарифа -------------------------------------------------------------

select tests_claims('01170000-0000-0000-0000-0000000000a3', null);

-- Срок «вчера» в поясе центра: живое решение снимаем RPC, истёкшее
-- вставляем напрямую (RPC прошлую дату не примет, правки строк запрещены).
select public.platform_clear_module_override('01170000-0000-0000-0000-0000000000c1', 'booking', 'перевыпуск');
select set_config('request.jwt.claims', '', true);
insert into public.center_module_overrides (center_id, module_code, mode, until)
values ('01170000-0000-0000-0000-0000000000c1', 'booking', 'grant',
        public.center_today('01170000-0000-0000-0000-0000000000c1') - 1);
select throws_ok(
  $q$ update public.center_module_overrides set until = null
       where center_id = '01170000-0000-0000-0000-0000000000c1' and module_code = 'booking' and revoked_at is null $q$,
  '42501', null, 'Решение платформы не переписывается задним числом');
select ok(
  not public.center_has_module('01170000-0000-0000-0000-0000000000c1', 'booking'),
  'Истёкший срок не действует — без крона (А-13)');

select tests_claims('01170000-0000-0000-0000-0000000000a3', null);
select lives_ok(
  $q$ select public.platform_clear_module_override('01170000-0000-0000-0000-0000000000c2', 'clinic', 'разобрались') $q$,
  'Снять решение платформы');
select throws_ok(
  $q$ select public.platform_clear_module_override('01170000-0000-0000-0000-0000000000c2', 'clinic', 'повтор') $q$,
  '23514', null, 'Повторное снятие — решения нет');

-- Понижение «Расширенный» → «Базовый» и обратно: тариф меняет только
-- администратор платформы (centers_protect_plan), claims — его.
select tests_claims('01170000-0000-0000-0000-0000000000a3', null);
update public.centers set plan = 'base' where id = '01170000-0000-0000-0000-0000000000c2';
select ok(
  not public.center_has_module('01170000-0000-0000-0000-0000000000c2', 'booking'),
  'Понижение до «Базового» закрывает запись');
select is(
  (select count(*)::int from public.center_modules
    where center_id = '01170000-0000-0000-0000-0000000000c2' and module_code in ('booking', 'ai')),
  0, 'У продаваемых модулей строк center_modules нет — смена тарифа их не создаёт и не удаляет');
update public.centers set plan = 'pro' where id = '01170000-0000-0000-0000-0000000000c2';
select ok(
  public.center_has_module('01170000-0000-0000-0000-0000000000c2', 'booking'),
  'Повышение возвращает запись');

select * from finish();
rollback;
