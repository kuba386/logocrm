-- =============================================================================
-- 0119_receptionist.sql — ИИ-администратор в Telegram (этап 22)
--
-- Решения владельца 7.12.2026 (ADR-009, дополнение 7.12): новый родитель
-- пишет боту центра; бот отвечает про услуги и цены, предлагает свободные
-- окна и оформляет заявку, иначе передаёт разговор человеку. Код разбора —
-- из WhatsApp Receptionist (MIT). План — reports/stage-22.md, ревью
-- architect — 17 находок (пометки А-N).
--
--   Р1 (А-1, А-2). Ход — пара receptionist_begin/receptionist_finish по
--       образцу assistant_begin/_finish (0064): лимит и резерв до вызова
--       модели, finish не бросает. Лимит бота — свой
--       (ai_receptionist_month), ассистент сотрудников его не трогает;
--       часовой потолок на центр. Списывается только ход, дошедший до модели.
--   Р2 (А-3). Один живой ИИ-чат на Telegram-чат (частичный unique по
--       связи); центр — всегда из живой связи, не параметром.
--   Р3 (А-5). Инварианты — триггерами: переходы состояний; ответ бота —
--       только в active под блокировкой строки чата; staff — только из
--       сессии сотрудника, parent/bot — только без сессии (bot_worker).
--   Р4 (А-9). telegram_chat_id — не данные центра: отдельная таблица связей
--       без грантов и вне экспорта (0071 Р16).
--   Р5 (А-7). Цены — только услуг с флажком show_price_to_clients.
--   Р6 (А-8). Окна и заявка — через booking_free_slots/submit_booking_request
--       центра чата: те же лимиты 0057/0109/0115, без копий.
--   Р7 (А-6). Ответ сотрудника доставляет бот: забирает очередь сам, chat_id
--       не попадает в events.
--   Р8 (А-11). Текст стирается через 90 дней (redacted_at), без аудита.
--   Р9 (А-13). Передача человеку и новое сообщение в handed_off — события
--       стойке без текста переписки.
-- =============================================================================


-- 1. Модуль, лимит, флажок цены ---------------------------------------------------------------------

insert into public.app_modules (code, title, sort, sellable) values
  ('ai_admin', 'ИИ-администратор', 50, true)
on conflict (code) do nothing;

insert into public.plan_modules (plan_code, module_code) values
  ('ai', 'ai_admin'), ('trial', 'ai_admin')
on conflict do nothing;

-- А-2: свой лимит бота. Без сессии readonly и centers_protect_plan не судят.
update public.plans
   set limits = limits || jsonb_build_object('ai_receptionist_month',
         case code when 'ai' then 1000 when 'trial' then 50 else 0 end)
 where not (limits ? 'ai_receptionist_month');

alter table public.services
  add column if not exists show_price_to_clients boolean not null default false;

comment on column public.services.show_price_to_clients is
  'Цену услуги можно называть клиентам — ИИ-администратору в Telegram (0119 Р5). По умолчанию нет.';

alter table public.ai_usage drop constraint if exists ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check
  check (kind in ('transcribe', 'summary', 'question', 'receptionist'));


-- Подарок модуля поверх тарифа — с лимитом (ревью SQL п.6): тело 0117 + ai_admin.
create or replace function public.plan_limit(p_center_id uuid, p_key text)
  returns integer
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_limits jsonb;
  v_value  integer;
begin
  select p.limits into v_limits
    from public.centers c
    join public.plans p on p.code = c.plan
   where c.id = p_center_id;

  if v_limits is null or jsonb_typeof(v_limits -> p_key) <> 'number' then
    raise exception 'У центра не задан тариф — обратитесь к администратору платформы'
      using errcode = '23514';
  end if;

  v_value := (v_limits ->> p_key)::integer;

  -- 0117 (А-5, решение владельца 6.12.2026): «ИИ-помощник», подаренный
  -- платформой поверх тарифа без ИИ (лимит 0), получает лимит самого
  -- дешёвого продаваемого тарифа с этим модулем — иначе подарок пуст.
  -- 0119 (ревью SQL п.6): то же для ИИ-администратора — лимит бота по
  -- самому дешёвому продаваемому тарифу с модулем ai_admin.
  if v_value = 0 and (
       (p_key in ('ai_notes_month', 'ai_questions_month') and public.module_override_active(p_center_id, 'ai', 'grant'))
    or (p_key = 'ai_receptionist_month' and public.module_override_active(p_center_id, 'ai_admin', 'grant'))) then
    select (p.limits ->> p_key)::integer into v_value
      from public.plans p
      join public.plan_modules pm on pm.plan_code = p.code
                                 and pm.module_code = case when p_key = 'ai_receptionist_month' then 'ai_admin' else 'ai' end
     where p.is_public and p.code <> 'trial' and jsonb_typeof(p.limits -> p_key) = 'number'
     order by p.sort
     limit 1;
    v_value := coalesce(v_value, 0);
  end if;

  return v_value;
end;
$$;

revoke all on function public.plan_limit(uuid, text) from public, anon, authenticated, service_role;


-- 2. Таблицы -------------------------------------------------------------------------------------------

