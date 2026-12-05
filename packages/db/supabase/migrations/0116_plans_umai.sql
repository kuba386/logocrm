-- =============================================================================
-- 0116_plans_umai.sql — тарифы по функциям, скидка за год 25 %
--
-- Решение владельца платформы (5.12.2026): тарифы по образцу Umai CRM —
-- различаются функциями, а не числом сотрудников; плата за центр.
-- Базовый 1 500 / Расширенный 3 900 / AI 7 900 сом в месяц, сеть — по
-- договорённости. За 6 месяцев — минус 10 %, за год — минус 25 % (было 20).
--
-- Ревью плана — architect (10 находок), что из них следует:
--
--   Р1. Новые коды base/pro/ai, старые solo/studio/center скрыты
--       (is_public = false), цены и лимиты у них НЕ меняются: центры на
--       старых тарифах работают как работали и продлевают свой тариф по
--       старой цене (Р3). Платформа назначает любой код
--       (extend_subscription 0096, platform_grant_subscription 0099
--       принимают любой не-trial). Код 'ai' был литералом check в 0001,
--       снятым в 0049; центров с ним нет (FK centers.plan → plans.code).
--
--   Р2. Лимиты новых тарифов: специалисты без ограничений (-1), учеников
--       до 300 на всех трёх; тарифы различает ИИ: Базовый — без ИИ (0
--       протоколов, 0 вопросов — квоты 0053/0064 отказывают на нуле
--       штатно), Расширенный — 50/200, AI — 1000/2000. Гейта остальных
--       функций (бот, витрина записи, воронка) по тарифу здесь нет —
--       отдельным этапом (Backlog).
--
--   Р3. submit_platform_payment (последнее определение 0099) — тело
--       перенесено посимвольно, изменена только проверка тарифа: скрытый
--       тариф можно выбрать, только если это текущий тариф центра.
--       centers.plan меняет только платформа (centers_protect_plan) — гонки
--       нет. Trial отсекается отдельно, как раньше.
--
--   Р4. Скидка за предоплату: от 12 месяцев — 25 %. Сигнатура
--       platform_payment_amount не меняется (две перегрузки сделали бы
--       вызов с двумя аргументами неоднозначным — ревью, находка 3).
--       Открытые заявки не пересчитываются — сумма снимок (0084 Р5).
--
--   Р5. Скидки филиала (−10 % второму центру владельца) в базе НЕТ.
--       Ревью: основание «общий owner в memberships» подделывается выдачей
--       роли owner постороннему — то есть скидка покупается доступом к
--       данным детей; «платный» по centers.plan истинно и для истёкшего и
--       подаренного срока; скидка не видна в заявке, и /admin её «исправит».
--       Правильная схема — связь филиала, которую ставит только платформа
--       (как plan), процент скидки в заявке и проверка основания в
--       platform_payment_preview. До неё скидку филиала платформа даёт
--       вручную суммой подтверждения (extend_subscription принимает сумму
--       администратора) — Backlog.
--
--   Р6. Сеть (Enterprise) — пока без своего кода: 'center' остаётся старым
--       тарифом прежних клиентов, его строку под сеть не правим (ревью,
--       находка 8). Код сети заводится вместе с первым клиентом-сетью и
--       его условиями.
--
--   Р7. Trial не трогаем (5 специалистов, 200 учеников, ИИ 200/300) —
--       вопрос владельцу, записан в отчёт.
-- =============================================================================


-- 1. Тарифы (Р1, Р2) ----------------------------------------------------------------------------------------

insert into public.plans (code, name, price_tiyin, limits, sort, is_public) values
  ('base', 'Базовый',     150000, '{"teachers": -1, "students": 300, "ai_notes_month": 0,    "ai_questions_month": 0}'::jsonb,    40, true),
  ('pro',  'Расширенный', 390000, '{"teachers": -1, "students": 300, "ai_notes_month": 50,   "ai_questions_month": 200}'::jsonb,  50, true),
  ('ai',   'AI',          790000, '{"teachers": -1, "students": 300, "ai_notes_month": 1000, "ai_questions_month": 2000}'::jsonb, 60, true)
