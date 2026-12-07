-- =============================================================================
-- 0121_retention_signals.sql — этап 24: «Могут уйти» и недовольный родитель
--
-- Приёмы топовых CRM (docs/Research/ai-in-top-crm.md): проактивный сигнал
-- «клиент уходит» с причиной и следующим шагом (Pipedrive, Zia) и передача
-- недовольного клиента человеку (Umai, HubSpot Customer Agent).
--
-- Решения (ревью архитектора плана: 2 блокера, 15 замечаний — учтены):
--   Р1. students_at_risk — definer, can_front_desk() (owner/admin/registrar).
--       finance — 42501: после 0031 у него нет дат занятий и посещений.
--       Явный center_id = current_center() на каждой таблице.
--   Р2. Правила, не модель: вход — факты. Окно — 90 дней: ребёнок без
--       единой живой отметки за 90 дней не сигнал (ушёл давно, а не уходит).
--       «Живое» занятие — не удалено, не отменено, уже началось.
--       absences — две последние отметки обе с counts_absence и между ними
--         нет прошедшего неотмеченного занятия (то же правило, что
--         check_absent_streak 0071; длина серии не ограничена сверху).
--       gone_quiet — последний визит (attendance.is_present, 0055) старше
--         14 дней или визитов в окне нет; будущего занятия нет.
--       not_renewed — был абонемент в окне (включая архивный, кроме
--         cancelled): списание с него за 90 дней или ends_at не раньше чем
--         90 дней назад; живого (active/frozen, не в архиве) нет; будущего
--         занятия нет. Пакет годичной давности при разовой оплате — не
--         «не продлил» (ревью SQL п.5).
--         Исчерпанный пакет с ends_at впереди — тоже сигнал.
--       Заморожен сегодня (subscription_state_unchecked = frozen) — ребёнок
--       исключается из всех трёх правил.
--       Будущее занятие — lesson_participants (ADR-006): индивидуальные,
--       групповые и отработки, без второй копии правила состава.
--   Р3. Ответ — jsonb {total, by_reason, top} как student_debt_summary (0076):
--       итоги считает база, PostgREST не режет их по max_rows. p_top 0..50.
--       Порядок top: больше причин выше, absences раньше, свежие выше.
--   Р4. Причина передачи чата — колонка receptionist_chats.handoff_reason со
--       справочником receptionist_handoff_reasons (бейдж читает регистратор:
--       у events политика только owner/admin). Жизненный цикл — в триггере
--       перехода: вход в handed_off без причины — 'staff' (take/reply), выход —
--       NULL. Check строгий: причина есть ровно у handed_off; переданные до
--       0121 заполняются из последнего события (ревью SQL п.4).
--   Р5. receptionist_handoff_internal: неизвестный код → 'unsure' (вызов идёт
--       после ответа родителю — не бросать). Жалоба в уже переданном чате
--       повышает причину до complaint одним событием.
--   Р6. event_messages — тело 0119, единственная правка: {why} из справочника.
--       Следующие причины — строкой справочника, без перевыпуска.
-- =============================================================================


-- 1. Справочник причин передачи (Р4) ----------------------------------------------------------------

create table if not exists public.receptionist_handoff_reasons (
  code     text primary key,
  title    text not null,
  why_text text not null,
  sort     integer not null
);
comment on table public.receptionist_handoff_reasons is
  'Причины передачи ИИ-чата сотруднику (0121 Р4). Глобальный справочник, пишет только миграция. why_text — хвост уведомления стойке.';
insert into public.receptionist_handoff_reasons (code, title, why_text, sort) values
  ('complaint',   'Недоволен',              '— родитель недоволен',                     10),
  ('asked',       'Попросил человека',      '— родитель попросил человека',             20),
  ('reschedule',  'Перенос',                '— родитель хочет перенести занятие',       30),
  ('cancel',      'Отмена',                 '— родитель хочет отменить занятие',        40),
  ('unsure',      'Бот не понял',           '— бот не понял вопрос',                    50),
  ('limit',       'Лимит ИИ',               '— закончился лимит ИИ-администратора',     60),
  ('unavailable', 'ИИ недоступен',          '— ИИ-администратор сейчас недоступен',     70),
  ('staff',       'Взял сотрудник',         '— сотрудник взял разговор',                80)
on conflict (code) do nothing;
alter table public.receptionist_handoff_reasons enable row level security;
drop policy if exists receptionist_handoff_reasons_read_all on public.receptionist_handoff_reasons;
create policy receptionist_handoff_reasons_read_all on public.receptionist_handoff_reasons
  for select to authenticated using (true);
revoke all on table public.receptionist_handoff_reasons from public, anon, authenticated, service_role;
grant select on table public.receptionist_handoff_reasons to authenticated;