create table if not exists public.receptionist_chat_states (
  code  text primary key,
  title text not null,
  sort  integer not null
);
insert into public.receptionist_chat_states (code, title, sort) values
  ('active',     'Отвечает ИИ',          10),
  ('handed_off', 'Отвечает сотрудник',   20),
  ('closed',     'Закрыт',               30)
on conflict (code) do nothing;
alter table public.receptionist_chat_states enable row level security;
drop policy if exists receptionist_chat_states_read_all on public.receptionist_chat_states;
create policy receptionist_chat_states_read_all on public.receptionist_chat_states for select to authenticated using (true);
revoke all on table public.receptionist_chat_states from public, anon, authenticated, service_role;
grant select on table public.receptionist_chat_states to authenticated;

create table if not exists public.receptionist_chats (
  id                 uuid primary key default gen_random_uuid(),
  center_id          uuid not null references public.centers (id) on delete cascade,
  state              text not null default 'active' references public.receptionist_chat_states (code),
  consent_at         timestamptz not null default now(),
  handed_off_at      timestamptz,
  last_message_at    timestamptz not null default now(),
  booking_request_id uuid references public.booking_requests (id) on delete set null,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  closed_at          timestamptz,
  deleted_at         timestamptz,
  constraint receptionist_chats_handoff_shape check ((state = 'handed_off') = (handed_off_at is not null)),
  constraint receptionist_chats_closed_shape check ((state = 'closed') = (closed_at is not null)),
  constraint receptionist_chats_id_center_key unique (id, center_id)
);
comment on table public.receptionist_chats is
  'Разговор родителя с ИИ-администратором центра (0119). Строка — только после согласия. Состояния держит триггер receptionist_chats_transition. Пишут только receptionist_*-RPC; у ролей — select.';
create index if not exists receptionist_chats_center_idx on public.receptionist_chats (center_id, last_message_at desc);
create index if not exists receptionist_chats_state_idx on public.receptionist_chats (state);
create index if not exists receptionist_chats_booking_idx on public.receptionist_chats (booking_request_id);

create table if not exists public.receptionist_chat_links (
  receptionist_chat_id uuid primary key,
  center_id            uuid not null references public.centers (id) on delete cascade,
  telegram_chat_id     bigint not null constraint receptionist_chat_links_chat_positive check (telegram_chat_id > 0),
  created_at           timestamptz not null default now(),
  closed_at            timestamptz,
  constraint receptionist_chat_links_chat_fk foreign key (receptionist_chat_id, center_id)
    references public.receptionist_chats (id, center_id) on delete cascade
);
comment on table public.receptionist_chat_links is
  'Связь ИИ-чата с Telegram (0119 Р4): chat_id — не данные центра. Без грантов, вне экспорта. Один живой ИИ-чат на Telegram-чат.';
create unique index if not exists receptionist_chat_links_live_key
  on public.receptionist_chat_links (telegram_chat_id) where closed_at is null;
create index if not exists receptionist_chat_links_center_idx on public.receptionist_chat_links (center_id);

create table if not exists public.receptionist_messages (
  id                   uuid primary key default gen_random_uuid(),
  center_id            uuid not null,
  receptionist_chat_id uuid not null,
  role                 text not null constraint receptionist_messages_role_check check (role in ('parent', 'bot', 'staff')),
  text                 text,
  intent               text,
  tg_message_id        bigint,
  created_by           uuid default auth.uid() references auth.users (id) on delete set null,
  created_at           timestamptz not null default now(),
  redacted_at          timestamptz,
  delivered_at         timestamptz,
  delivery_claimed_at  timestamptz,
  delivery_attempts    integer not null default 0,
  delivery_failed_at   timestamptz,
  constraint receptionist_messages_chat_fk foreign key (receptionist_chat_id, center_id)
    references public.receptionist_chats (id, center_id) on delete cascade,
  constraint receptionist_messages_text_shape check ((text is null) = (redacted_at is not null)),
  constraint receptionist_messages_text_len check (text is null or char_length(text) <= 4000)
);
comment on table public.receptionist_messages is
  'Переписка ИИ-чата (0119). Без аудита (Р8): текст стирается через 90 дней. parent/bot пишет только bot_worker, staff — только сотрудник (триггер).';
create unique index if not exists receptionist_messages_tg_key
  on public.receptionist_messages (receptionist_chat_id, tg_message_id) where role = 'parent' and tg_message_id is not null;
create index if not exists receptionist_messages_chat_idx on public.receptionist_messages (receptionist_chat_id, created_at);
create index if not exists receptionist_messages_center_idx on public.receptionist_messages (center_id, created_at);
create index if not exists receptionist_messages_created_by_idx on public.receptionist_messages (created_by);
create index if not exists receptionist_messages_outbox_idx on public.receptionist_messages (created_at)
  where role = 'staff' and delivered_at is null and delivery_failed_at is null;