on conflict (code) do nothing;

update public.plans
   set is_public = false
 where code in ('solo', 'studio', 'center');


-- 2. Скидка за предоплату (Р4) ------------------------------------------------------------------------------

create or replace function public.platform_prepay_discount_pct(p_months integer)
  returns integer
  language sql
  immutable
  strict
  set search_path = ''
as $$
  select case when p_months >= 12 then 25 when p_months >= 6 then 10 else 0 end;
$$;

comment on function public.platform_prepay_discount_pct(integer) is
  'Скидка за предоплату тарифа платформы, % (0084, 0116): от 6 месяцев — 10, от 12 — 25. TS-зеркало — prepayDiscountPercent (packages/core).';

revoke all on function public.platform_prepay_discount_pct(integer) from public, anon, authenticated, service_role;


-- 3. submit_platform_payment (0099) — скрытый тариф только для продления (Р3) -----------------------------
-- Тело 0099 перенесено посимвольно, изменена только проверка тарифа.
create or replace function public.submit_platform_payment(
  p_plan   text,
  p_months integer,
  p_source text,
  p_note   text default null
)
  returns uuid
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
  v_role   text := coalesce(public.my_role(), '');
  v_plan   public.plans;
  v_amount integer;
  v_id     uuid;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if v_role not in ('owner', 'admin') then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  if public.center_write_state(v_center) = 'deleted' then
    if public.center_deleted_by_platform(v_center) then
      raise exception 'Центр удалён администратором платформы — оплата недоступна. Вопросы: 0707 001 107'
        using errcode = 'PT402';
    end if;
    raise exception 'Центр помечен на удаление — оплата недоступна. Отмените удаление в настройках тарифа'
      using errcode = 'PT402';
  end if;

  -- 0116 Р3: скрытый тариф (solo/studio/center) — только продление своего.
  select * into v_plan from public.plans where code = p_plan;
  if not found or v_plan.code = 'trial'
     or (not v_plan.is_public
         and v_plan.code is distinct from (select c.plan from public.centers c where c.id = v_center)) then
    raise exception 'Выберите платный тариф' using errcode = '22023';
  end if;
  if p_months is null or p_months < 1 or p_months > 24 then
    raise exception 'Срок оплаты — от 1 до 24 месяцев' using errcode = '22023';
  end if;
  if p_source not in ('mbank', 'elcart', 'cash', 'other') then
    raise exception 'Укажите способ оплаты' using errcode = '22023';
  end if;

  -- Р11: сумма — снимок прайса, посчитанный здесь, а не в браузере;
  -- со скидкой за предоплату (0084).
  v_amount := public.platform_payment_amount(v_plan.price_tiyin, p_months);

  insert into public.platform_payments (center_id, claimed_plan, claimed_months, claimed_amount_tiyin, source, note, submitted_by)
  values (v_center, v_plan.code, p_months, v_amount, p_source, nullif(trim(coalesce(p_note, '')), ''), auth.uid())
  returning id into v_id;

  perform public.emit_event(
    'platform.payment_submitted',
    jsonb_build_object(
      'center_id',    v_center,
      'payment_id',   v_id,
      'plan',         v_plan.code,
      'months',       p_months,
      'amount_tiyin', v_amount,
      'source',       p_source
    ),
    v_center
  );

  return v_id;
end;
$$;
comment on function public.submit_platform_payment(text, integer, text, text) is
  'Заявка «я оплатил» от owner/admin центра (0051). Сумма = цена тарифа × месяцы из plans со скидкой за предоплату (platform_payment_amount, 0084; Р11 0051). Работает и в режиме только чтения: platform_payments в списке исключений guard. Вторая открытая заявка — 23505 platform_payments_one_open_per_center. Удалённый центр — PT402, платить некуда (0056 Р14); текст по тому, кто удалил (0099). Скрытый тариф — только продление текущего тарифа центра (0116 Р3).';
revoke all on function public.submit_platform_payment(text, integer, text, text) from public, anon, service_role;
grant execute on function public.submit_platform_payment(text, integer, text, text) to authenticated;
