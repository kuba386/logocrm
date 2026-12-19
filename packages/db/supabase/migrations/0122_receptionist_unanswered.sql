-- =============================================================================
-- 0122_receptionist_unanswered.sql — этап 22, доработка 19.12.2026:
-- «чат без ответа 15 минут» стойке и расход ИИ-администратора на экране тарифа
--
-- Два пункта, оставшихся после 0119 (reports/stage-22.md): уведомление
-- стойке из Plan п.4 (А-6, А-13) и вид расхода «бот» в center_limits (А-17).
--
-- Решения (ревью архитектора плана: 0 блокеров, 2 серьёзных, 10 замечаний —
-- учтены):
--   Р1. Ожидание — сообщения родителя после последнего ответа в чате.
--       Ответ — сообщение сотрудника (доставленное или нет: сотрудник
--       ответил, а заблокировал ли родитель бота — не вопрос стойки) или
--       сообщение бота, которое не было передачей: intent передачи
--       (complaint, human_handoff, reschedule_request, cancellation_request)
--       и любой ответ бота перед передачей ботом (handoff_reason <> 'staff'
--       и handed_off_at не раньше ответа) ответом не считаются. Так «бот
--       ответил, потом сотрудник сам взял разговор» — не ожидание, а «бот
--       сказал "передал", сотрудник взял в ту же секунду» — ожидание
--       (ревью п.3).
--   Р2. Отсчёт — от ПЕРВОГО сообщения ожидания F, не от последнего: родитель,
--       пишущий «алло?» каждые 10 минут, иначе не дождался бы уведомления
--       никогда (ревью п.1). Порог — 15 минут от greatest(F, handed_off_at):
--       сотрудник, взявший разговор с ожиданием, получает свои 15 минут, а
--       передача ботом не дублирует receptionist.handoff тем же моментом
--       (ревью п.4). Сообщения ожидания — не старше суток.
--   Р3. Одно уведомление на ожидание: первичный ключ отметки — F. Повтор
--       прогона, два прогона сразу, новые «алло?» в том же ожидании —
--       без второго события. Ожидание дольше суток сдвигает F на
--       следующее сообщение — не чаще одного напоминания в сутки.
--   Р4. Местный час центра — с 8:00 до 20:59: ночное ожидание стойка видит
--       в 8 утра. Центр только для чтения и удалённый — без уведомления:
--       ответить из CRM он не может (center_writable). То же перепроверяет
--       доставка.
--   Р5. Отметка receptionist_unanswered_sent — как lesson_reminders_sent:
--       пишет только воркер без сессии, грантов и политик нет, вне экспорта,
--       в readonly_guard_exempt_tables (гард пропускает запись без сессии,
--       рубеж — center_writable в отборе, ревью п.8). Составные FK на чат и
--       на сообщение того же чата и центра, оба on delete cascade (ревью п.7).
--   Р6. Запуск — receptionist_unanswered() из бота раз в минуту (свой таймер,
--       не цикл доставки ответов сотрудников). Не notification_schedules:
--       тот идёт раз в час из n8n, 15 минут стали бы 75.
--   Р7. event_messages — тело 0121, единственная правка: тип
--       receptionist.unanswered в ветке ИИ-администратора и для него
--       перепроверка на доставке (чат всё ещё у сотрудника, центр пишущий,
--       ответа после F нет).
--   Р8. center_limits — тело 0064 + usage.ai_receptionist_month (тот же
--       счётчик, что у шлюза receptionist_begin, без резерва) и действующие
--       лимиты ИИ через plan_limit: подарок модуля (0117, 0119) больше не
--       показывается нулём. Тариф без ключа лимита — явный 0, не исключение
--       и не «без ограничения» (ревью п.2).
-- =============================================================================


-- 1. Отметка «стойке напомнили» (Р3, Р5) -------------------------------------------------------------

alter table public.receptionist_messages
  drop constraint if exists receptionist_messages_id_chat_center_key;
alter table public.receptionist_messages
  add constraint receptionist_messages_id_chat_center_key unique (id, receptionist_chat_id, center_id);

create table if not exists public.receptionist_unanswered_sent (
  message_id           uuid primary key,
  center_id            uuid not null,
  receptionist_chat_id uuid not null,
  sent_at              timestamptz not null default now(),
  constraint receptionist_unanswered_sent_chat_fk foreign key (receptionist_chat_id, center_id)
    references public.receptionist_chats (id, center_id) on delete cascade,
  constraint receptionist_unanswered_sent_message_fk foreign key (message_id, receptionist_chat_id, center_id)
    references public.receptionist_messages (id, receptionist_chat_id, center_id) on delete cascade
);
comment on table public.receptionist_unanswered_sent is
  'Стойке напомнили, что родитель ждёт ответа в ИИ-чате 15 минут (0122 Р3). message_id — первое сообщение ожидания; первичный ключ — инвариант «одно напоминание на ожидание». Пишет только receptionist_unanswered_at(), грантов и политик нет, вне экспорта.';
create index if not exists receptionist_unanswered_sent_chat_idx
  on public.receptionist_unanswered_sent (receptionist_chat_id, center_id);

alter table public.receptionist_unanswered_sent enable row level security;
revoke all on table public.receptionist_unanswered_sent from public, anon, authenticated, service_role;


-- 2. Событие стойке --------------------------------------------------------------------------------------

insert into public.notification_event_types (event_type, description, audience, subject_required, channels, mandatory) values
  ('receptionist.unanswered', 'Родитель ждёт ответа сотрудника в ИИ-чате больше 15 минут', 'center', false, array['telegram', 'whatsapp_link'], false)
on conflict (event_type) do nothing;

insert into public.message_templates (center_id, event_type, channel, text) values
  (null, 'receptionist.unanswered', 'telegram',
   'Родитель ждёт ответа в чате с ИИ-администратором больше 15 минут. Откройте «Заявки → Чаты ИИ» в CRM.'),
  (null, 'receptionist.unanswered', 'whatsapp_link',
   'Родитель ждёт ответа в чате с ИИ-администратором больше 15 минут. Откройте «Заявки → Чаты ИИ» в CRM.');


-- 3. Отбор ожиданий (Р1–Р4) --------------------------------------------------------------------------------

-- Интенты, с которыми бот передаёт разговор человеку (apps/tg-bot/src/receptionist.ts).
create or replace function public.receptionist_handoff_intents()
  returns text[]
  language sql
  immutable
  set search_path = ''
as $$
  select array['complaint', 'human_handoff', 'reschedule_request', 'cancellation_request']
$$;
revoke all on function public.receptionist_handoff_intents() from public, anon, authenticated, service_role;