create table if not exists public.receptionist_turns (
  id                   uuid primary key default gen_random_uuid(),
  center_id            uuid not null references public.centers (id) on delete cascade,
  receptionist_chat_id uuid not null,
  status               text not null default 'running'
    constraint receptionist_turns_status_check check (status in ('running', 'done', 'rule', 'failed')),
  model                text,
  tokens_in            integer not null default 0,
  tokens_out           integer not null default 0,
  cost_tiyin           integer not null default 0,
  created_at           timestamptz not null default now(),
  finished_at          timestamptz,
  constraint receptionist_turns_chat_fk foreign key (receptionist_chat_id, center_id)
    references public.receptionist_chats (id, center_id) on delete cascade
);
comment on table public.receptionist_turns is
  'Ходы ИИ-администратора (0119 Р1): running — резерв лимита до ответа модели; done — модель отвечала (в счёт лимита); rule — ответ правилами (не в счёт); failed. Без грантов, вне экспорта.';
create index if not exists receptionist_turns_center_idx on public.receptionist_turns (center_id, created_at);
create index if not exists receptionist_turns_chat_idx on public.receptionist_turns (receptionist_chat_id, center_id);
create index if not exists receptionist_chat_links_chat_center_idx on public.receptionist_chat_links (receptionist_chat_id, center_id);
create index if not exists receptionist_messages_chat_center_idx on public.receptionist_messages (receptionist_chat_id, center_id);

drop trigger if exists receptionist_chats_set_updated_at on public.receptionist_chats;
create trigger receptionist_chats_set_updated_at
  before update on public.receptionist_chats
  for each row execute function extensions.moddatetime(updated_at);

-- RLS и гранты (А-10): у ролей — только чтение чатов и переписки своего центра.
alter table public.receptionist_chats enable row level security;
alter table public.receptionist_chat_links enable row level security;
alter table public.receptionist_messages enable row level security;
alter table public.receptionist_turns enable row level security;

drop policy if exists receptionist_chats_select on public.receptionist_chats;
create policy receptionist_chats_select on public.receptionist_chats
  for select to authenticated
  using (center_id = (select public.current_center()) and (select public.can_front_desk()));
drop policy if exists receptionist_messages_select on public.receptionist_messages;
create policy receptionist_messages_select on public.receptionist_messages
  for select to authenticated
  using (center_id = (select public.current_center()) and (select public.can_front_desk()));

revoke all on table public.receptionist_chats, public.receptionist_chat_links,
                    public.receptionist_messages, public.receptionist_turns
  from public, anon, authenticated, service_role;
grant select on table public.receptionist_chats, public.receptionist_messages to authenticated;

call public.apply_readonly_guard('receptionist_chats');
call public.apply_readonly_guard('receptionist_chat_links');
call public.apply_readonly_guard('receptionist_messages');
call public.apply_readonly_guard('receptionist_turns');

-- А-5: чат без модуля не создаётся — гард в базе, не только в RPC.
drop trigger if exists a01_module_guard on public.receptionist_chats;
create trigger a01_module_guard
  before insert on public.receptionist_chats
  for each row execute function public.module_guard('ai_admin');


-- 3. Инварианты (Р3) ------------------------------------------------------------------------------------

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
  return new;
end;
$$;
revoke all on function public.receptionist_chats_transition() from public, anon, authenticated, service_role;

drop trigger if exists receptionist_chats_transition on public.receptionist_chats;
create trigger receptionist_chats_transition
  before update of state on public.receptionist_chats
  for each row execute function public.receptionist_chats_transition();

create or replace function public.receptionist_messages_guard()
  returns trigger
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_state text;
begin
  -- Блокировка строки чата: «Взять разговор» и запись ответа модели не
  -- проходят мимо друг друга (А-5).
  select c.state into v_state from public.receptionist_chats c
   where c.id = new.receptionist_chat_id and c.center_id = new.center_id
   for update;
  if not found or v_state = 'closed' then
    raise exception 'Разговор закрыт' using errcode = '22023';
  end if;
  if new.role = 'staff' then
    -- Ревью SQL п.11: сообщение сотрудника — только из receptionist_reply
    -- (транзакционный флаг, как logocrm.revoke_membership 0050).
    if auth.uid() is null or current_setting('logocrm.receptionist_staff', true) is distinct from '1' then
      raise exception 'Сообщение сотрудника пишет только сотрудник' using errcode = '42501';
    end if;
  elsif auth.uid() is not null then
    raise exception 'Сообщения родителя и бота пишет только бот' using errcode = '42501';
  end if;
  if new.role = 'bot' and v_state <> 'active' then
    raise exception 'Разговор ведёт сотрудник — ответ бота не записывается' using errcode = '22023';
  end if;
  update public.receptionist_chats set last_message_at = now() where id = new.receptionist_chat_id;
  return new;
end;
$$;
revoke all on function public.receptionist_messages_guard() from public, anon, authenticated, service_role;

drop trigger if exists a02_receptionist_messages_guard on public.receptionist_messages;
create trigger a02_receptionist_messages_guard
  before insert on public.receptionist_messages
  for each row execute function public.receptionist_messages_guard();


-- 4. Помощники ------------------------------------------------------------------------------------------

-- Живой ИИ-чат Telegram-чата. Без грантов.
create or replace function public.receptionist_live_chat(p_chat bigint)
  returns public.receptionist_chats
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select c.* from public.receptionist_chat_links l
  join public.receptionist_chats c on c.id = l.receptionist_chat_id
   where l.telegram_chat_id = p_chat and l.closed_at is null and c.state <> 'closed'
   limit 1;
