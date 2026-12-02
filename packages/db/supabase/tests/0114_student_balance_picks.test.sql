-- pgTAP: student_balance — абонемент ребёнка одним проходом (0114).
--
-- Постоянный забор: для каждой роли вью построчно равна старому вычислению
-- через student_balance_pick (0015) — правило выбора и видимость не
-- разъедутся. Плюс прямой вызов student_balance_picks() не открывает чужого
-- и гранты по конвенции. reset role не сбрасывает claims — tests_claims явно.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select plan(17);


-- 1. Фикстура -------------------------------------------------------------------------------------

insert into auth.users (
  instance_id, id, aud, role, email,
  confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current,
  phone_change, phone_change_token, reauthentication_token
)
select '00000000-0000-0000-0000-000000000000', ('01140000-0000-0000-0000-0000000000a' || n)::uuid,
       'authenticated', 'authenticated', 'u' || n || '-0114@test.kg', '', '', '', '', '', '', '', ''
  from generate_series(1, 7) n;

insert into public.centers (id, name, slug, settings) values
  ('01140000-0000-0000-0000-0000000000c1', 'Центр 0114', 'centr-0114', '{"timezone":"Asia/Bishkek"}'::jsonb),
  ('01140000-0000-0000-0000-0000000000c2', 'Чужой 0114', 'chuzhoy-0114', '{"timezone":"Asia/Bishkek"}'::jsonb);
insert into public.teachers (id, center_id, full_name) values
  ('01140000-0000-0000-0000-0000000000b1', '01140000-0000-0000-0000-0000000000c1', 'Специалист 0114');
insert into public.payers (id, center_id, full_name, phone) values
  ('01140000-0000-0000-0000-0000000000d1', '01140000-0000-0000-0000-0000000000c1', 'Мама 0114', '+996700011401'),
  ('01140000-0000-0000-0000-0000000000d2', '01140000-0000-0000-0000-0000000000c1', 'Папа 0114', '+996700011402'),
  ('01140000-0000-0000-0000-0000000000d9', '01140000-0000-0000-0000-0000000000c2', 'Чужой 0114', '+996700011409');

-- e01 — ребёнок родителя a3; e02…e07 — у второго плательщика; e09 — чужой центр.
insert into public.students (id, center_id, full_name, payer_id, deleted_at) values
  ('01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000c1', 'Аня 0114',  '01140000-0000-0000-0000-0000000000d1', null),
  ('01140000-0000-0000-0000-000000000e02', '01140000-0000-0000-0000-0000000000c1', 'Боря 0114', '01140000-0000-0000-0000-0000000000d2', null),
  ('01140000-0000-0000-0000-000000000e03', '01140000-0000-0000-0000-0000000000c1', 'Вера 0114', '01140000-0000-0000-0000-0000000000d2', null),
  ('01140000-0000-0000-0000-000000000e04', '01140000-0000-0000-0000-0000000000c1', 'Гена 0114', '01140000-0000-0000-0000-0000000000d2', null),
  ('01140000-0000-0000-0000-000000000e05', '01140000-0000-0000-0000-0000000000c1', 'Дина 0114', '01140000-0000-0000-0000-0000000000d2', null),
  ('01140000-0000-0000-0000-000000000e06', '01140000-0000-0000-0000-0000000000c1', 'Ерик 0114', '01140000-0000-0000-0000-0000000000d2', null),
  ('01140000-0000-0000-0000-000000000e07', '01140000-0000-0000-0000-0000000000c1', 'Жора 0114', '01140000-0000-0000-0000-0000000000d2', now()),
  ('01140000-0000-0000-0000-000000000e09', '01140000-0000-0000-0000-0000000000c2', 'Чужой 0114', '01140000-0000-0000-0000-0000000000d9', null);

-- 1 owner · 2 admin · 3 parent (e01) · 4 registrar · 5 finance · 6 teacher · 7 owner чужого центра.
insert into public.memberships (user_id, center_id, role, teacher_id, payer_id) values
  ('01140000-0000-0000-0000-0000000000a1', '01140000-0000-0000-0000-0000000000c1', 'owner',     null, null),
  ('01140000-0000-0000-0000-0000000000a2', '01140000-0000-0000-0000-0000000000c1', 'admin',     null, null),
  ('01140000-0000-0000-0000-0000000000a3', '01140000-0000-0000-0000-0000000000c1', 'parent',    null, '01140000-0000-0000-0000-0000000000d1'),
  ('01140000-0000-0000-0000-0000000000a4', '01140000-0000-0000-0000-0000000000c1', 'registrar', null, null),
  ('01140000-0000-0000-0000-0000000000a5', '01140000-0000-0000-0000-0000000000c1', 'finance',   null, null),
  ('01140000-0000-0000-0000-0000000000a6', '01140000-0000-0000-0000-0000000000c1', 'teacher',   '01140000-0000-0000-0000-0000000000b1', null),
  ('01140000-0000-0000-0000-0000000000a7', '01140000-0000-0000-0000-0000000000c2', 'owner',     null, null);