alter table public.receptionist_chats
  add column if not exists handoff_reason text references public.receptionist_handoff_reasons (code);
-- Переданные до 0121 — причина из последнего события, иначе «попросил
-- человека» (так их и описывало уведомление). Без сессии гард readonly
-- не вмешивается; триггер перехода — только на update of state.
update public.receptionist_chats c
   set handoff_reason = coalesce(
         (select r.code
            from public.events e
            join public.receptionist_handoff_reasons r on r.code = e.payload ->> 'reason'
           where e.type = 'receptionist.handoff'
             and e.center_id = c.center_id
             and e.payload ->> 'receptionist_chat_id' = c.id::text
           order by e.id desc limit 1),
         'asked')
 where c.state = 'handed_off' and c.handoff_reason is null;

alter table public.receptionist_chats drop constraint if exists receptionist_chats_reason_shape;
alter table public.receptionist_chats add constraint receptionist_chats_reason_shape
  check ((state = 'handed_off') = (handoff_reason is not null));
create index if not exists receptionist_chats_reason_idx on public.receptionist_chats (handoff_reason);


-- 2. Переход состояния: тело 0119 + причина (Р4) -----------------------------------------------------

create or replace function public.receptionist_chats_transition()
  returns trigger
  language plpgsql
  set search_path = ''
as $$
begin
  if new.state is not distinct from old.state then
    return new;
  end if;
  if old.state = 'closed' then
    raise exception 'Разговор закрыт' using errcode = '22023';
  end if;
  if not ((old.state = 'active' and new.state in ('handed_off', 'closed'))
          or (old.state = 'handed_off' and new.state in ('active', 'closed'))) then
    raise exception 'Недопустимый переход разговора' using errcode = '22023';
  end if;
  new.handed_off_at := case when new.state = 'handed_off' then now() end;
  new.closed_at     := case when new.state = 'closed' then now() end;
  -- 0121 Р4: «Взять разговор» и ответ сотрудника причину не передают.
  new.handoff_reason := case when new.state = 'handed_off' then coalesce(new.handoff_reason, 'staff') end;
  return new;
end;
$$;
revoke all on function public.receptionist_chats_transition() from public, anon, authenticated, service_role;


-- 3. Передача сотруднику (Р5) -------------------------------------------------------------------------

create or replace function public.receptionist_handoff_internal(p_chat public.receptionist_chats, p_reason text)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_code text;
begin
  -- 'staff' — только из триггера: бот его не присылает.
  select r.code into v_code from public.receptionist_handoff_reasons r
   where r.code = p_reason and r.code <> 'staff';
  v_code := coalesce(v_code, 'unsure');

  -- Одно событие на переход: из active, под блокировкой строки.
  update public.receptionist_chats set state = 'handed_off', handoff_reason = v_code
   where id = p_chat.id and state = 'active';
  if not found and v_code = 'complaint' then
    -- Жалоба в уже переданном разговоре — повышение причины, одно событие.
    update public.receptionist_chats set handoff_reason = 'complaint'
     where id = p_chat.id and state = 'handed_off' and handoff_reason is distinct from 'complaint';
  end if;
  if found then
    perform public.emit_event_unchecked('receptionist.handoff',
      jsonb_build_object('center_id', p_chat.center_id, 'receptionist_chat_id', p_chat.id,
                         'reason', v_code), p_chat.center_id);
  end if;
end;
$$;
revoke all on function public.receptionist_handoff_internal(public.receptionist_chats, text) from public, anon, authenticated, service_role;


-- 4. «Могут уйти» (Р1–Р3) ----------------------------------------------------------------------------