$$;
revoke all on function public.receptionist_live_chat(bigint) from public, anon, authenticated, service_role;

-- Доступен ли ИИ-администратор центру: запись опубликована (в ней оплата и
-- модуль booking) и действуют ai_admin и ai (А-5). Без грантов.
create or replace function public.receptionist_available(p_center uuid)
  returns boolean
  language sql
  stable
  security definer
  set search_path = ''
as $$
  select public.booking_published(p_center)
     and public.center_has_module(p_center, 'ai_admin')
     and public.center_has_module(p_center, 'ai');
$$;
revoke all on function public.receptionist_available(uuid) from public, anon, authenticated, service_role;

create or replace function public.receptionist_assert_bot(p_chat bigint)
  returns void
  language plpgsql
  stable
  set search_path = ''
as $$
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  if p_chat is null or p_chat <= 0 then
    raise exception 'Только личная переписка с ботом' using errcode = '22023';
  end if;
end;
$$;
revoke all on function public.receptionist_assert_bot(bigint) from public, anon, authenticated, service_role;


-- 5. RPC бота (только bot_worker; центр — из живой связи, Р2) ---------------------------------------------

-- Карточка перед согласием. Чат не создаётся (А-14); отказ — единый.
create or replace function public.receptionist_open(p_chat bigint, p_slug text)
  returns jsonb
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_center public.centers;
begin
  perform public.receptionist_assert_bot(p_chat);
  select * into v_center from public.centers c
   where c.slug = p_slug and c.deleted_at is null;
  if not found or not public.receptionist_available(v_center.id) then
    return jsonb_build_object('available', false);
  end if;
  return jsonb_build_object('available', true, 'center_name', v_center.name);
end;
$$;

-- Согласие: закрывает живой ИИ-чат этого Telegram-чата с любым центром и
-- открывает новый (одна транзакция, Р2).
create or replace function public.receptionist_consent(p_chat bigint, p_slug text)
  returns jsonb
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center public.centers;
  v_old    public.receptionist_chats;
  v_id     uuid;
begin
  perform public.receptionist_assert_bot(p_chat);
  select * into v_center from public.centers c
   where c.slug = p_slug and c.deleted_at is null;
  if not found or not public.receptionist_available(v_center.id) then
    raise exception 'ИИ-администратор центра сейчас недоступен' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('receptionist_chat:' || p_chat::text, 0));

  v_old := public.receptionist_live_chat(p_chat);
  if v_old.id is not null then
    update public.receptionist_chats set state = 'closed' where id = v_old.id;
  end if;
  -- Все открытые связи этого Telegram-чата — закрыть (в том числе к чату,
  -- который сотрудник уже закрыл): живая связь одна (Р2).
  update public.receptionist_chat_links set closed_at = now()
   where telegram_chat_id = p_chat and closed_at is null;

  insert into public.receptionist_chats (center_id) values (v_center.id) returning id into v_id;
  insert into public.receptionist_chat_links (receptionist_chat_id, center_id, telegram_chat_id)
  values (v_id, v_center.id, p_chat);

  return jsonb_build_object('center_name', v_center.name);
end;
$$;

-- Шлюз хода (Р1): сообщение родителя, лимиты, резерв, контекст для модели.
create or replace function public.receptionist_begin(p_chat bigint, p_tg_message_id bigint, p_text text)
  returns jsonb
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat     public.receptionist_chats;
  v_text     text := left(btrim(coalesce(p_text, '')), 4000);
  v_limit    integer;
  v_used     integer;
  v_hour     integer;
  v_turn     uuid;
  v_center   public.centers;
  v_history  jsonb;
