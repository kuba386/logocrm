-- pgTAP: тарифы по функциям (0116).
--
-- Новые base/pro/ai публичны с ценами владельца и лимитами Р2; старые
-- solo/studio/center скрыты, цены и лимиты прежние. Заявка: trial выбирает
-- только публичный тариф; центр на скрытом тарифе продлевает свой, но не
-- выбирает чужой скрытый. Скидка за год — 25 % (общий набор с Vitest — в
-- tests/0084 и packages/core/src/platform-payment.test.ts). Права хелпера
-- не изменились.
--
-- reset role не сбрасывает request.jwt.claims — tests_claims() явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(17);


-- 1. Справочник (Р1, Р2) ----------------------------------------------------------------------------------

select is(
  (select string_agg(code || ':' || price_tiyin || ':' || is_public, ',' order by sort) from public.plans where code in ('base', 'pro', 'ai')),
  'base:150000:true,pro:390000:true,ai:790000:true',
  'Базовый 1 500, Расширенный 3 900, AI 7 900 — публичные');
select is(
  (select string_agg(code || ':' || price_tiyin || ':' || is_public, ',' order by sort) from public.plans where code in ('solo', 'studio', 'center')),
  'solo:99000:false,studio:390000:false,center:790000:false',
  'Старые тарифы скрыты, цены прежние');
select is(
  (select (limits ->> 'teachers')::int from public.plans where code = 'center'), -1,
  'Center — лимиты прежние: специалисты без ограничения');
select is(
  (select string_agg(code || ':' || (limits ->> 'teachers') || '/' || (limits ->> 'students') || '/' || (limits ->> 'ai_notes_month') || '/' || (limits ->> 'ai_questions_month'), ',' order by sort)
     from public.plans where code in ('base', 'pro', 'ai')),
  'base:-1/300/0/0,pro:-1/300/50/200,ai:-1/300/1000/2000',
  'Специалисты без ограничения, до 300 учеников; тарифы различает ИИ');
select is(public.platform_prepay_discount_pct(12), 25, 'За год — 25 %');
select is(public.platform_prepay_discount_pct(6), 10, 'За 6 месяцев — 10 %');


-- Фикстура: А — trial, Б — живой solo, В — живой center --------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
values
  ('00000000-0000-0000-0000-000000000000','a1160000-0000-0000-0000-000000000001','authenticated','authenticated','owner-a-0116@test.kg','','','','','','','',''),
  ('00000000-0000-0000-0000-000000000000','a1160000-0000-0000-0000-000000000002','authenticated','authenticated','owner-b-0116@test.kg','','','','','','','',''),
  ('00000000-0000-0000-0000-000000000000','a1160000-0000-0000-0000-000000000003','authenticated','authenticated','owner-c-0116@test.kg','','','','','','','','');

insert into public.centers (id, name, slug) values
  ('a1160000-0000-0000-0000-0000000000c1','Центр 0116 А','centr-0116-a');
insert into public.centers (id, name, slug, plan, subscription_until) values
  ('a1160000-0000-0000-0000-0000000000c2','Центр 0116 Б','centr-0116-b','solo',   now() + interval '20 days'),
  ('a1160000-0000-0000-0000-0000000000c3','Центр 0116 В','centr-0116-c','center', now() + interval '20 days');

insert into public.memberships (user_id, center_id, role) values
  ('a1160000-0000-0000-0000-000000000001','a1160000-0000-0000-0000-0000000000c1','owner'),
  ('a1160000-0000-0000-0000-000000000002','a1160000-0000-0000-0000-0000000000c2','owner'),
  ('a1160000-0000-0000-0000-000000000003','a1160000-0000-0000-0000-0000000000c3','owner');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;


-- 2. Заявка: публичный тариф, продление скрытого (Р3) -----------------------------------------------------

select public.tests_claims('a1160000-0000-0000-0000-000000000001', 'a1160000-0000-0000-0000-0000000000c1');
set local role authenticated;
select throws_ok(
  $q$ select public.submit_platform_payment('studio', 1, 'mbank', null) $q$,
  '22023', null,
  'Trial не выбирает скрытый studio');
select throws_ok(
  $q$ select public.submit_platform_payment('trial', 1, 'mbank', null) $q$,
  '22023', null,
  'Trial не оплачивается');
select lives_ok(
  $q$ select public.submit_platform_payment('base', 12, 'mbank', null) $q$,
  'Trial выбирает Базовый');
reset role;

select public.tests_claims('a1160000-0000-0000-0000-000000000002', 'a1160000-0000-0000-0000-0000000000c2');
set local role authenticated;
select throws_ok(
  $q$ select public.submit_platform_payment('studio', 1, 'mbank', null) $q$,
  '22023', null,
  'Центр на solo не выбирает чужой скрытый studio');
select lives_ok(
  $q$ select public.submit_platform_payment('solo', 6, 'mbank', null) $q$,
  'Центр на solo продлевает свой solo по старой цене');
reset role;

select public.tests_claims('a1160000-0000-0000-0000-000000000003', 'a1160000-0000-0000-0000-0000000000c3');
set local role authenticated;
select lives_ok(
  $q$ select public.submit_platform_payment('pro', 1, 'cash', null) $q$,
  'Центр на скрытом center переходит на публичный pro');
reset role;
select public.tests_claims(null, null);

select is(
  (select claimed_plan || ':' || claimed_amount_tiyin from public.platform_payments where center_id = 'a1160000-0000-0000-0000-0000000000c1'),
  'base:1350000', 'Базовый × 12 — 150 000 × 12 × 0,75 = 1 350 000');
select is(
  (select claimed_plan || ':' || claimed_amount_tiyin from public.platform_payments where center_id = 'a1160000-0000-0000-0000-0000000000c2'),
  'solo:534600', 'Solo × 6 — старая цена 990, минус 10 %');
select is(
  (select claimed_plan || ':' || claimed_amount_tiyin from public.platform_payments where center_id = 'a1160000-0000-0000-0000-0000000000c3'),
  'pro:390000', 'Pro × 1 — полная цена');
select is(
  (select (e.payload ->> 'amount_tiyin')::int from public.events e
    where e.type = 'platform.payment_submitted' and e.center_id = 'a1160000-0000-0000-0000-0000000000c1'),
  1350000, 'Событие несёт ту же сумму, что заявка');


-- 3. Права ------------------------------------------------------------------------------------------------

select ok(
  not has_function_privilege('anon', 'public.platform_prepay_discount_pct(integer)', 'execute')
  and not has_function_privilege('authenticated', 'public.platform_prepay_discount_pct(integer)', 'execute')
  and not has_function_privilege('service_role', 'public.platform_prepay_discount_pct(integer)', 'execute')
  and has_function_privilege('authenticated', 'public.submit_platform_payment(text, integer, text, text)', 'execute')
  and not has_function_privilege('anon', 'public.submit_platform_payment(text, integer, text, text)', 'execute'),
  'Хелпер скидки закрыт, заявка — только authenticated');

select * from finish();
rollback;