create or replace function public.receptionist_unanswered_at(p_now timestamptz)
  returns integer
  language plpgsql
  set search_path = ''
as $$
declare
  v_n integer := 0;
  r   record;
  v_id uuid;
begin
  for r in
    with chats as (
      select c.id, c.center_id, c.handed_off_at, c.handoff_reason
        from public.receptionist_chats c
       where c.state = 'handed_off'
         and c.deleted_at is null
         and public.center_writable(c.center_id)
         and extract(hour from p_now at time zone public.center_timezone(c.center_id)) between 8 and 20
    ), waits as (
      select ch.id, ch.center_id, ch.handed_off_at,
             (select f.id
                from public.receptionist_messages f
               where f.receptionist_chat_id = ch.id and f.center_id = ch.center_id
                 and f.role = 'parent'
                 and f.created_at >= p_now - interval '24 hours'
                 and f.created_at <= p_now
                 and not exists (
                   select 1 from public.receptionist_messages a
                    where a.receptionist_chat_id = ch.id and a.center_id = ch.center_id
                      and a.created_at > f.created_at
                      and (a.role = 'staff'
                           or (a.role = 'bot'
                               and coalesce(a.intent, '') <> all (public.receptionist_handoff_intents())
                               and not (ch.handoff_reason <> 'staff' and ch.handed_off_at >= a.created_at))))
               order by f.created_at, f.id
               limit 1) as first_id
        from chats ch
    )
    select w.id as chat_id, w.center_id, m.id as message_id
      from waits w
      join public.receptionist_messages m on m.id = w.first_id
     where greatest(m.created_at, w.handed_off_at) <= p_now - interval '15 minutes'
  loop
    insert into public.receptionist_unanswered_sent (message_id, center_id, receptionist_chat_id)
    values (r.message_id, r.center_id, r.chat_id)
    on conflict (message_id) do nothing
    returning message_id into v_id;
    if v_id is not null then
      perform public.emit_event_unchecked('receptionist.unanswered',
        jsonb_build_object('center_id', r.center_id, 'receptionist_chat_id', r.chat_id, 'message_id', r.message_id),
        r.center_id);
      v_n := v_n + 1;
      v_id := null;
    end if;
  end loop;
  return v_n;
end;
$$;

comment on function public.receptionist_unanswered_at(timestamptz) is
  'Напоминание стойке «родитель ждёт ответа 15 минут» (0122 Р1–Р4): чаты handed_off пишущих центров, местный час 8–20, первое сообщение ожидания не старше суток. Одно событие на ожидание (receptionist_unanswered_sent). Внутренняя: SECURITY INVOKER, грантов нет ни у кого.';
revoke all on function public.receptionist_unanswered_at(timestamptz)
  from public, anon, authenticated, service_role, bot_worker;

create or replace function public.receptionist_unanswered()
  returns integer
  language plpgsql
  security definer
  set search_path = ''
as $$
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  return public.receptionist_unanswered_at(now());
end;
$$;

comment on function public.receptionist_unanswered() is
  'Запуск напоминаний «родитель ждёт ответа» (0122 Р6): бот раз в минуту, только bot_worker без сессии.';
revoke all on function public.receptionist_unanswered() from public, anon, authenticated, service_role;
grant execute on function public.receptionist_unanswered() to bot_worker;


-- 4. Расход бота (Р8) ----------------------------------------------------------------------------------

create or replace function public.center_ai_receptionist_used(p_center_id uuid)
  returns integer
  language sql
  stable
  security definer
  set search_path = ''
as $$
  -- Тот же счётчик, что у шлюза receptionist_begin (0119), без резерва
  -- running: ход, дошедший до модели, — done; ответ правилами — rule.
  select count(*)::integer
    from public.receptionist_turns t
   where t.center_id = p_center_id
     and t.status = 'done'
     and t.created_at >= public.center_month_start(p_center_id)
$$;
revoke all on function public.center_ai_receptionist_used(uuid) from public, anon, authenticated, service_role;

create or replace function public.center_limits()
  returns jsonb
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
  v_role   text := coalesce(public.my_role(), '');
  v_c      public.centers;
  v_p      public.plans;
  v_tz     text;
  v_today  date;
  v_until  timestamptz;
  v_limits jsonb;
  v_key    text;
  v_value  integer;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if v_role = 'parent' or v_role = '' then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  select * into v_c from public.centers where id = v_center;
  select * into v_p from public.plans where code = v_c.plan;
  if v_p.code is null then
    raise exception 'У центра не задан тариф — обратитесь к администратору платформы' using errcode = '23514';
  end if;

  v_tz    := public.center_timezone(v_center);
  v_today := (now() at time zone v_tz)::date;
  v_until := case when v_c.plan = 'trial' then v_c.trial_ends_at else v_c.subscription_until end;

  -- 0122 Р8: лимиты ИИ — действующие, как у гейтов (plan_limit: подарок
  -- модуля поверх тарифа получает лимит продаваемого тарифа). Ключа нет —
  -- явный 0: пропуск ключа экран прочитал бы как «без ограничения».
  -- plan_limit на отсутствующем ключе отдаёт NULL (jsonb_typeof(NULL) <>
  -- 'number' — не true), на нечисле — 23514; оба случая — 0.
  v_limits := v_p.limits;
  foreach v_key in array array['ai_notes_month', 'ai_questions_month', 'ai_receptionist_month'] loop
    begin
      v_value := coalesce(public.plan_limit(v_center, v_key), 0);
    exception when sqlstate '23514' then
      v_value := 0;
    end;
    v_limits := v_limits || jsonb_build_object(v_key, v_value);
  end loop;

  return jsonb_build_object(
    'plan',        v_p.code,
    'plan_name',   v_p.name,
    'price_tiyin', v_p.price_tiyin,
    'is_trial',    v_c.plan = 'trial',
    'until',       v_until,
    'days_left',   case when v_until is null then null
                        else ((v_until at time zone v_tz)::date - v_today) end,
    'writable',    public.center_writable(v_center),
    'state',       public.center_write_state(v_center),
    'limits',      v_limits,
    'usage', jsonb_build_object(
      'teachers', (select count(*) from public.teachers t where t.center_id = v_center and t.deleted_at is null),
      'students', (select count(*) from public.students s where s.center_id = v_center and s.deleted_at is null and s.status <> 'archived'),
      -- 0053 Р5: тот же счётчик, что у гейта; резерв работ в полёте не показывается.
      'ai_notes_month', public.center_ai_notes_used(v_center),
      -- 0064: тот же счётчик, что у гейта ассистента; резерв не показывается.
      'ai_questions_month', public.center_ai_questions_used(v_center),
      -- 0122 Р8: тот же счётчик, что у шлюза ИИ-администратора; резерв не показывается.
      'ai_receptionist_month', public.center_ai_receptionist_used(v_center)
    ),
    'onboarding', jsonb_build_object(
      'teacher',    exists (select 1 from public.teachers t where t.center_id = v_center and t.deleted_at is null),
      'service',    exists (select 1 from public.services s where s.center_id = v_center and s.deleted_at is null),
      'student',    exists (select 1 from public.students s where s.center_id = v_center and s.deleted_at is null),
      'lesson',     exists (select 1 from public.lessons l where l.center_id = v_center and l.deleted_at is null),
      'attendance', exists (select 1 from public.attendance a where a.center_id = v_center)
    )
  );