begin
  perform public.receptionist_assert_bot(p_chat);
  -- Ревью SQL п.7: тот же замок чата, что у consent/stop/handoff — проверка
  -- дубля апдейта и состояния чата честные.
  perform pg_advisory_xact_lock(hashtextextended('receptionist_chat:' || p_chat::text, 0));
  -- А-3: живая заметка специалиста важнее ИИ-чата — текст уходит в заметку,
  -- а не в модель и не в переписку центра.
  if exists (select 1 from public.bot_pending_actions a
              where a.chat_id = p_chat and a.consumed_at is null and a.expires_at > now()) then
    return jsonb_build_object('status', 'pending_note');
  end if;
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null then
    return jsonb_build_object('status', 'no_chat');
  end if;
  if v_text = '' then
    return jsonb_build_object('status', 'empty');
  end if;

  -- Повтор апдейта Telegram не пишется и не платится второй раз (А-9).
  if p_tg_message_id is not null and exists (
    select 1 from public.receptionist_messages m
     where m.receptionist_chat_id = v_chat.id and m.role = 'parent' and m.tg_message_id = p_tg_message_id) then
    return jsonb_build_object('status', 'duplicate');
  end if;

  begin
    insert into public.receptionist_messages (center_id, receptionist_chat_id, role, text, tg_message_id)
    values (v_chat.center_id, v_chat.id, 'parent', v_text, p_tg_message_id);
  exception when unique_violation then
    return jsonb_build_object('status', 'duplicate');
  end;

  -- Ревью SQL п.3: брошенный ход (бот упал между begin и finish) — failed,
  -- иначе резерв держал бы месячный лимит до конца месяца.
  update public.receptionist_turns set status = 'failed', finished_at = now()
   where receptionist_chat_id = v_chat.id and status = 'running' and created_at < now() - interval '5 minutes';

  -- Разговор ведёт сотрудник — бот молчит; стойке — уведомление (Р9).
  if v_chat.state = 'handed_off' then
    if not exists (
      select 1 from public.events e
       where e.center_id = v_chat.center_id and e.type = 'receptionist.parent_message'
         and e.payload ->> 'receptionist_chat_id' = v_chat.id::text
         and e.created_at > now() - interval '15 minutes') then
      perform public.emit_event_unchecked('receptionist.parent_message',
        jsonb_build_object('center_id', v_chat.center_id, 'receptionist_chat_id', v_chat.id), v_chat.center_id);
    end if;
    return jsonb_build_object('status', 'handed_off');
  end if;

  -- Центр перестал быть доступен посреди разговора — человеку, без модели (А-12).
  if not public.receptionist_available(v_chat.center_id) then
    perform public.receptionist_handoff_internal(v_chat, 'unavailable');
    return jsonb_build_object('status', 'unavailable');
  end if;

  -- Лимиты под замком центра (Р1, А-2): месячный лимит бота и часовой потолок.
  perform pg_advisory_xact_lock(hashtextextended('center_limit:' || v_chat.center_id::text, 0));
  begin
    v_limit := public.plan_limit(v_chat.center_id, 'ai_receptionist_month');
  exception when sqlstate '23514' then
    v_limit := 0;
  end;
  select count(*) filter (where t.created_at >= date_trunc('month', now() at time zone public.center_timezone(v_chat.center_id))
                                                at time zone public.center_timezone(v_chat.center_id)),
         count(*) filter (where t.created_at > now() - interval '1 hour')
    into v_used, v_hour
    from public.receptionist_turns t
   where t.center_id = v_chat.center_id
     and (t.status = 'done' or (t.status = 'running' and t.created_at > now() - interval '5 minutes'));
  if (v_limit >= 0 and v_used >= v_limit) or v_hour >= 60 then
    perform public.receptionist_handoff_internal(v_chat, 'limit');
    return jsonb_build_object('status', 'limit');
  end if;

  insert into public.receptionist_turns (center_id, receptionist_chat_id)
  values (v_chat.center_id, v_chat.id) returning id into v_turn;

  select * into v_center from public.centers where id = v_chat.center_id;

  -- ADR-009 (7.12): только этот чат и не больше 6 сообщений.
  select coalesce(jsonb_agg(jsonb_build_object('role', x.role, 'text', x.text) order by x.created_at), '[]'::jsonb)
    into v_history
    -- Ревью SQL п.4: в модель — только родитель и ответы бота без цен;
    -- сообщения сотрудника (номера, имена) провайдеру не уходят.
    from (select m.role, m.text, m.created_at from public.receptionist_messages m
           where m.receptionist_chat_id = v_chat.id and m.text is not null
             and (m.role = 'parent' or (m.role = 'bot' and m.intent is distinct from 'pricing_question'))
           order by m.created_at desc limit 6) x;

  return jsonb_build_object(
    'status',      'ok',
    'turn_id',     v_turn,
    'center_name', v_center.name,
    'today',       public.center_today(v_chat.center_id),
    'timezone',    public.center_timezone(v_chat.center_id),
    'history',     v_history,
    'services', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'name', s.name, 'duration_min', s.duration_min)
                                           order by s.name), '[]'::jsonb)
                   from public.services s
                  where s.center_id = v_chat.center_id and s.is_active and s.deleted_at is null and s.kind = 'individual'),
    'teachers', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.full_name, 'booking_mode', t.booking_mode)
                                           order by t.full_name), '[]'::jsonb)
                   from public.teachers t
                  where t.center_id = v_chat.center_id and t.is_active and t.deleted_at is null
                    and t.booking_mode is distinct from 'closed')
  );
end;
$$;