-- e01: два active (+30 раньше +60), frozen, отменённый, удалённый — побеждает active +30.
-- e02: exhausted с ранним сроком против active с поздним — побеждает exhausted.
-- e03: только истёкший — абонемента нет. e04: безлимит — абонемент есть, остаток NULL.
-- e05: два active с одним сроком — по created_at. e06: только frozen (открытая заморозка).
-- e07: архивный ученик — строки нет. e09: чужой центр.
insert into public.subscriptions (id, center_id, student_id, payer_id, lessons_total, lessons_used, price_tiyin, lesson_price_tiyin,
                                  starts_at, ends_at, status, deleted_at, created_at) values
  ('01140000-0000-0000-0000-0000000055a1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000d1', 8, 2, 400000, 50000, current_date - 10, current_date + 30, 'active', null, now() - interval '5 days'),
  ('01140000-0000-0000-0000-0000000055a2', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000d1', 8, 0, 400000, 50000, current_date - 5,  current_date + 60, 'active', null, now() - interval '4 days'),
  ('01140000-0000-0000-0000-0000000055a3', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000d1', 8, 0, 400000, 50000, current_date - 5,  current_date + 10, 'active', null, now() - interval '3 days'),
  ('01140000-0000-0000-0000-0000000055a4', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000d1', 8, 0, 400000, 50000, current_date - 5,  current_date + 5,  'cancelled', null, now() - interval '2 days'),
  ('01140000-0000-0000-0000-0000000055a5', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e01', '01140000-0000-0000-0000-0000000000d1', 8, 0, 400000, 50000, current_date - 5,  current_date + 3,  'active', now(), now() - interval '1 day'),
  ('01140000-0000-0000-0000-0000000055b1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e02', '01140000-0000-0000-0000-0000000000d2', 8, 8, 400000, 50000, current_date - 20, current_date + 5,  'active', null, now() - interval '5 days'),
  ('01140000-0000-0000-0000-0000000055b2', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e02', '01140000-0000-0000-0000-0000000000d2', 8, 0, 400000, 50000, current_date - 2,  current_date + 40, 'active', null, now() - interval '4 days'),
  ('01140000-0000-0000-0000-0000000055c1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e03', '01140000-0000-0000-0000-0000000000d2', 8, 3, 400000, 50000, current_date - 60, current_date - 10, 'active', null, now() - interval '60 days'),
  ('01140000-0000-0000-0000-0000000055d1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e04', '01140000-0000-0000-0000-0000000000d2', null, 4, 400000, 0, current_date - 5, current_date + 20, 'active', null, now() - interval '5 days'),
  ('01140000-0000-0000-0000-0000000055e1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e05', '01140000-0000-0000-0000-0000000000d2', 8, 1, 400000, 50000, current_date - 5,  current_date + 25, 'active', null, now() - interval '2 days'),
  ('01140000-0000-0000-0000-0000000055e2', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e05', '01140000-0000-0000-0000-0000000000d2', 8, 0, 400000, 50000, current_date - 5,  current_date + 25, 'active', null, now() - interval '3 days'),
  ('01140000-0000-0000-0000-0000000055f1', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e06', '01140000-0000-0000-0000-0000000000d2', 8, 1, 400000, 50000, current_date - 30, current_date + 2,  'active', null, now() - interval '30 days'),
  ('01140000-0000-0000-0000-000000005571', '01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-000000000e07', '01140000-0000-0000-0000-0000000000d2', 8, 0, 400000, 50000, current_date - 5,  current_date + 30, 'active', null, now() - interval '5 days'),
  ('01140000-0000-0000-0000-000000005579', '01140000-0000-0000-0000-0000000000c2', '01140000-0000-0000-0000-000000000e09', '01140000-0000-0000-0000-0000000000d9', 8, 0, 400000, 50000, current_date - 5,  current_date + 30, 'active', null, now() - interval '5 days');

-- Заморозки: e01 — третий абонемент на ближайшую неделю; e06 — открытая.
insert into public.subscription_freezes (center_id, subscription_id, period) values
  ('01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-0000000055a3', daterange(current_date - 1, current_date + 7, '[)')),
  ('01140000-0000-0000-0000-0000000000c1', '01140000-0000-0000-0000-0000000055f1', daterange(current_date - 1, null, '[)'));

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
      'app_metadata', json_build_object('center_id', p_center))::text, true);
end;
$$;

-- Старое вычисление (0087 до 0114) и новая вью — одинаковые колонки.
create or replace function public.t0114_old()
  returns table (student_id uuid, subscription_id uuid, lessons_left integer, ends_at date, state text)
  language sql stable as $$
  select s.id, b.subscription_id, public.subscription_lessons_left(b.subscription_id), b.ends_at, b.state
    from public.students_brief() s
    left join lateral public.student_balance_pick(s.id) b on true;
$$;
create or replace function public.t0114_new()
  returns table (student_id uuid, subscription_id uuid, lessons_left integer, ends_at date, state text)
  language sql stable as $$
  select b.student_id, b.active_subscription_id, b.lessons_left, b.ends_at, b.state
    from public.student_balance b;
$$;
grant execute on function public.t0114_old(), public.t0114_new() to authenticated;


-- 2. Гранты (Р1) -----------------------------------------------------------------------------------

select ok(not has_function_privilege('anon', 'public.student_balance_picks()', 'EXECUTE')
          and not has_function_privilege('service_role', 'public.student_balance_picks()', 'EXECUTE')
          and has_function_privilege('authenticated', 'public.student_balance_picks()', 'EXECUTE'),
  'student_balance_picks: anon и service_role — нет, authenticated — да');


-- 3. Забор: вью = старое вычисление по ролям (Р1, Р2, Р5) -------------------------------------------

select public.tests_claims('01140000-0000-0000-0000-0000000000a1', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'owner: вью = старое вычисление');
select is((select subscription_id from public.t0114_new() where student_id = '01140000-0000-0000-0000-000000000e01'),
  '01140000-0000-0000-0000-0000000055a1'::uuid, 'e01: active с ближним сроком, а не frozen и не отменённый');
select is((select state from public.t0114_new() where student_id = '01140000-0000-0000-0000-000000000e02'),
  'exhausted', 'e02: исчерпанный с ранним сроком раньше active с поздним');
select ok((select subscription_id is null and lessons_left is null from public.t0114_new()
            where student_id = '01140000-0000-0000-0000-000000000e03'), 'e03: только истёкший — абонемента нет');
select ok((select subscription_id is not null and lessons_left is null from public.t0114_new()
            where student_id = '01140000-0000-0000-0000-000000000e04'), 'e04: безлимит — абонемент есть, остаток NULL');
select is((select state from public.t0114_new() where student_id = '01140000-0000-0000-0000-000000000e06'),
  'frozen', 'e06: только замороженный — frozen');
select is((select count(*)::int from public.t0114_new() where student_id = '01140000-0000-0000-0000-000000000e07'),
  0, 'e07: архивный ученик — строки нет');
reset role;

select public.tests_claims('01140000-0000-0000-0000-0000000000a2', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'admin: вью = старое вычисление');
reset role;

select public.tests_claims('01140000-0000-0000-0000-0000000000a4', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'registrar: вью = старое вычисление');
reset role;

select public.tests_claims('01140000-0000-0000-0000-0000000000a5', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'finance: вью = старое вычисление');
reset role;

select public.tests_claims('01140000-0000-0000-0000-0000000000a3', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'parent: вью = старое вычисление');
select is((select array_agg(student_id) from public.student_balance_picks()),
  array['01140000-0000-0000-0000-000000000e01'::uuid], 'parent: прямой вызов — только свой ребёнок');
reset role;


-- 4. Прямой вызов не открывает чужого (Р1) ---------------------------------------------------------

select public.tests_claims('01140000-0000-0000-0000-0000000000a6', '01140000-0000-0000-0000-0000000000c1');
set local role authenticated;
select is((select count(*)::int from public.student_balance_picks()) + (select count(*)::int from public.student_balance),
  0, 'teacher: ни прямого вызова, ни вью');
reset role;

select public.tests_claims('01140000-0000-0000-0000-0000000000a7', '01140000-0000-0000-0000-0000000000c2');
set local role authenticated;
select is((select array_agg(student_id) from public.student_balance_picks()),
  array['01140000-0000-0000-0000-000000000e09'::uuid], 'owner чужого центра: только свой центр');
select set_eq('select * from public.t0114_new()', 'select * from public.t0114_old()', 'owner чужого центра: вью = старое вычисление');
reset role;

select public.tests_claims(null, null);
set local role authenticated;
select is((select count(*)::int from public.student_balance_picks()), 0, 'Без сессии — пусто');
reset role;
select public.tests_claims('01140000-0000-0000-0000-0000000000a1', '01140000-0000-0000-0000-0000000000c1');

select * from finish();
rollback;
