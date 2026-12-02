-- pgTAP: сессионные функции в политиках RLS — один раз на запрос (0113).
--
-- Забор: в политиках public вызовы current_center()/my_role()/… стоят только
-- в точной форме ( SELECT f() AS f) — InitPlan, а не SubPlan; генераторы
-- дают ту же форму; забор ловит необёрнутую политику. Смоук семантики по
-- ролям: смысл прав не изменился. Основное держат существующие pgTAP.
-- reset role не сбрасывает claims — tests_claims явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(16);


-- 1. Забор (Р1, Р3, Р7) --------------------------------------------------------------------------

-- search_path '' — pg_get_expr квалифицирует public.* и auth.*, как в миграции.
-- Политика годна, если все вызовы из списка — в точной обёртке.
create or replace function public.t0113_unwrapped()
  returns table (tbl text, pol text)
  language sql stable set search_path = '' as $$
  with e as (
    select c.relname::text as tbl, p.polname::text as pol,
           coalesce(pg_catalog.pg_get_expr(p.polqual, p.polrelid), '') || ' '
           || coalesce(pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid), '') as txt
      from pg_catalog.pg_policy p
      join pg_catalog.pg_class c on c.oid = p.polrelid
      join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public'
  )
  select e.tbl, e.pol from e
   where pg_catalog.regexp_count(e.txt,
           '\m(public\.(current_center|my_role|my_teacher_id|my_payer_id|can_finance|can_front_desk|can_payments|is_platform_admin)|auth\.uid)\(\)')
      <> pg_catalog.regexp_count(e.txt,
           '\( SELECT (public\.(current_center|my_role|my_teacher_id|my_payer_id|can_finance|can_front_desk|can_payments|is_platform_admin)|auth\.uid)\(\) AS \w+\)')
   order by 1, 2;
$$;

select is_empty('select * from public.t0113_unwrapped()',
  'Во всех политиках public сессионные функции — в ( SELECT … AS …)');

select ok(
  (select p.prosrc like '%(select public.current_center())%' and p.prosrc like '%(select public.my_role())%'
          and p.prosrc !~ '(?<!select )public\.(current_center|my_role)\(\)'
     from pg_proc p where p.oid = 'public.apply_tenant_rls(text,boolean)'::regprocedure),
  'apply_tenant_rls генерирует обёрнутую форму');
select ok(
  (select p.prosrc like '%(select public.current_center())%' and p.prosrc like '%(select public.my_role())%'
          and p.prosrc !~ '(?<!select )public\.(current_center|my_role)\(\)'
     from pg_proc p where p.oid = 'public.apply_role_rls(text,text,text,boolean)'::regprocedure),
  'apply_role_rls генерирует обёрнутую форму');

-- Забор ловит регрессию: политика прямым текстом без обёртки.
create table public.t0113_probe (id int, center_id uuid);
alter table public.t0113_probe enable row level security;
create policy t0113_bare on public.t0113_probe for select to authenticated
  using (center_id = public.current_center() and public.my_role() = 'owner');
select results_eq('select pol from public.t0113_unwrapped()', $$values ('t0113_bare'::text)$$,
  'Необёрнутая политика попадает в забор');
-- И новая таблица через генератор — сразу в обёрнутой форме.
drop policy t0113_bare on public.t0113_probe;
call public.apply_tenant_rls('t0113_probe', false);
select is_empty('select * from public.t0113_unwrapped()', 'Генератор даёт политику, которую забор пропускает');
drop table public.t0113_probe;


-- 2. Фикстура для смоука семантики ----------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01130000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0113@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 6) n;