-- Конец хода (Р1): не бросает — провайдер уже ответил. Ответ бота
-- записывается, только если разговор всё ещё у бота; вернёт false — бот не
-- отправляет ответ в Telegram (А-5: сначала запись, потом отправка).
create or replace function public.receptionist_finish(
  p_turn       uuid,
  p_reply      text,
  p_intent     text    default null,
  p_used_model boolean default false,
  p_model      text    default null,
  p_tokens_in  integer default 0,
  p_tokens_out integer default 0
)
  returns boolean
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_turn  public.receptionist_turns;
  v_rate  record;
  v_in    integer;
  v_out   integer;
  v_cost  integer := 0;
  v_ok    boolean := false;
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  select * into v_turn from public.receptionist_turns where id = p_turn for update;
  if not found or v_turn.status <> 'running' then
    return false;
  end if;

  -- Ниже — ни одного raise наружу: деньги уже потрачены.
  if p_used_model then
    select * into v_rate from public.ai_model_rates() m where m.model = p_model;
    v_in  := least(greatest(coalesce(p_tokens_in, 0), 0), 20000);
    v_out := least(greatest(coalesce(p_tokens_out, 0), 0), 2000);
    if found then
      v_cost := ceil((v_in::numeric * v_rate.in_tiyin_per_m + v_out::numeric * v_rate.out_tiyin_per_m) / 1000000)::integer;
    end if;
    insert into public.ai_usage (center_id, event_id, kind, model, tokens_in, tokens_out, cost_tiyin, rate_note)
    values (v_turn.center_id, null, 'receptionist', p_model, v_in, v_out, v_cost,
            case when v_rate.model is null then 'неизвестная модель — цена 0' end);
  end if;

  update public.receptionist_turns
     set status = case when p_used_model then 'done' else 'rule' end,
         model = p_model, tokens_in = coalesce(v_in, 0), tokens_out = coalesce(v_out, 0),
         cost_tiyin = v_cost, finished_at = now()
   where id = p_turn;

  if nullif(btrim(coalesce(p_reply, '')), '') is not null then
    begin
      insert into public.receptionist_messages (center_id, receptionist_chat_id, role, text, intent)
      values (v_turn.center_id, v_turn.receptionist_chat_id, 'bot', left(p_reply, 4000), left(p_intent, 64));
      v_ok := true;
    exception when sqlstate '22023' then
      v_ok := false;  -- сотрудник взял разговор, пока шёл вызов модели
    end;
  end if;
  return v_ok;
end;
$$;

-- Цены — только услуг с флажком (Р5). Суммы форматирует база.
create or replace function public.receptionist_prices(p_chat bigint)
  returns table (service_id uuid, name text, price text)
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats;
begin
  perform public.receptionist_assert_bot(p_chat);
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null or not public.receptionist_available(v_chat.center_id) then
    return;
  end if;
  return query
    select s.id, s.name, public.format_som(s.default_price_tiyin)
      from public.services s
     where s.center_id = v_chat.center_id and s.is_active and s.deleted_at is null
       and s.show_price_to_clients and s.default_price_tiyin is not null
     order by s.name;
end;
$$;

-- Окна — функцией витрины центра чата (Р6).
create or replace function public.receptionist_slots(
  p_chat bigint, p_service uuid, p_teacher uuid, p_from date default null, p_days integer default null
)
  returns table (teacher_id uuid, starts_at timestamptz, ends_at timestamptz)
  language plpgsql
  stable
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats;
  v_slug text;
begin
  perform public.receptionist_assert_bot(p_chat);
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null or not public.receptionist_available(v_chat.center_id) then
    raise exception 'Запись через ИИ-помощника сейчас недоступна — напишите «администратор»' using errcode = '22023';
  end if;
  select c.slug into v_slug from public.centers c where c.id = v_chat.center_id;
  return query select * from public.booking_free_slots(v_slug, p_service, p_teacher, p_from, p_days);
end;
$$;

-- Заявка — функцией витрины (Р6): лимит удержания 0115, лимиты телефона и
-- центра, событие booking.requested. Связь заявки с чатом.
create or replace function public.receptionist_book(
  p_chat bigint, p_service uuid, p_teacher uuid, p_starts_at timestamptz,
  p_child text, p_parent text, p_phone text
)
  returns uuid
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats;
  v_slug text;
  v_id   uuid;
begin
  perform public.receptionist_assert_bot(p_chat);
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null or v_chat.state <> 'active' then
    raise exception 'Разговор ведёт администратор — он поможет с записью' using errcode = '22023';
  end if;
  if not public.receptionist_available(v_chat.center_id) then
    raise exception 'Запись через ИИ-помощника сейчас недоступна — напишите «администратор»' using errcode = '22023';
  end if;
  select c.slug into v_slug from public.centers c where c.id = v_chat.center_id;
  v_id := public.submit_booking_request(v_slug, p_service, p_teacher, p_starts_at, p_child, p_parent, p_phone);
  update public.receptionist_chats set booking_request_id = v_id where id = v_chat.id;
  return v_id;
end;
$$;

create or replace function public.receptionist_handoff_internal(p_chat public.receptionist_chats, p_reason text)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
begin
  -- Одно событие на переход: из active, под блокировкой строки.
  update public.receptionist_chats set state = 'handed_off'
   where id = p_chat.id and state = 'active';
  if found then
    perform public.emit_event_unchecked('receptionist.handoff',
      jsonb_build_object('center_id', p_chat.center_id, 'receptionist_chat_id', p_chat.id,
                         'reason', left(coalesce(p_reason, 'asked'), 32)), p_chat.center_id);
  end if;
end;
$$;
revoke all on function public.receptionist_handoff_internal(public.receptionist_chats, text) from public, anon, authenticated, service_role;

create or replace function public.receptionist_handoff(p_chat bigint, p_reason text default 'asked')
  returns boolean
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats;
begin
  perform public.receptionist_assert_bot(p_chat);
  perform pg_advisory_xact_lock(hashtextextended('receptionist_chat:' || p_chat::text, 0));
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null then
    return false;
  end if;
  perform public.receptionist_handoff_internal(v_chat, p_reason);
  return true;
end;
$$;