end;
$$;

comment on function public.center_limits() is
  'Тариф, лимиты, использование, дни до конца, writable/state (ok/expired/deleted/missing, 0056 Р7) в поясе центра, галочки онбординга — одним запросом для экрана тарифа и баннера (0049 Р9, 0050 Р11, 0053 Р5, 0064 — ai_questions_month, 0122 — ai_receptionist_month и действующие лимиты ИИ через plan_limit). Родителю недоступно.';

revoke execute on function public.center_limits() from public, anon, service_role;
grant  execute on function public.center_limits() to authenticated;


-- 5. event_messages — тело 0121 + напоминание «родитель ждёт ответа» (Р7) ------------------------------

create or replace function public.event_messages(p_event_id bigint)
  returns table (
    recipient_user_id uuid,
    channel           text,
    chat_id           bigint,
    message           text,
    subject_id        uuid,
    action            jsonb
  )
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_event    public.events;
  v_tz       text;
  v_vars     jsonb := '{}'::jsonb;
  v_student  uuid;
  v_payer    uuid;
  v_lesson   record;
  v_homework public.homework;
  v_note     public.lesson_notes;
  v_request  public.lesson_voice_requests;
  v_child    text;
  v_summary  text;
  v_days     integer;
  v_debt_text text;
  v_user     uuid;
  v_ends     date;
  v_starts   timestamptz;
  v_status   text;
  v_day      date;
  v_n        integer;
  v_list     text;
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  select * into v_event from public.events where id = p_event_id;
  if not found then
    raise exception 'Событие не найдено' using errcode = '42704';
  end if;

  v_tz := public.center_timezone(v_event.center_id);

  -- 0053 Р8/Р10: лимит голосовых резюме — заказчику диктовки ({child} только
  -- в telegram, с предлогом внутри) и owner/admin центра (без {child}, без
  -- subject), пока повтор диктовки имеет смысл (0047 Р4). Заказчик-владелец
  -- не получает двух строк.
  if v_event.type = 'ai.quota_exceeded' then
    select * into v_request from public.lesson_voice_requests r
     where r.id = (v_event.payload ->> 'voice_request_id')::uuid
       and r.center_id = v_event.center_id;
    if not found then
      return;
    end if;

    if exists (
      select 1 from public.lesson_notes n
       where n.lesson_id = v_request.lesson_id
         and n.student_id = v_request.student_id
         and n.deleted_at is null
         and (n.status = 'approved'
              or (n.source = 'voice' and n.conduct_key is distinct from v_request.id))
    ) then
      return;
    end if;

    select l.starts_at, l.status, l.deleted_at into v_lesson
      from public.lessons l where l.id = v_request.lesson_id;
    if not found or v_lesson.deleted_at is not null or v_lesson.status = 'cancelled' then
      return;
    end if;

    v_student := v_request.student_id;
    select s.full_name into v_child
      from public.students s
     where s.id = v_student and s.deleted_at is null;
    if v_child is null then
      return;
    end if;

    v_vars := jsonb_build_object(
      'used',  coalesce(v_event.payload ->> 'used', ''),
      'limit', coalesce(v_event.payload ->> 'limit', '')
    );

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text,
               v_vars || jsonb_build_object('child',
                 case when r.channel = 'telegram' then ' по ' || v_child else '' end)),
             v_student,
             null::jsonb
        from public.notification_user_targets(v_event.center_id, v_request.requested_by, v_event.type) r
      union all
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars || jsonb_build_object('child', '')),
             null::uuid,
             null::jsonb
        from public.notification_admin_targets(v_event.center_id, v_event.type) r
       where r.user_id <> v_request.requested_by;
    return;
  end if;

  -- 0052: срок заканчивается / истёк — owner/admin центра. {when} и {until}
  -- считаются на момент доставки в поясе центра (Р6).
  if v_event.type in ('subscription.ending', 'subscription.expired') then
    v_days := ((v_event.payload ->> 'until')::timestamptz at time zone v_tz)::date
              - (now() at time zone v_tz)::date;
    v_vars := jsonb_build_object(
      'what',  case when (v_event.payload ->> 'is_trial')::boolean then 'Пробный период' else 'Подписка' end,
      'until', to_char((v_event.payload ->> 'until')::timestamptz at time zone v_tz, 'DD.MM.YYYY')
    );
    -- {when} есть только у «заканчивается»: у истёкшего срока «сегодня» врало бы.
    if v_event.type = 'subscription.ending' then
      v_vars := v_vars || jsonb_build_object('when', case
                 when v_days <= 0 then 'сегодня'
                 when v_days = 1 then 'завтра'
                 else 'через ' || v_days::text || ' дн.'
               end);
    end if;
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars),
             null::uuid,
             null::jsonb
        from public.notification_admin_targets(v_event.center_id, v_event.type) r;
    return;
  end if;

  -- 0051: заявка на оплату — администраторам платформы, шаблон только
  -- дефолтный (Р10), суммы и пояс — центра-заявителя (Р12).
  if v_event.type = 'platform.payment_submitted' then
    v_vars := jsonb_build_object(
      'center_name', coalesce((select c.name from public.centers c where c.id = v_event.center_id), '—'),
      'plan_name',   coalesce((select p.name from public.plans p where p.code = v_event.payload ->> 'plan'), coalesce(v_event.payload ->> 'plan', '—')),
      'months',      coalesce(v_event.payload ->> 'months', ''),
      'amount',      public.format_som(coalesce((v_event.payload ->> 'amount_tiyin')::bigint, 0)),
      'source',      case v_event.payload ->> 'source'
                       when 'mbank' then 'Mbank' when 'elcart' then 'Elcart'
                       when 'cash' then 'наличные' else 'другое' end,
      'payment_id',  coalesce(v_event.payload ->> 'payment_id', '')
    );
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars),
             null::uuid,
             null::jsonb
        from public.notification_platform_targets(v_event.type) r;
    return;
  end if;

  -- 0051: продление — owner/admin центра; {until} в поясе центра (Р12).
  if v_event.type = 'subscription.extended' then
    v_vars := jsonb_build_object(
      'plan_name', coalesce((select p.name from public.plans p where p.code = v_event.payload ->> 'plan'), coalesce(v_event.payload ->> 'plan', '—')),
      'months',    coalesce(v_event.payload ->> 'months', ''),
      'until',     coalesce(to_char((v_event.payload ->> 'until')::timestamptz at time zone v_tz, 'DD.MM.YYYY'), '—')
    );
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars),
             null::uuid,
             null::jsonb
        from public.notification_admin_targets(v_event.center_id, v_event.type) r;
    return;
  end if;

  -- 0056: заявка на удаление центра — owner/admin (в т.ч. второй владелец,
  -- который её не подавал), без {until}.
  if v_event.type = 'center.deletion_requested' then
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, '{}'::jsonb),
             null::uuid,
             null::jsonb
        from public.notification_admin_targets(v_event.center_id, v_event.type) r;
    return;
  end if;

  -- 0057: заявка с публичной витрины записи — стойке (owner/admin/
  -- registrar, notification_front_desk_targets — не notification_admin_
  -- targets, регистратор реально разбирает очередь). {child}/{teacher}/
  -- {when}/{phone} читаются заново на момент доставки, не из payload —
  -- заявку могли обработать до отправки, а специалиста переименовать.
  -- 0119 Р9: ИИ-администратор передал разговор / родитель написал в разговор,
  -- который ведёт сотрудник — стойке, без текста переписки. Чат читается
  -- заново в центре события; закрытый к доставке — пусто.
  -- 0122 Р7: родитель ждёт ответа 15 минут — та же ветка; на доставке
  -- перепроверка: чат всё ещё у сотрудника, центр пишущий, после первого
  -- сообщения ожидания сотрудник не ответил. Иначе — пусто.
  if v_event.type in ('receptionist.handoff', 'receptionist.parent_message', 'receptionist.unanswered') then
    if not exists (
      select 1 from public.receptionist_chats c
       where c.id = (v_event.payload ->> 'receptionist_chat_id')::uuid
         and c.center_id = v_event.center_id
         and c.state <> 'closed') then
      return;
    end if;
    if v_event.type = 'receptionist.unanswered' and (
         not exists (
           select 1 from public.receptionist_chats c
            where c.id = (v_event.payload ->> 'receptionist_chat_id')::uuid
              and c.center_id = v_event.center_id
              and c.state = 'handed_off')
         or not public.center_writable(v_event.center_id)
         or exists (
           select 1
             from public.receptionist_messages f
             join public.receptionist_messages a
               on a.receptionist_chat_id = f.receptionist_chat_id and a.center_id = f.center_id
            where f.id = (v_event.payload ->> 'message_id')::uuid
              and f.center_id = v_event.center_id
              and a.role = 'staff'
              and a.created_at > f.created_at)) then
      return;
    end if;
    -- 0121: текст причины — из справочника receptionist_handoff_reasons;
    -- новая причина больше не требует перевыпуска event_messages.
    v_vars := jsonb_build_object('why', coalesce(
      (select r.why_text from public.receptionist_handoff_reasons r
        where r.code = v_event.payload ->> 'reason'),
      '— родитель попросил человека'));
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars),
             null::uuid,
             null::jsonb
        from public.notification_front_desk_targets(v_event.center_id, v_event.type) r;
    return;
  end if;

  if v_event.type = 'booking.requested' then
    declare
      v_booking      public.booking_requests;
      v_teacher_name text;
    begin
      -- emit_event открыта authenticated и проверяет только center_id
      -- аргумента — payload не доверенный ключ, откуда читать. Без фильтра
      -- по center_id участник центра X мог бы эмитировать событие с
      -- request_id чужой заявки и получить в свой телеграм имя ребёнка и
      -- телефон родителя центра Y (архитектор, раунд 3, п.3).
      select * into v_booking from public.booking_requests
       where id = (v_event.payload ->> 'request_id')::uuid
         and center_id = v_event.center_id
         and deleted_at is null;
      if not found then
        return;
      end if;

      select t.full_name into v_teacher_name from public.teachers t where t.id = v_booking.teacher_id;

      v_vars := jsonb_build_object(
        'child', v_booking.child_name,
        'teacher', coalesce(v_teacher_name, 'специалист'),
        'when', to_char(v_booking.starts_at at time zone v_tz, 'DD.MM HH24:MI'),
        'phone', v_booking.parent_phone
      );

      return query
        select r.user_id, r.channel, r.chat_id,
               public.render_template(r.template_text, v_vars),
               null::uuid,
               null::jsonb
          from public.notification_front_desk_targets(v_event.center_id, v_event.type) r;
      return;
    end;
  end if;

  -- 0109 Р10: запись в лист ожидания — стойке. Строка читается заново на
  -- момент доставки и только в центре события; дата рождения и комментарий в
  -- текст не идут (там может быть диагноз). Закрытая к доставке — пусто.
  if v_event.type = 'waitlist.created' then
    declare
      v_entry public.waitlist_entries;
    begin
      select * into v_entry from public.waitlist_entries
       where id = (v_event.payload ->> 'entry_id')::uuid
         and center_id = v_event.center_id
         and deleted_at is null
         and status in ('waiting', 'offered');
      if not found then
        return;
      end if;

      v_vars := jsonb_build_object(
        'child',   v_entry.child_name,
        'service', coalesce((select s.name from public.services s
                              where s.id = v_entry.service_id and s.center_id = v_event.center_id), 'услуга'),
        'teacher', coalesce((select t.full_name from public.teachers t
                              where t.id = v_entry.teacher_id and t.center_id = v_event.center_id), 'любой'),
        'phone',   v_entry.parent_phone
      );

      return query
        select r.user_id, r.channel, r.chat_id,
               public.render_template(r.template_text, v_vars),
               null::uuid,
               null::jsonb
          from public.notification_front_desk_targets(v_event.center_id, v_event.type) r;
      return;
    end;
  end if;

  -- 0109 Р10: дайджест листа ожидания — стойке. Числа — снимок планировщика;
  -- сводка за прошедший день после простоя n8n не отправляется.
  if v_event.type = 'waitlist.digest' then
    v_day := (v_event.payload ->> 'day')::date;
    if v_day < (now() at time zone v_tz)::date then
      return;
    end if;
    v_n := coalesce((v_event.payload ->> 'waiting')::integer, 0);

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'waiting',    v_n::text || ' ' || case
                               when v_n % 10 = 1 and v_n % 100 <> 11 then 'ребёнок'
                               when v_n % 10 between 2 and 4 and v_n % 100 not between 12 and 14 then 'ребёнка'
                               else 'детей' end,
               'free_slots', coalesce(v_event.payload ->> 'free_slots', '0')
             )),
             null::uuid,
             null::jsonb
        from public.notification_front_desk_targets(v_event.center_id, v_event.type) r;
    return;
  end if;

  -- 0051 Р9: подписка истекла между диктовкой и обработкой — заказчику
  -- диктовки, если он всё ещё сотрудник (0047 Р2) и повтор диктовки ещё
  -- имеет смысл (0047 Р4, дословно как у lesson.voice_failed — текст просит
  -- записать заново, и просить это при утверждённой заметке нельзя).
  -- {child} только в telegram.
  if v_event.type = 'subscription.voice_blocked' then
    select * into v_request from public.lesson_voice_requests r
     where r.id = (v_event.payload ->> 'voice_request_id')::uuid
       and r.center_id = v_event.center_id;
    if not found then
      return;
    end if;

    if exists (
      select 1 from public.lesson_notes n
       where n.lesson_id = v_request.lesson_id
         and n.student_id = v_request.student_id
         and n.deleted_at is null
         and (n.status = 'approved'
              or (n.source = 'voice' and n.conduct_key is distinct from v_request.id))
    ) then
      return;
    end if;

    select l.starts_at, l.status, l.deleted_at into v_lesson
      from public.lessons l where l.id = v_request.lesson_id;
    if not found or v_lesson.deleted_at is not null or v_lesson.status = 'cancelled' then
      return;
    end if;

    v_student := v_request.student_id;
    select s.full_name into v_child
      from public.students s
     where s.id = v_student and s.deleted_at is null;
    if v_child is null then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text,
               jsonb_build_object('child',
                 case when r.channel = 'telegram' then v_child else '' end)),
             v_student,
             null::jsonb
        from public.notification_user_targets(v_event.center_id, v_request.requested_by, v_event.type) r;
    return;
  end if;

  if v_event.type = 'lesson.reminder' then
    select l.starts_at, l.status, l.deleted_at, coalesce(t.full_name, '—') as teacher
      into v_lesson
      from public.lessons l
      left join public.teachers t on t.id = l.effective_teacher_id
     where l.id = (v_event.payload ->> 'lesson_id')::uuid
       and l.center_id = v_event.center_id;

    -- 0097 п.9: занятие перенесли после напоминания (у нового времени своё
    -- напоминание) или оно уже началось — пусто. starts_at в payload кладёт
    -- lesson_reminders с 0032; событие без него (вставленное руками в тестах
    -- до 0075) сверяется только по началу.
    if not found or v_lesson.deleted_at is not null or v_lesson.status <> 'planned'
       or (v_event.payload ? 'starts_at'
           and v_lesson.starts_at is distinct from (v_event.payload ->> 'starts_at')::timestamptz)
       or v_lesson.starts_at <= now() then
      return;
    end if;

    -- 0097 В1: {day} — «сегодня», «завтра» или дата на момент доставки.
    v_vars := jsonb_build_object(
      'date',    to_char(v_lesson.starts_at at time zone v_tz, 'DD.MM.YYYY'),
      'time',    to_char(v_lesson.starts_at at time zone v_tz, 'HH24:MI'),
      'day',     public.lesson_reminder_day(v_lesson.starts_at, v_tz, now()),
      'teacher', v_lesson.teacher
    );

    return query
      with participants as (
        select lp.student_id, s.full_name, s.payer_id
          from public.lesson_participants lp
          join public.students s on s.id = lp.student_id and s.deleted_at is null
         where lp.lesson_id = (v_event.payload ->> 'lesson_id')::uuid
           and lp.deleted_at is null
      )
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, v_vars || jsonb_build_object('child', p.full_name)),
             p.student_id,
             case when r.chat_id is null then null else jsonb_build_object(
               'label', 'Подтвердить приход',
               'callback_data', 'c:' || v_event.id::text || ':' || p.student_id::text
             ) end
        from participants p
        join lateral public.notification_targets(v_event.center_id, p.payer_id, v_event.type) r on true;
    return;
  end if;

  -- 0043: месячный отчёт. Текст уже заморожен в событии (Р4 из 0043) —
  -- здесь он только подставляется, ничего не пересчитывается.
  if v_event.type = 'report.monthly_ready' then
    v_student := (v_event.payload ->> 'student_id')::uuid;

    select s.payer_id into v_payer
      from public.students s
     where s.id = v_student and s.deleted_at is null;
    if v_payer is null then
      return;
    end if;

    -- 0047 Р10: текст отчёта — только в telegram, вне его пусто.
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'summary', case when r.channel = 'telegram'
                               then coalesce(v_event.payload ->> 'summary', '') else '' end,
               'month',   to_char((v_event.payload ->> 'period_month')::date, 'MM.YYYY'),
               'child',   (select s.full_name from public.students s where s.id = v_student)
             )),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0047: утверждённое резюме — родителю. Перечитывается на момент
  -- доставки (Р4); {summary} только в telegram (Р1); длина ограничена (Р5).
  if v_event.type = 'lesson.note_approved' then
    select * into v_note from public.lesson_notes n
     where n.id = (v_event.payload ->> 'lesson_note_id')::uuid
       and n.center_id = v_event.center_id
       and n.deleted_at is null
       and n.status = 'approved';
    if not found or coalesce(trim(v_note.parent_summary), '') = '' then
      return;
    end if;

    select l.starts_at, l.status, l.deleted_at into v_lesson
      from public.lessons l where l.id = v_note.lesson_id;
    if not found or v_lesson.deleted_at is not null or v_lesson.status = 'cancelled' then
      return;
    end if;

    v_student := v_note.student_id;
    select s.payer_id, s.full_name into v_payer, v_child
      from public.students s
     where s.id = v_student and s.deleted_at is null;
    if v_payer is null then
      return;
    end if;

    v_summary := case
      when length(v_note.parent_summary) > 3500 then left(v_note.parent_summary, 3499) || '…'
      else v_note.parent_summary
    end;
    v_vars := jsonb_build_object(
      'child', v_child,
      'date',  to_char(v_lesson.starts_at at time zone v_tz, 'DD.MM.YYYY')
    );

    -- Р1: вне telegram переменная пуста, а не отсутствует — иначе
    -- render_template оставит «{summary}» буквально.
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text,
               v_vars || jsonb_build_object('summary',
                 case when r.channel = 'telegram' then v_summary else '' end)),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0047: отказ обработки диктовки — заказчику диктовки, если он всё ещё
  -- сотрудник центра (Р2) и повтор диктовки ещё имеет смысл (Р4).
  -- Причина отказа в текст не идёт (Р6).
  if v_event.type = 'lesson.voice_failed' then
    select * into v_request from public.lesson_voice_requests r
     where r.id = (v_event.payload ->> 'voice_request_id')::uuid
       and r.center_id = v_event.center_id;
    if not found then
      return;
    end if;

    -- Р4: дословно условие отказа ai_job_begin (0042) — утверждено или
    -- голосовой черновик другой диктовки. Ручной черновик не гасит.
    if exists (
      select 1 from public.lesson_notes n
       where n.lesson_id = v_request.lesson_id
         and n.student_id = v_request.student_id
         and n.deleted_at is null
         and (n.status = 'approved'
              or (n.source = 'voice' and n.conduct_key is distinct from v_request.id))
    ) then
      return;
    end if;

    select l.starts_at, l.status, l.deleted_at into v_lesson
      from public.lessons l where l.id = v_request.lesson_id;
    if not found or v_lesson.deleted_at is not null or v_lesson.status = 'cancelled' then
      return;
    end if;

    v_student := v_request.student_id;
    select s.full_name into v_child
      from public.students s
     where s.id = v_student and s.deleted_at is null;
    if v_child is null then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text,
               jsonb_build_object('child',
                 case when r.channel = 'telegram' then v_child else '' end)),
             v_student,
             null::jsonb
        from public.notification_user_targets(v_event.center_id, v_request.requested_by, v_event.type) r;
    return;
  end if;

  -- 0045: выдано родителю. Шлём независимо от текущего статуса задания —
  -- факт выдачи не перестаёт быть фактом, даже если уже сдано (Р4).
  if v_event.type = 'homework.assigned' then
    select * into v_homework from public.homework h
     where h.id = (v_event.payload ->> 'homework_id')::uuid
       and h.center_id = v_event.center_id
       and h.deleted_at is null;
    if not found then
      return;
    end if;

    v_student := v_homework.student_id;
    select s.payer_id into v_payer from public.students s where s.id = v_student and s.deleted_at is null;
    if v_payer is null then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child', (select s.full_name from public.students s where s.id = v_student),
               'due',   coalesce(to_char(v_homework.due_on, 'DD.MM.YYYY'), 'без срока')
             )),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0045: специалисту, что сдано. Шлём, только если статус ВСЁ ЕЩЁ
  -- submitted — напоминание «проверьте» после того, как уже проверено,
  -- вводит в заблуждение (Р4, в отличие от assigned выше).
  if v_event.type = 'homework.submitted' then
    select * into v_homework from public.homework h
     where h.id = (v_event.payload ->> 'homework_id')::uuid
       and h.center_id = v_event.center_id
       and h.deleted_at is null;
    if not found or v_homework.status <> 'submitted' then
      return;
    end if;

    v_student := v_homework.student_id;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child', (select s.full_name from public.students s where s.id = v_student)
             )),
             v_student,
             null::jsonb
        from public.notification_homework_targets(v_event.center_id, v_homework.id, v_event.type) r;
    return;
  end if;

  -- 0045: специалист проверил — родителю.
  if v_event.type = 'homework.reviewed' then
    select * into v_homework from public.homework h
     where h.id = (v_event.payload ->> 'homework_id')::uuid
       and h.center_id = v_event.center_id
       and h.deleted_at is null;
    if not found then
      return;
    end if;

    v_student := v_homework.student_id;
    select s.payer_id into v_payer from public.students s where s.id = v_student and s.deleted_at is null;
    if v_payer is null then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child', (select s.full_name from public.students s where s.id = v_student)
             )),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0097 В2: долг раз в неделю — сумма на момент доставки тем же расчётом,
  -- что /balance в боте (bot_balance_center от имени родителя плательщика):
  -- долг за занятия с перерасходом и просрочка по абонементу — отдельно, не
  -- складываются (0077 Р6). Ошибка расчёта всплывает (п.13): fail_events
  -- повторит доставку, а не запишет «получателей нет».
  if v_event.type = 'debt.reminder' then
    v_payer := (v_event.payload ->> 'payer_id')::uuid;

    select m.user_id into v_user
      from public.memberships m
     where m.center_id = v_event.center_id
       and m.role = 'parent'
       and m.payer_id = v_payer
     order by m.user_id
     limit 1;
    if v_user is null then
      return;
    end if;

    return query
      with b as (
        select x.student_id, x.full_name,
               x.debt_tiyin, x.overdue_tiyin
          from public.bot_balance_center(v_user, v_event.center_id) x
         where x.debt_tiyin > 0 or x.overdue_tiyin > 0
      )
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child', b.full_name,
               'debt', concat_ws('; ',
                 case when b.debt_tiyin > 0 then 'долг за занятия — ' || public.format_som(b.debt_tiyin) end,
                 case when b.overdue_tiyin > 0 then 'просрочка по абонементу — ' || public.format_som(b.overdue_tiyin) end)
             )),
             b.student_id,
             null::jsonb
        from b
        cross join lateral public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0097 В3: абонемент на срок заканчивается. Всё перечитывается на момент
  -- доставки: отменён, в архиве, срок сдвинут или продлён — пусто.
  -- Получатель — текущий плательщик ребёнка (п.8).
  if v_event.type = 'subscription.period_ending' then
    select s.student_id, st.full_name, st.payer_id, s.ends_at
      into v_student, v_child, v_payer, v_ends
      from public.subscriptions s
      join public.students st on st.id = s.student_id and st.deleted_at is null and st.status <> 'archived'
     where s.id = (v_event.payload ->> 'subscription_id')::uuid
       and s.center_id = v_event.center_id
       and s.status = 'active'
       and s.deleted_at is null
       and s.ends_at = (v_event.payload ->> 'ends_at')::date
       and s.ends_at >= (now() at time zone v_tz)::date;
    if v_student is null or public.subscription_renewed((v_event.payload ->> 'subscription_id')::uuid) then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child', v_child,
               'date',  to_char(v_ends, 'DD.MM.YYYY')
             )),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
    return;
  end if;

  -- 0097 В4, Б3: отметка со статусом «Уведомлять родителя». Пусто, если
  -- событие старше 12 часов, занятию больше 3 суток, статус с тех пор
  -- сменили (уйдёт по своему событию) или галочку сняли; тому же получателю
  -- то же (отметка, статус) уже уходило — не повторяем.
  if v_event.type = 'attendance.status_changed' then
    if v_event.created_at < now() - interval '12 hours' then
      return;
    end if;

    select a.student_id, st.full_name, st.payer_id, l.starts_at, ast.name
      into v_student, v_child, v_payer, v_starts, v_status
      from public.attendance a
      join public.attendance_statuses ast on ast.id = a.status_id and ast.notify_parent
      join public.lessons l on l.id = a.lesson_id and l.deleted_at is null
      join public.students st on st.id = a.student_id and st.deleted_at is null
     where a.id = (v_event.payload ->> 'attendance_id')::uuid
       and a.center_id = v_event.center_id
       and a.status_id = (v_event.payload ->> 'status_id')::uuid
       and l.starts_at >= now() - interval '3 days';
    if v_student is null then
      return;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'child',  v_child,
               'date',   to_char(v_starts at time zone v_tz, 'DD.MM.YYYY'),
               'time',   to_char(v_starts at time zone v_tz, 'HH24:MI'),
               'status', v_status
             )),
             v_student,
             null::jsonb
        from public.notification_targets(v_event.center_id, v_payer, v_event.type) r
       where not exists (
         select 1
           from public.events e2
           join public.notification_log nl on nl.event_id = e2.id
          where e2.center_id = v_event.center_id
            and e2.type = 'attendance.status_changed'
            and e2.created_at >= now() - interval '4 days'
            and e2.id <> v_event.id
            and e2.payload ->> 'attendance_id' = v_event.payload ->> 'attendance_id'
            and e2.payload ->> 'status_id' = v_event.payload ->> 'status_id'
            and nl.recipient_user_id = r.user_id
            and nl.status in ('pending', 'sent', 'no_channel')
       );
    return;
  end if;

  -- 0097 В5: расписание специалисту на завтра — список на момент доставки
  -- (отмены и переносы учтены), только telegram, не длиннее 30 строк; {center}
  -- — у специалиста бывает два центра (п.16). Карточка и занятия — только
  -- центра события (п.12).
  if v_event.type = 'teacher.schedule' then
    -- Текст говорит «Завтра»: доставка в сам день занятий или позже (простой
    -- n8n за полночь) — пусто.
    v_day := (v_event.payload ->> 'date')::date;
    if v_day <= (now() at time zone v_tz)::date then
      return;
    end if;

    select t.profile_id into v_user
      from public.teachers t
     where t.id = (v_event.payload ->> 'teacher_id')::uuid
       and t.center_id = v_event.center_id
       and t.deleted_at is null;
    if v_user is null then
      return;
    end if;

    select count(*)::integer,
           string_agg(x.line, chr(10) order by x.starts_at, x.id) filter (where x.rn <= 30)
      into v_n, v_list
      from (
        select l.id, l.starts_at,
               row_number() over (order by l.starts_at, l.id) as rn,
               to_char(l.starts_at at time zone v_tz, 'HH24:MI') || ' — '
                 || coalesce(s.full_name, 'группа «' || g.name || '»', '—') as line
          from public.lessons l
          left join public.students s on s.id = l.student_id
          left join public.groups g on g.id = l.group_id
         where l.center_id = v_event.center_id
           and l.effective_teacher_id = (v_event.payload ->> 'teacher_id')::uuid
           and l.status = 'planned'
           and l.deleted_at is null
           and (l.starts_at at time zone v_tz)::date = v_day
      ) x;
    if coalesce(v_n, 0) = 0 then
      return;
    end if;
    if v_n > 30 then
      v_list := v_list || chr(10) || '…и ещё ' || (v_n - 30)::text;
    end if;

    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'date',         to_char(v_day, 'DD.MM.YYYY'),
               'center',       coalesce((select c.name from public.centers c where c.id = v_event.center_id), ''),
               'lesson_count', v_n::text || ' ' || case
                                 when v_n % 10 = 1 and v_n % 100 <> 11 then 'занятие'
                                 when v_n % 10 between 2 and 4 and v_n % 100 not between 12 and 14 then 'занятия'
                                 else 'занятий' end,
               'lesson_list',  v_list
             )),
             null::uuid,
             null::jsonb
        from public.notification_user_targets(v_event.center_id, v_user, v_event.type) r
       where r.channel = 'telegram';
    return;
  end if;

  if v_event.type in ('subscription.low_balance', 'subscription.exhausted', 'student.absent_streak') then
    v_student := (v_event.payload ->> 'student_id')::uuid;
    v_vars := jsonb_build_object(
      'left',  coalesce(v_event.payload ->> 'lessons_left', ''),
      'count', coalesce(v_event.payload ->> 'length', '')
    );
  elsif v_event.type in ('installment.due', 'installment.overdue') then
    v_student := (v_event.payload ->> 'student_id')::uuid;
    v_vars := jsonb_build_object(
      'amount', public.format_som((v_event.payload ->> 'amount_tiyin')::bigint),
      'date',   to_char((v_event.payload ->> 'due_date')::date, 'DD.MM.YYYY')
    );
  elsif v_event.type = 'digest.daily' then
    -- 0077: {debt} — общее определение «должника» (student_debt_summary через
    -- digest_debt_text), на момент доставки, а не payload.debt_tiyin (0032:
    -- только debt_tiyin, без перерасхода и просрочки). Центр — events.center_id.
    v_debt_text := public.digest_debt_text(v_event.center_id);
    return query
      select r.user_id, r.channel, r.chat_id,
             public.render_template(r.template_text, jsonb_build_object(
               'date',    to_char((v_event.payload ->> 'date')::date, 'DD.MM.YYYY'),
               'lessons', coalesce(v_event.payload ->> 'lessons_today', '0'),
               'low',     coalesce(v_event.payload ->> 'low_balance', '0'),
               'debt',    v_debt_text,
               'overdue', coalesce(v_event.payload ->> 'installments_overdue', '0'),
               -- 0073: поступления за день ДО даты сводки — из базы на момент
               -- доставки, не из payload (emit_event открыта любой роли центра:
               -- цифра из payload подделывалась бы). Дата в самой строке —
               -- доставка бывает позже утра.
               'payments', 'за ' || to_char((v_event.payload ->> 'date')::date - 1, 'DD.MM') || ': '
                           || case when (pay.p ->> 'ops')::integer = 0
                                   then 'платежей не было'
                                   else public.format_som((pay.p ->> 'total_tiyin')::bigint)
                                        || ' (операций: ' || (pay.p ->> 'ops') || ')' end
             )),
             null::uuid,
             null::jsonb
        from public.notification_admin_targets(v_event.center_id, v_event.type) r
       cross join lateral (
         select public.center_payments_day(v_event.center_id, (v_event.payload ->> 'date')::date - 1) as p
         offset 0
       ) pay;
    return;
  else
    return;
  end if;

  select s.payer_id into v_payer
    from public.students s
   where s.id = v_student and s.deleted_at is null;

  if v_payer is null then
    return;
  end if;

  return query
    select r.user_id, r.channel, r.chat_id,
           public.render_template(r.template_text, v_vars || jsonb_build_object(
             'child', (select s.full_name from public.students s where s.id = v_student))),
           v_student,
           null::jsonb
      from public.notification_targets(v_event.center_id, v_payer, v_event.type) r;