insert into public.centers (id, name, slug, settings) values
  ('01130000-0000-0000-0000-0000000000c1', 'Центр 0113', 'centr-0113', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01130000-0000-0000-0000-0000000000c2', 'Чужой 0113', 'chuzhoy-0113', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.teachers (id, center_id, full_name) values
  ('01130000-0000-0000-0000-0000000000b1', '01130000-0000-0000-0000-0000000000c1', 'Специалист 0113'),
  ('01130000-0000-0000-0000-0000000000b2', '01130000-0000-0000-0000-0000000000c1', 'Другой 0113');
insert into public.payers (id, center_id, full_name, phone) values
  ('01130000-0000-0000-0000-0000000000d1', '01130000-0000-0000-0000-0000000000c1', 'Мама 0113', '+996700011301'),
  ('01130000-0000-0000-0000-0000000000d2', '01130000-0000-0000-0000-0000000000c1', 'Папа 0113', '+996700011302');
insert into public.students (id, center_id, full_name, payer_id) values
  ('01130000-0000-0000-0000-000000000e01', '01130000-0000-0000-0000-0000000000c1', 'Аня 0113', '01130000-0000-0000-0000-0000000000d1'),
  ('01130000-0000-0000-0000-000000000e02', '01130000-0000-0000-0000-0000000000c1', 'Боря 0113', '01130000-0000-0000-0000-0000000000d2');

-- 1 owner · 2 teacher · 3 parent (Аня) · 4 registrar · 5 finance · 6 owner чужого центра.
insert into public.memberships (user_id, center_id, role, teacher_id, payer_id) values
  ('01130000-0000-0000-0000-0000000000a1', '01130000-0000-0000-0000-0000000000c1', 'owner',     null, null),
  ('01130000-0000-0000-0000-0000000000a2', '01130000-0000-0000-0000-0000000000c1', 'teacher',   '01130000-0000-0000-0000-0000000000b1', null),
  ('01130000-0000-0000-0000-0000000000a3', '01130000-0000-0000-0000-0000000000c1', 'parent',    null, '01130000-0000-0000-0000-0000000000d1'),
  ('01130000-0000-0000-0000-0000000000a4', '01130000-0000-0000-0000-0000000000c1', 'registrar', null, null),
  ('01130000-0000-0000-0000-0000000000a5', '01130000-0000-0000-0000-0000000000c1', 'finance',   null, null),
  ('01130000-0000-0000-0000-0000000000a6', '01130000-0000-0000-0000-0000000000c2', 'owner',     null, null);

insert into public.services (id, center_id, name, default_price_tiyin) values
  ('01130000-0000-0000-0000-0000000005e1', '01130000-0000-0000-0000-0000000000c1', 'Логопед 0113', 100000);

insert into public.subscriptions (center_id, student_id, payer_id, lessons_total, price_tiyin, lesson_price_tiyin, starts_at, ends_at)
values
  ('01130000-0000-0000-0000-0000000000c1', '01130000-0000-0000-0000-000000000e01', '01130000-0000-0000-0000-0000000000d1', 8, 400000, 50000, current_date - 10, current_date + 50),
  ('01130000-0000-0000-0000-0000000000c1', '01130000-0000-0000-0000-000000000e02', '01130000-0000-0000-0000-0000000000d2', 8, 400000, 50000, current_date - 10, current_date + 50);

-- Занятие специалиста b1 и занятие специалиста b2.
insert into public.lessons (id, center_id, teacher_id, service_id, student_id, status, starts_at, ends_at) values
  ('01130000-0000-0000-0000-000000000101', '01130000-0000-0000-0000-0000000000c1', '01130000-0000-0000-0000-0000000000b1',
   '01130000-0000-0000-0000-0000000005e1', '01130000-0000-0000-0000-000000000e01', 'planned',
   date_trunc('hour', now()) + interval '2 days', date_trunc('hour', now()) + interval '2 days 45 minutes'),
  ('01130000-0000-0000-0000-000000000102', '01130000-0000-0000-0000-0000000000c1', '01130000-0000-0000-0000-0000000000b2',
   '01130000-0000-0000-0000-0000000005e1', '01130000-0000-0000-0000-000000000e02', 'planned',
   date_trunc('hour', now()) + interval '3 days', date_trunc('hour', now()) + interval '3 days 45 minutes');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;


-- 3. Смоук семантики по ролям ---------------------------------------------------------------------

select public.tests_claims('01130000-0000-0000-0000-0000000000a1', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.subscriptions), 2, 'owner видит абонементы своего центра');
select throws_ok(
  $$ insert into public.payers (center_id, full_name, phone)
     values ('01130000-0000-0000-0000-0000000000c2', 'Чужой', '+996700011399') $$,
  '42501', null, 'owner не вставляет строку в чужой центр (with check)');
reset role;

select public.tests_claims('01130000-0000-0000-0000-0000000000a6', '01130000-0000-0000-0000-0000000000c2');
set local role authenticated;
select is((select count(*)::int from public.subscriptions), 0, 'owner чужого центра — ноль абонементов');
reset role;

select public.tests_claims('01130000-0000-0000-0000-0000000000a2', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.subscriptions), 0, 'teacher — ноль абонементов');
select is((select array_agg(id) from public.lessons), array['01130000-0000-0000-0000-000000000101'::uuid],
  'teacher видит только свои занятия (my_teacher_id)');
reset role;

select public.tests_claims('01130000-0000-0000-0000-0000000000a3', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select array_agg(id) from public.students), array['01130000-0000-0000-0000-000000000e01'::uuid],
  'parent видит только своего ребёнка (my_payer_id)');
select is((select array_agg(id) from public.payers), array['01130000-0000-0000-0000-0000000000d1'::uuid],
  'parent видит только себя как плательщика');
reset role;

select public.tests_claims('01130000-0000-0000-0000-0000000000a4', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.students), 2, 'registrar читает учеников (apply_role_rls)');
select lives_ok(
  $$ update public.students set full_name = 'Аня Регистратор' where id = '01130000-0000-0000-0000-000000000e01' $$,
  'registrar правит ученика');
reset role;

select public.tests_claims('01130000-0000-0000-0000-0000000000a5', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.subscriptions), 2, 'finance видит абонементы (tenant_finance_select)');
reset role;

-- InitPlan не кэширует значение между операторами: смена центра в той же транзакции.
select public.tests_claims('01130000-0000-0000-0000-0000000000a1', '01130000-0000-0000-0000-0000000000c1');
set local role authenticated;
create temporary table t0113_seen on commit drop as select count(*)::int as n from public.subscriptions;
reset role;
select public.tests_claims('01130000-0000-0000-0000-0000000000a6', '01130000-0000-0000-0000-0000000000c2');
set local role authenticated;
select is((select n from t0113_seen) || '/' || (select count(*)::int from public.subscriptions), '2/0',
  'После смены claims следующий оператор видит уже другой центр');
reset role;
select public.tests_claims('01130000-0000-0000-0000-0000000000a1', '01130000-0000-0000-0000-0000000000c1');

select * from finish();
rollback;