-- /stop и отвязка: живой ИИ-чат закрывается (А-11).
create or replace function public.receptionist_stop(p_chat bigint)
  returns boolean
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats;
begin
  perform public.receptionist_assert_bot(p_chat);
  perform pg_advisory_xact_lock(hashtextextended('receptionist_chat:' || p_chat::text, 0));
  v_chat := public.receptionist_live_chat(p_chat);
  if v_chat.id is null then
    return false;
  end if;
  update public.receptionist_chat_links set closed_at = now()
   where receptionist_chat_id = v_chat.id and closed_at is null;
  update public.receptionist_chats set state = 'closed' where id = v_chat.id;
  return true;
end;
$$;

-- Очередь ответов сотрудников к доставке (Р7). chat_id — только боту.
create or replace function public.receptionist_outbox_claim()
  returns table (message_id uuid, telegram_chat_id bigint, text text)
  language plpgsql
  security definer
  set search_path = ''
as $$
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  -- Ревью SQL п.2: захват с арендой на минуту (два прогона/инстанса не
  -- шлют одно и то же), счётчик попыток; после 5 неудач (бот заблокирован)
  -- сообщение помечается недоставленным и не держит голову очереди.
  update public.receptionist_messages
     set delivery_failed_at = now()
   where role = 'staff' and delivered_at is null and delivery_failed_at is null and delivery_attempts >= 5;
  return query
    with picked as (
      select m.id
        from public.receptionist_messages m
       where m.role = 'staff' and m.delivered_at is null and m.delivery_failed_at is null and m.text is not null
         and (m.delivery_claimed_at is null or m.delivery_claimed_at < now() - interval '1 minute')
       order by m.created_at
       limit 50
       for update skip locked
    ), claimed as (
      update public.receptionist_messages m
         set delivery_claimed_at = now(), delivery_attempts = m.delivery_attempts + 1
        from picked where m.id = picked.id
      returning m.id, m.receptionist_chat_id, m.text
    )
    select c.id, l.telegram_chat_id, c.text
      from claimed c
      join public.receptionist_chat_links l
        on l.receptionist_chat_id = c.receptionist_chat_id and l.closed_at is null;
end;
$$;

create or replace function public.receptionist_outbox_done(p_message uuid)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  update public.receptionist_messages set delivered_at = now()
   where id = p_message and role = 'staff' and delivered_at is null;
end;
$$;

-- Стирание текста старше 90 дней (Р8) — n8n по расписанию.
create or replace function public.receptionist_redact()
  returns integer
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_n integer;
begin
  if auth.uid() is not null then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  update public.receptionist_messages set text = null, redacted_at = now()
   where text is not null and created_at < now() - interval '90 days';
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.receptionist_open(bigint,text)',
    'public.receptionist_consent(bigint,text)',
    'public.receptionist_begin(bigint,bigint,text)',
    'public.receptionist_finish(uuid,text,text,boolean,text,integer,integer)',
    'public.receptionist_prices(bigint)',
    'public.receptionist_slots(bigint,uuid,uuid,date,integer)',
    'public.receptionist_book(bigint,uuid,uuid,timestamptz,text,text,text)',
    'public.receptionist_handoff(bigint,text)',
    'public.receptionist_stop(bigint)',
    'public.receptionist_outbox_claim()',
    'public.receptionist_outbox_done(uuid)',
    'public.receptionist_redact()'
  ] loop
    execute format('revoke all on function %s from public, anon, authenticated, service_role', f);
    execute format('grant execute on function %s to bot_worker', f);
  end loop;
end;
$$;


-- 6. RPC сотрудника (А-6) ---------------------------------------------------------------------------------

create or replace function public.receptionist_staff_chat(p_chat uuid)
  returns public.receptionist_chats
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center uuid := public.current_center();
  v_chat   public.receptionist_chats;
begin
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if not public.can_front_desk() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  if not public.center_writable(v_center) then
    raise exception 'Подписка центра истекла — доступно только чтение. Оплатите тариф в настройках центра'
      using errcode = 'PT402';
  end if;
  select * into v_chat from public.receptionist_chats c
   where c.id = p_chat and c.center_id = v_center and c.deleted_at is null
   for update;
  if not found then
    raise exception 'Разговор не найден' using errcode = '42704';
  end if;
  return v_chat;
end;
$$;
revoke all on function public.receptionist_staff_chat(uuid) from public, anon, authenticated, service_role;

create or replace function public.receptionist_take(p_chat uuid)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats := public.receptionist_staff_chat(p_chat);
begin
  if v_chat.state = 'active' then
    update public.receptionist_chats set state = 'handed_off' where id = v_chat.id;
  elsif v_chat.state = 'closed' then
    raise exception 'Разговор закрыт' using errcode = '22023';
  end if;
end;
$$;

create or replace function public.receptionist_return(p_chat uuid)
  returns void
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats := public.receptionist_staff_chat(p_chat);
begin
  if v_chat.state = 'handed_off' then
    update public.receptionist_chats set state = 'active' where id = v_chat.id;
  elsif v_chat.state = 'closed' then
    raise exception 'Разговор закрыт' using errcode = '22023';
  end if;
end;
$$;