end;
$$;

revoke all on function public.event_messages(bigint) from public, anon, authenticated, service_role;
grant execute on function public.event_messages(bigint) to bot_worker;


-- 6. Заборы readonly (0050) и экспорта (0056): отметка воркера (Р5) ----------------------------------

create or replace function public.readonly_guard_exempt_tables()
  returns table (table_name text, reason text)
  language sql
  immutable
  set search_path = ''
as $$
  values
    ('audit_log',               'Р2: аудит действия платформы, снимающего блокировку'),
    ('events',                  'Р2/Р3: события платформы и закрытие работы воркера'),
    ('notification_log',        'Р3: закрытие доставки'),
    ('lesson_reminders_sent',   'Р3: отметка воркера'),
    ('center_digest_runs',      'Р3: отметка воркера'),
    ('ai_jobs',                 'Р3: закрытие работы ИИ'),
    ('ai_usage',                'Р3: учёт уже потраченного'),
    ('lesson_confirmations',    'Р3: пишет только bot_worker'),
    ('centers',                 'Р12: нет center_id; название и пояс правятся, тариф и срок держит centers_protect_plan (0049)'),
    ('plans',                   'Р7: справочник платформы, пишет только миграция'),
    ('platform_admins',         'Р7: справочник платформы, пишет только миграция'),
    ('notification_event_types','Р7: справочник, пишет только миграция'),
    ('telegram_accounts',       'Р12: нет center_id; привязать и отвязать Telegram не зависит от оплаты'),
    ('telegram_link_codes',     'Р12: нет center_id; код привязки Telegram'),
    ('platform_payments',       'Р2/Р12: заявка на оплату — путь разблокировки (0051)'),
    ('subscription_reminders_sent', 'Р3: отметка планировщика (0052)'),
    ('funnel_stages',           'А (0055): глобальный справочник без center_id, пишет только миграция'),
    ('speech_conclusions',      'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('clinical_forms',          'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('referral_targets',        'Р1 (0059): глобальный справочник без center_id, пишет только миграция'),
    ('teacher_schedule_sent',   'Р3: отметка планировщика (0097)'),
    ('debt_reminder_runs',      'Р3: отметка планировщика (0097)'),
    ('subscription_period_reminders_sent', 'Р3: отметка планировщика (0097)'),
    ('bot_accounts',            'Р12: нет center_id; бот-аккаунт родителя пишет только бот (0098)'),
    ('center_kinds',            'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('app_modules',             'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('center_kind_modules',     'Р7 (0104): глобальный справочник без center_id, пишет только миграция'),
    ('booking_modes',           'Р1 (0109): глобальный справочник без center_id, пишет только миграция'),
    ('waitlist_statuses',       'Р7 (0109): глобальный справочник без center_id, пишет только миграция'),
    ('waitlist_digest_runs',    'Р3: отметка планировщика (0109)'),
    ('plan_modules',            'А-9 (0117): глобальный справочник без center_id, пишет только миграция'),
    ('receptionist_chat_states', 'Р7 (0119): глобальный справочник без center_id, пишет только миграция'),
    ('receptionist_handoff_reasons', 'Р4 (0121): глобальный справочник без center_id, пишет только миграция'),
    ('receptionist_unanswered_sent', 'Р3: отметка воркера (0122): пишет только бот без сессии')
$$;

revoke all on function public.readonly_guard_exempt_tables() from public, anon, authenticated, service_role;

create or replace function public.export_center_excluded_tables()
  returns table (table_name text, reason text)
  language sql
  immutable
  set search_path = ''
as $$
  values
    ('audit_log',                 'Своя функция export_center_audit() — за диапазон дат, у платящего центра самая большая таблица'),
    ('invitations',                'Р2: token — единственный секрет 7-дневного приглашения (0004); утечка = вход в центр ролью из приглашения'),
    ('lesson_voice_requests',      'Р2: путь к файлу голосового в Storage — секрет по факту (0041)'),
    ('ai_jobs',                    'Внутренняя очередь ИИ-обработки, не данные центра — результат уже в lesson_notes/monthly_reports'),
    ('ai_usage',                   'Внутренний учёт расхода ИИ (0053 Р3), не данные о ребёнке'),
    ('assistant_requests',         'Внутренний учёт попыток ассистента (0064): текста вопроса нет, расход — в ai_usage, тоже исключён'),
    ('bot_pending_actions',        'Контекст шага в Telegram-боте (0071 Р16): chat_id специалиста — не данные центра, результат действия уже в attendance/lesson_notes'),
    ('center_digest_runs',         'Отметка воркера (0050 Р3)'),
    ('events',                     'Внутренняя очередь доставки, не данные центра'),
    ('lesson_confirmations',       'Пишет только bot_worker (0050 Р3), техническая отметка подтверждения'),
    ('lesson_reminders_sent',      'Отметка воркера (0050 Р3)'),
    ('notification_log',           'Журнал доставки, не данные центра — что отправлено, не что произошло'),
    ('saved_filters',              'Личные наборы фильтров сотрудника (0094 Р6), не данные центра: имя — свободный текст, владельцу центра его видеть незачем'),
    ('subscription_reminders_sent', 'Отметка воркера (0052 Р3)'),
    ('teacher_schedule_sent',      'Отметка планировщика (0097)'),
    ('debt_reminder_runs',         'Отметка планировщика (0097)'),
    ('subscription_period_reminders_sent', 'Отметка планировщика (0097)'),
    ('payer_telegram_invites',     'Хеш одноразовой ссылки на бота (0098 Б6): след выдачи — в events, не данные центра'),
    ('platform_center_actions',    'Журнал ручных действий платформы (0099 Р1): причины пишет платформа, это не данные центра'),
    ('waitlist_digest_runs',       'Отметка планировщика (0109)'),
    ('center_module_overrides',    'Ручные решения платформы по модулям (0117 А-9): как журнал 0099 Р1 — не данные центра'),
    ('receptionist_chat_links',    'Связь ИИ-чата с Telegram (0119 Р4): chat_id — не данные центра (0071 Р16)'),
    ('receptionist_turns',         'Ходы ИИ-администратора (0119 Р1): учёт лимита и расхода, не данные центра'),
    ('receptionist_unanswered_sent', 'Отметка воркера (0122): кому и когда напомнили, не данные центра')
$$;

revoke all on function public.export_center_excluded_tables() from public, anon, authenticated, service_role;
