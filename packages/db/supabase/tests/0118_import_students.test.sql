-- pgTAP: импорт учеников (0118, этап 21).
--
-- Права и порядок проверок (А-11); предпросмотр = загрузка и ничего не
-- оставляет (А-2); один телефон — один родитель, конфликт имени (А-1);
-- дубли и архив (А-6); ошибки строк по-русски без имён констрейнтов (А-4);
-- лимит тарифа посреди пачки; воронка — служебный переход (А-5); событие
-- без ПД (А-9). reset role не сбрасывает claims — tests_claims явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Гранты --------------------------------------------------------------------------------------

select ok(
  has_function_privilege('authenticated', 'public.import_students(jsonb,boolean,text)', 'execute')
  and not has_function_privilege('anon', 'public.import_students(jsonb,boolean,text)', 'execute')
  and not has_function_privilege('authenticated', 'public.import_name_key(text)', 'execute'),
  'import_students — authenticated, не anon; import_name_key без грантов');


-- 2. Фикстура ------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01180000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0118@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 6) n;

-- c1 — пробный (лимит 200 учеников), c2 — чужой, c3 — истёкший Solo (readonly).
insert into public.centers (id, name, slug, settings) values
  ('01180000-0000-0000-0000-0000000000c1', 'Центр 0118', 'centr-0118', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01180000-0000-0000-0000-0000000000c2', 'Чужой 0118', 'chuzhoi-0118', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.centers (id, name, slug, plan, subscription_until, settings) values
  ('01180000-0000-0000-0000-0000000000c3', 'Истёк 0118', 'istek-0118', 'solo', now() - interval '2 days',
   '{"timezone":"Asia/Bishkek"}'::jsonb);

insert into public.teachers (id, center_id, full_name) values
  ('01180000-0000-0000-0000-0000000000b1', '01180000-0000-0000-0000-0000000000c1', 'Специалист 0118');

-- Уже в центре: мама Айгуль с ребёнком Алиханом и архивной Асель; родитель с кабинетом.
insert into public.payers (id, center_id, full_name, phone) values
  ('01180000-0000-0000-0000-0000000000d1', '01180000-0000-0000-0000-0000000000c1', 'Айгуль Асанова', '+996700011801'),
  ('01180000-0000-0000-0000-0000000000d2', '01180000-0000-0000-0000-0000000000c1', 'Бакыт Осмонов',  '+996700011802');
insert into public.students (center_id, full_name, payer_id, status) values
  ('01180000-0000-0000-0000-0000000000c1', 'Алихан Асанов', '01180000-0000-0000-0000-0000000000d1', 'active'),
  ('01180000-0000-0000-0000-0000000000c1', 'Асель Асанова', '01180000-0000-0000-0000-0000000000d1', 'archived');

-- 1 owner · 2 admin · 3 registrar · 4 teacher · 5 parent (кабинет у d2) · 6 owner истёкшего.
insert into public.memberships (user_id, center_id, role, teacher_id, payer_id) values
  ('01180000-0000-0000-0000-0000000000a1', '01180000-0000-0000-0000-0000000000c1', 'owner',     null, null),
  ('01180000-0000-0000-0000-0000000000a2', '01180000-0000-0000-0000-0000000000c1', 'admin',     null, null),
  ('01180000-0000-0000-0000-0000000000a3', '01180000-0000-0000-0000-0000000000c1', 'registrar', null, null),
  ('01180000-0000-0000-0000-0000000000a4', '01180000-0000-0000-0000-0000000000c1', 'teacher',   '01180000-0000-0000-0000-0000000000b1', null),
  ('01180000-0000-0000-0000-0000000000a5', '01180000-0000-0000-0000-0000000000c1', 'parent',    null, '01180000-0000-0000-0000-0000000000d2'),
  ('01180000-0000-0000-0000-0000000000a6', '01180000-0000-0000-0000-0000000000c3', 'owner',     null, null);

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;

-- Файл предпросмотра и загрузки — одинаковый.
create temporary table t_rows as select $j$[
  {"row_no": 2, "full_name": "Нурлан Токтогулов", "birth_date": "2019-03-14", "gender": "мальчик",
   "payer_name": "Гульмира Токтогулова", "payer_phone": "0700 01 18 10", "relation": "мама"},
  {"row_no": 3, "full_name": "Айбек Токтогулов", "payer_name": "гульмира  токтогулова", "payer_phone": "+996 700 011 810"},
  {"row_no": 4, "full_name": "Нурлан Токтогулов", "payer_name": "Гульмира Токтогулова", "payer_phone": "0700011810"},
  {"row_no": 5, "full_name": "Эмир Асанов", "payer_name": "Айгуль Асанова", "payer_phone": "0700011801"},
  {"row_no": 6, "full_name": "Алихан  асанов", "payer_name": "Айгуль Асанова", "payer_phone": "0700011801"},
  {"row_no": 7, "full_name": "Асель Асанова", "payer_name": "Айгуль Асанова", "payer_phone": "0700011801"},
  {"row_no": 8, "full_name": "Чужой ребёнок", "payer_name": "Соседка", "payer_phone": "0700011801"},
  {"row_no": 9, "full_name": "", "payer_name": "Мама", "payer_phone": "0700011899"},
  {"row_no": 10, "full_name": "Без телефона", "payer_name": "Мама", "payer_phone": "12"},
  {"row_no": 11, "full_name": "Пол", "gender": "ребёнок", "payer_name": "Мама", "payer_phone": "0700011898"},
  {"row_no": 12, "full_name": "Будущий", "birth_date": "2099-01-01", "payer_name": "Мама", "payer_phone": "0700011897"},
  {"row_no": 13, "full_name": "Дата", "birth_date": "2026-02-30", "payer_name": "Мама", "payer_phone": "0700011896"},
  {"row_no": 14, "full_name": "Кабинет", "payer_name": "Бакыт Осмонов", "payer_phone": "0700011802"}
]$j$::jsonb as rows;
grant select on t_rows to authenticated;


-- 3. Права и порядок проверок ----------------------------------------------------------------------

select tests_claims('01180000-0000-0000-0000-0000000000a4', '01180000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.import_students((select rows from t_rows)) $q$, '42501', null,
  'Специалист не импортирует');
select tests_claims('01180000-0000-0000-0000-0000000000a5', '01180000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.import_students((select rows from t_rows)) $q$, '42501', null,
  'Родитель не импортирует');
select tests_claims('01180000-0000-0000-0000-0000000000a1', '01180000-0000-0000-0000-0000000000c2');
select throws_ok($q$ select public.import_students((select rows from t_rows)) $q$, '42501', null,
  'Чужой центр в claims — отказ');
select tests_claims(null, null);
select throws_ok($q$ select public.import_students((select rows from t_rows)) $q$, '42501', null,
  'Без сессии — отказ');
select tests_claims('01180000-0000-0000-0000-0000000000a6', '01180000-0000-0000-0000-0000000000c3');
select throws_ok($q$ select public.import_students((select rows from t_rows), true) $q$, 'PT402', null,
  'Истёкший центр: предпросмотр — один PT402 на входе, а не ошибки строк');

select tests_claims('01180000-0000-0000-0000-0000000000a1', '01180000-0000-0000-0000-0000000000c1');
select throws_ok($q$ select public.import_students('[]'::jsonb) $q$, '22023', null, 'Пустой файл — отказ');
select throws_ok(
  $q$ select public.import_students((select jsonb_agg(jsonb_build_object('row_no', n, 'full_name', 'Р' || n,
        'payer_name', 'М', 'payer_phone', '07000' || lpad(n::text, 5, '0'))) from generate_series(1, 51) n), false) $q$,
  '22023', null, 'Боевая пачка больше 50 строк — отказ целиком');
select throws_ok(
  $q$ select public.import_students((select rows from t_rows), true, 'completed') $q$,
  '22023', null, 'Этап «Курс окончен» для импорта — отказ');
select throws_ok(
  $q$ select public.import_students((select rows from t_rows), null) $q$,
  '22023', null, 'p_dry_run = null — отказ, а не загрузка мимо лимитов пачки');
select throws_ok(
  $q$ select public.import_students((select jsonb_agg(jsonb_build_object('row_no', n)) from generate_series(1, 501) n), true) $q$,
  '22023', null, 'Предпросмотр больше 500 строк — отказ');
select tests_claims('01180000-0000-0000-0000-0000000000a6', '01180000-0000-0000-0000-0000000000c3');
select throws_ok($q$ select public.import_students((select rows from t_rows), false) $q$, 'PT402', null,
  'Истёкший центр: загрузка — тоже PT402 на входе');
select tests_claims('01180000-0000-0000-0000-0000000000a3', '01180000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.import_students((select rows from t_rows), true) $q$, 'Регистратор делает предпросмотр');
select tests_claims('01180000-0000-0000-0000-0000000000a2', '01180000-0000-0000-0000-0000000000c1');
select lives_ok($q$ select public.import_students((select rows from t_rows), true) $q$, 'Администратор делает предпросмотр');
select tests_claims('01180000-0000-0000-0000-0000000000a1', '01180000-0000-0000-0000-0000000000c1');


-- 4. Предпросмотр -----------------------------------------------------------------------------------

create temporary table t_audit_before as
select count(*)::int as n from public.audit_log where center_id = '01180000-0000-0000-0000-0000000000c1';

create temporary table t_preview as
select public.import_students((select rows from t_rows), true) as r;
grant select on t_preview to authenticated;

create or replace function pg_temp.st(p jsonb, p_row int) returns text language sql as $$
  select x ->> 'status' from jsonb_array_elements(p -> 'rows') x where (x ->> 'row_no')::int = p_row;
$$;

select is(pg_temp.st((select r from t_preview), 2), 'created', 'Строка 2: новый ребёнок и новый родитель');
select is(pg_temp.st((select r from t_preview), 3), 'created',
  'Строка 3: тот же телефон и то же ФИО родителя (другой регистр и пробелы) — второй ребёнок той же мамы');
select is(
  (select x ->> 'payer' from jsonb_array_elements((select r from t_preview) -> 'rows') x where (x ->> 'row_no')::int = 3),
  'existing', 'Строка 3 видит родителя, созданного строкой 2 в том же файле (А-2)');
select is(pg_temp.st((select r from t_preview), 4), 'duplicate',
  'Строка 4 — дубль строки 2 в том же файле: предпросмотр видит предыдущие строки');
select is(pg_temp.st((select r from t_preview), 5), 'created', 'Строка 5: родитель уже в центре');
select is(pg_temp.st((select r from t_preview), 6), 'duplicate', 'Строка 6: ребёнок уже есть у этого родителя');
select is(pg_temp.st((select r from t_preview), 7), 'archived_duplicate', 'Строка 7: ребёнок в архиве (А-6)');
select is(pg_temp.st((select r from t_preview), 8), 'payer_conflict',
  'Строка 8: тот же номер, другое ФИО родителя — конфликт, а не чужая семья (А-1)');
select is(pg_temp.st((select r from t_preview), 9), 'error', 'Строка 9: без ФИО ребёнка');
select is(pg_temp.st((select r from t_preview), 10), 'error', 'Строка 10: неверный телефон');
select is(pg_temp.st((select r from t_preview), 11), 'error', 'Строка 11: пол не распознан');
select is(pg_temp.st((select r from t_preview), 12), 'error', 'Строка 12: дата рождения в будущем');
select is(pg_temp.st((select r from t_preview), 13), 'error', 'Строка 13: несуществующая дата');
select ok(
  (select (x ->> 'parent_cabinet')::boolean from jsonb_array_elements((select r from t_preview) -> 'rows') x
    where (x ->> 'row_no')::int = 14),
  'Строка 14: у родителя есть кабинет — предпросмотр предупреждает');
select is_empty(
  $$ select x from jsonb_array_elements((select r from t_preview) -> 'rows') x
      where x ->> 'message' ~* '(constraint|violates|_uniq|_check)' $$,
  'Ни одно сообщение не содержит имён констрейнтов (А-4)');
select is_empty(
  $$ select x from jsonb_array_elements((select r from t_preview) -> 'rows') x where x ->> 'student_id' is not null $$,
  'Предпросмотр не отдаёт student_id откатанных строк');

select is((select count(*)::int from public.students where center_id = '01180000-0000-0000-0000-0000000000c1'), 2,
  'После предпросмотра учеников столько же');
select is((select count(*)::int from public.payers where center_id = '01180000-0000-0000-0000-0000000000c1'), 2,
  'После предпросмотра родителей столько же');
select is_empty(
  $$ select 1 from public.events where center_id = '01180000-0000-0000-0000-0000000000c1'
      and type in ('student.created', 'payer.created', 'students.imported') $$,
  'После предпросмотра событий нет');
select is_empty(
  $$ select 1 from public.funnel_events where center_id = '01180000-0000-0000-0000-0000000000c1' and cause = 'import' $$,
  'После предпросмотра истории воронки от импорта нет');
select is(
  (select count(*)::int from public.audit_log where center_id = '01180000-0000-0000-0000-0000000000c1'),
  (select n from t_audit_before), 'После предпросмотра audit_log не вырос');
select is(
  coalesce(current_setting('logocrm.funnel_is_service', true), '') || '|' || coalesce(current_setting('logocrm.funnel_cause', true), ''),
  '|', 'Служебные флаги воронки сброшены после вызова');


-- 5. Загрузка ---------------------------------------------------------------------------------------

create temporary table t_load as
select public.import_students((select rows from t_rows), false) as r;

select is(
  (select string_agg((x ->> 'row_no') || ':' || (x ->> 'status'), ',' order by (x ->> 'row_no')::int)
     from jsonb_array_elements((select r from t_load) -> 'rows') x),
  (select string_agg((x ->> 'row_no') || ':' || (x ->> 'status'), ',' order by (x ->> 'row_no')::int)
     from jsonb_array_elements((select r from t_preview) -> 'rows') x),
  'Загрузка дала те же статусы, что предпросмотр (А-2)');
select is(((select r from t_load) ->> 'created')::int, 4, 'Создано четверо: строки 2, 3, 5, 14');
select is_empty(
  $$ select x from jsonb_array_elements((select r from t_load) -> 'rows') x
      where x ->> 'status' = 'created' and x ->> 'student_id' is null $$,
  'В боевом ответе у созданных есть student_id');
select is(
  (select count(*)::int from public.payers where center_id = '01180000-0000-0000-0000-0000000000c1'
      and public.normalize_kg_phone(phone) = '+996700011810'),
  1, 'Два ребёнка одной мамы — один родитель');
select is(
  (select count(*)::int from public.events where center_id = '01180000-0000-0000-0000-0000000000c1' and type = 'students.imported'),
  1, 'Одно событие students.imported на пачку');
select is_empty(
  $$ select k from public.events e, jsonb_object_keys(e.payload) k
      where e.center_id = '01180000-0000-0000-0000-0000000000c1' and e.type = 'students.imported'
        and k not in ('center_id', 'created') $$,
  'В students.imported нет персональных данных (А-9)');
select is(
  (select count(*)::int from public.events where center_id = '01180000-0000-0000-0000-0000000000c1' and type = 'student.created'),
  4, 'student.created — по числу созданных');
select ok(
  (select bool_and(f.is_service and f.cause = 'import' and f.to_stage = 'active')
     from public.funnel_events f join public.students s on s.id = f.student_id
    where f.center_id = '01180000-0000-0000-0000-0000000000c1' and s.source = 'import'),
  'Воронка: служебный вход «Занимается» с причиной import (А-5)');
select is(
  (select count(*)::int from public.students where center_id = '01180000-0000-0000-0000-0000000000c1' and source = 'import'),
  4, 'У импортированных source = import');

-- Повтор той же пачки (потерянный ответ сети) — дубли, ничего не создаётся.
select is(
  (public.import_students((select rows from t_rows), false) ->> 'created')::int, 0,
  'Повтор пачки после успешной загрузки — ничего не создаётся');

-- Подтверждение «тот же родитель» по конфликту.
select is(
  pg_temp.st(public.import_students(
    jsonb_build_array(jsonb_build_object('row_no', 8, 'full_name', 'Чужой ребёнок',
      'payer_name', 'Соседка', 'payer_phone', '0700011801', 'confirm_payer', true)), false), 8),
  'created', 'Конфликт, подтверждённый флагом «тот же родитель», — создан к существующему');

-- Конфликт внутри одного файла и его подтверждение (ревью SQL, п. 2).
select is(
  pg_temp.st(public.import_students($j$[
    {"row_no": 2, "full_name": "Тимур Бекова", "payer_name": "Гульнара Бекова", "payer_phone": "0700011870"},
    {"row_no": 3, "full_name": "Сара Бекова", "payer_name": "Гуля Бекова", "payer_phone": "0700011870"}
  ]$j$::jsonb, true), 3),
  'payer_conflict', 'Конфликт внутри файла виден в предпросмотре');
select is(
  pg_temp.st(public.import_students($j$[
    {"row_no": 2, "full_name": "Тимур Бекова", "payer_name": "Гульнара Бекова", "payer_phone": "0700011870"},
    {"row_no": 3, "full_name": "Сара Бекова", "payer_name": "Гуля Бекова", "payer_phone": "0700011870", "confirm_payer": true}
  ]$j$::jsonb, false), 3),
  'created', 'Подтверждённый конфликт внутри файла загружается');

-- «Кем приходится»: регистр и синонимы — к значениям базы, неизвестное — понятная ошибка.
select is(
  pg_temp.st(public.import_students($j$[
    {"row_no": 2, "full_name": "Мира", "payer_name": "Мать Миры", "payer_phone": "0700011871", "relation": "Мама"}
  ]$j$::jsonb, false), 2),
  'created', '«Мама» с заглавной — принято');
select is(
  (select relation from public.payers where center_id = '01180000-0000-0000-0000-0000000000c1'
      and public.normalize_kg_phone(phone) = '+996700011871'),
  'мама', 'relation сохранён как «мама»');
select is(
  (select x ->> 'message' from jsonb_array_elements(public.import_students($j$[
    {"row_no": 2, "full_name": "Тёма", "payer_name": "Тётя", "payer_phone": "0700011872", "relation": "тётя"}
  ]$j$::jsonb, true) -> 'rows') x),
  'Кем приходится — мама, папа, бабушка, дедушка, опекун или другое', 'Неизвестное родство — понятный текст');


-- 6. Лимит тарифа посреди пачки ------------------------------------------------------------------------

-- Лимит учеников пробного — 200; в центре сейчас 7 учеников (6 живых + архив не в счёт).
select is(
  (select count(*)::int from jsonb_array_elements(public.import_students(
     (select jsonb_agg(jsonb_build_object('row_no', n, 'full_name', 'Ученик ' || n,
        'payer_name', 'Родитель ' || n, 'payer_phone', '0701' || lpad(n::text, 6, '0'))) from generate_series(1, 300) n),
     true) -> 'rows') x
    where x ->> 'status' = 'error' and x ->> 'message' ~ 'Тариф|тариф'),
  300 - (200 - (select count(*)::int from public.students
                 where center_id = '01180000-0000-0000-0000-0000000000c1' and deleted_at is null and status <> 'archived')),
  'Предпросмотр считает лимит тарифа по предыдущим строкам файла: лишние строки — ошибка с текстом тарифа');

select * from finish();
rollback;