create or replace function public.receptionist_reply(p_chat uuid, p_text text)
  returns uuid
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_chat public.receptionist_chats := public.receptionist_staff_chat(p_chat);
  v_text text := btrim(coalesce(p_text, ''));
  v_id   uuid;
begin
  if v_text = '' or char_length(v_text) > 4000 then
    raise exception 'Напишите ответ — до 4000 символов' using errcode = '22023';
  end if;
  -- Ответ сотрудника — значит, разговор ведёт он: бот замолкает.
  if v_chat.state = 'active' then
    update public.receptionist_chats set state = 'handed_off' where id = v_chat.id;
  end if;
  perform set_config('logocrm.receptionist_staff', '1', true);
  insert into public.receptionist_messages (center_id, receptionist_chat_id, role, text)
  values (v_chat.center_id, v_chat.id, 'staff', v_text)
  returning id into v_id;
  perform set_config('logocrm.receptionist_staff', '', true);
  return v_id;
end;
$$;

do $$
declare
  f text;
begin
  foreach f in array array[
    'public.receptionist_take(uuid)',
    'public.receptionist_return(uuid)',
    'public.receptionist_reply(uuid,text)'
  ] loop
    execute format('revoke all on function %s from public, anon, service_role', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end;
$$;


-- 7. События стойке (Р9) --------------------------------------------------------------------------------

insert into public.notification_event_types (event_type, description, audience, subject_required, channels, mandatory) values
  ('receptionist.handoff',        'ИИ-администратор передал разговор сотруднику',      'center', false, array['telegram', 'whatsapp_link'], false),
  ('receptionist.parent_message', 'Новое сообщение в разговоре, который ведёт сотрудник', 'center', false, array['telegram', 'whatsapp_link'], false)
on conflict (event_type) do nothing;

insert into public.message_templates (center_id, event_type, channel, text) values
  (null, 'receptionist.handoff', 'telegram',
   'ИИ-администратор передал разговор с родителем {why}. Откройте «Заявки → Чаты ИИ» в CRM.'),
  (null, 'receptionist.handoff', 'whatsapp_link',
   'ИИ-администратор передал разговор с родителем {why}. Откройте «Заявки → Чаты ИИ» в CRM.'),
  (null, 'receptionist.parent_message', 'telegram',
   'Родитель написал в разговор, который ведёте вы. Откройте «Заявки → Чаты ИИ» в CRM.'),
  (null, 'receptionist.parent_message', 'whatsapp_link',
   'Родитель написал в разговор, который ведёте вы. Откройте «Заявки → Чаты ИИ» в CRM.');


-- 8. event_messages — тело 0109 + ветка ИИ-администратора (Р9) ---------------------------------------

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
    v_vars := jsonb_build_object('why', case v_event.payload ->> 'reason'
      when 'limit'       then '— закончился лимит ИИ-администратора'
      when 'unavailable' then '— ИИ-администратор сейчас недоступен'
      when 'unsure'      then '— бот не понял вопрос'
      else '— родитель попросил человека' end);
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


-- 9. Заборы readonly и экспорта -----------------------------------------------------------------------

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
    ('receptionist_chat_states', 'Р7 (0119): глобальный справочник без center_id, пишет только миграция')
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
    ('receptionist_turns',         'Ходы ИИ-администратора (0119 Р1): учёт лимита и расхода, не данные центра')
$$;

revoke all on function public.export_center_excluded_tables() from public, anon, authenticated, service_role;

create or replace function public.export_center_tables()
  returns table (table_name text)
  language sql
  immutable
  set search_path = ''
as $$
  values
    ('attendance'), ('attendance_statuses'), ('booking_requests'), ('cash_counts'), ('cash_transfers'), ('center_modules'),
    ('diagnostic_clinical_forms'), ('diagnostic_referrals'), ('diagnostics'), ('discount_reasons'),
    ('exercise_library'),
    ('expense_categories'), ('expenses'), ('financial_periods'), ('funnel_events'),
    ('goal_progress'), ('goal_stages'), ('goals'), ('group_students'), ('groups'),
    ('homework'), ('homework_exercises'), ('installment_plans'), ('installments'),
    ('lesson_debt_covers'), ('lesson_debt_writeoffs'),
    ('lesson_note_goal_scores'), ('lesson_notes'), ('makeup_bookings'), ('makeup_credits'), ('makeup_policies'), ('lesson_participants'), ('lessons'),
    ('memberships'), ('message_templates'), ('monthly_reports'), ('payers'),
    ('payment_sources'), ('payment_voids'), ('payments'), ('platform_payments'), ('prosody_assessments'),
    ('reading_writing_assessments'), ('rooms'),
    ('salary_adjustments'), ('salary_runs'), ('services'), ('student_anamnesis'),
    ('student_articulation'), ('student_payers'), ('students'), ('subscription_freezes'),
    ('subscription_shortfall_writeoffs'),
    ('subscription_type_extra_services'), ('subscription_types'), ('subscriptions'), ('syllable_assessments'), ('teacher_rates'), ('teacher_work_hours'), ('teachers'),
    ('waitlist_entries'), ('receptionist_chats'), ('receptionist_messages')
$$;

revoke all on function public.export_center_tables() from public, anon, service_role;
grant execute on function public.export_center_tables() to authenticated;