create or replace function public.students_at_risk(p_top integer default 5)
  returns jsonb
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
  v_top    integer := least(greatest(coalesce(p_top, 5), 0), 50);
  v_result jsonb;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if not public.can_front_desk() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;

  with st as materialized (
    select s.id, s.full_name
      from public.students s
     where s.center_id = v_center and s.deleted_at is null and s.status = 'active'
  ),
  -- Живые отметки за окно, свежие первыми (Р2).
  marks as materialized (
    select a.student_id, l.id as lesson_id, l.starts_at, a.counts_absence, a.is_present, a.subscription_id,
           row_number() over (partition by a.student_id order by l.starts_at desc, l.id desc) as rn
      from public.attendance a
      join public.lessons l on l.id = a.lesson_id and l.center_id = v_center
     where a.center_id = v_center
       and a.student_id in (select id from st)
       and l.deleted_at is null and l.status <> 'cancelled'
       and l.starts_at <= now() and l.starts_at >= now() - interval '90 days'
  ),
  visits as (
    select m.student_id,
           max(m.starts_at) filter (where m.is_present) as last_visit_at,
           max(m.starts_at) as last_mark_at
      from marks m
     group by m.student_id
  ),
  -- Серия пропусков — правило check_absent_streak (0071).
  streak as (
    select m1.student_id
      from marks m1
      join marks m2 on m2.student_id = m1.student_id and m2.rn = 2
     where m1.rn = 1 and m1.counts_absence and m2.counts_absence
       and not exists (
         select 1
           from public.lesson_participants p
           join public.lessons l on l.id = p.lesson_id and l.center_id = v_center
           left join public.attendance a
             on a.lesson_id = l.id and a.student_id = p.student_id and a.center_id = v_center
          where p.student_id = m1.student_id and p.center_id = v_center and p.deleted_at is null
            and l.deleted_at is null and l.status <> 'cancelled'
            and l.starts_at > m2.starts_at and l.starts_at < m1.starts_at
            and a.id is null)
  ),
  upcoming as (
    select p.student_id, min(p.starts_at) as next_at
      from public.lesson_participants p
     where p.center_id = v_center and p.deleted_at is null and p.status = 'planned'
       and p.starts_at > now()
       and p.student_id in (select id from st)
     group by p.student_id
  ),
  subs as materialized (
    select s.student_id, s.deleted_at, public.subscription_state_unchecked(s.id) as state,
           (s.ends_at >= public.center_today(v_center) - 90
            or exists (select 1 from marks m where m.subscription_id = s.id)) as recent
      from public.subscriptions s
     where s.center_id = v_center and s.student_id in (select id from st)
  ),
  sub_agg as (
    select x.student_id,
           bool_or(x.state = 'frozen' and x.deleted_at is null)                as frozen,
           bool_or(x.state in ('active', 'frozen') and x.deleted_at is null)   as live,
           bool_or(x.state <> 'cancelled' and x.recent)                        as had
      from subs x
     group by x.student_id
  ),
  scored as (
    select st.id as student_id, st.full_name, v.last_visit_at, v.last_mark_at, u.next_at,
           array_remove(array[
             case when sk.student_id is not null then 'absences' end,
             case when u.next_at is null
                   and (v.last_visit_at is null or v.last_visit_at < now() - interval '14 days')
                  then 'gone_quiet' end,
             case when u.next_at is null and coalesce(sa.had, false) and not coalesce(sa.live, false)
                  then 'not_renewed' end
           ]::text[], null) as reasons
      from st
      join visits v          on v.student_id = st.id
      left join streak sk    on sk.student_id = st.id
      left join upcoming u   on u.student_id = st.id
      left join sub_agg sa   on sa.student_id = st.id
     where not coalesce(sa.frozen, false)
  ),
  risk as (
    select * from scored where cardinality(reasons) > 0
  )
  select jsonb_build_object(
           'total', (select count(*) from risk),
           'by_reason', jsonb_build_object(
             'absences',    (select count(*) from risk where 'absences' = any(reasons)),
             'gone_quiet',  (select count(*) from risk where 'gone_quiet' = any(reasons)),
             'not_renewed', (select count(*) from risk where 'not_renewed' = any(reasons))),
           'top', coalesce((
             select jsonb_agg(jsonb_build_object(
                      'student_id', t.student_id, 'name', t.full_name, 'reasons', to_jsonb(t.reasons),
                      'last_visit_at', t.last_visit_at, 'next_lesson_at', t.next_at)
                    order by t.ord)
               from (select r.*, row_number() over (
                              order by cardinality(r.reasons) desc, ('absences' = any(r.reasons)) desc,
                                       r.last_mark_at desc, r.full_name, r.student_id) as ord
                       from risk r) t
              where t.ord <= v_top
           ), '[]'::jsonb))
    into v_result;
  return v_result;
end;
$$;
comment on function public.students_at_risk(integer) is
  'Могут уйти (0121 Р1–Р3): правила absences/gone_quiet/not_renewed по живым отметкам за 90 дней, будущим занятиям (lesson_participants) и абонементам. jsonb {total, by_reason, top}. Только owner/admin/registrar.';
revoke all on function public.students_at_risk(integer) from public, anon, service_role, bot_worker;
grant execute on function public.students_at_risk(integer) to authenticated;


-- 5. event_messages — тело 0119, {why} из справочника (Р6) ------------------------------------------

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
  if v_event.type in ('receptionist.handoff', 'receptionist.parent_message') then
    if not exists (
      select 1 from public.receptionist_chats c
       where c.id = (v_event.payload ->> 'receptionist_chat_id')::uuid
         and c.center_id = v_event.center_id
         and c.state <> 'closed') then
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


-- 6. Забор readonly: новый глобальный справочник (Р4) ----------------------------------------------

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
    ('receptionist_handoff_reasons', 'Р4 (0121): глобальный справочник без center_id, пишет только миграция')
$$;

revoke all on function public.readonly_guard_exempt_tables() from public, anon, authenticated, service_role;
