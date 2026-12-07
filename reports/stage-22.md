# Этап 22 — ИИ-администратор в Telegram

Дата начала: 2026-12-07
Решения владельца 7.12.2026: ИИ-функции — первым ИИ-администратор в
Telegram, код — из готового открытого проекта; тариф «AI». По ревью:
в ИИ — текст сообщения без контактов (дополнение ADR-009 от 7.12); цены —
флажком на услуге; отдельный лимит бота; текст стирается через 90 дней.
Миграция: следующий свободный номер (на 7.12 — 0119; сверить перед PR).

Первая редакция прошла ревью `architect`: 6 блокеров, 7 серьёзных,
4 замечания — учтены ниже (пометки А-N).

## Источник кода

**WhatsApp Receptionist** — github.com/hiberius/whatsapp-receptionist, MIT,
Next.js 15.5 + Supabase + Claude. Переносим с атрибуцией
(`THIRD_PARTY_NOTICES.md`, шапки файлов):

| Их модуль | У нас |
|---|---|
| `src/server/ai/intent-router.ts` — 7 намерений, правила | `packages/core/src/receptionist/intent.ts`: намерения те же, слова — русские и кыргызские |
| `src/server/ai/llm-intent-classifier.ts` — ИИ с порогом 0,6 и откатом на правила | то же; провайдер OpenAI (ADR-009); тело запроса собирает функция в `packages/contracts` (Vitest держит состав, А-4) |
| `src/server/ai/booking-extractor.ts` — «в четверг после 5» → дата/время | словари — русские; `today` и пояс приходят из базы (А-15) |
| `filterSlotsByBookingRequest` | только сужение окон, полученных из базы; решает `submit_booking_request` (А-16) |
| `src/server/conversations/escalation.ts` — передача человеку | событие стойке + состояние чата в базе |

Не переносим: WhatsApp Cloud API, Stripe, ElevenLabs, Upstash, их схему БД.

## Plan

### 1. Модуль и тариф

- Продаваемый модуль `ai_admin` «ИИ-администратор»; `plan_modules`: `ai` и
  `trial`. Не действует и при `block` модуля `ai` (А-5): шлюз проверяет оба.
  Зеркало `PLAN_MODULES` в contracts.
- **Отдельный лимит** `ai_receptionist_month` в `plans.limits` (А-2): `ai` —
  1000, `trial` — 50, остальным — 0. Часовой потолок на центр — 60
  сообщений (константа в SQL). Ассистент сотрудников этот лимит не трогает.
- Списание — **за сообщение родителя, дошедшее до модели**; ответ по
  правилам (цена, часы, «позовите человека») не списывается. Один вызов
  модели на сообщение (ADR-009, дополнение 7.12).

### 2. Данные (0119)

- `receptionist_chats` — данные центра: `center_id`, `state`
  (`active` | `handed_off` | `closed`, lookup `receptionist_chat_states`),
  `consent_at not null` (строка создаётся **только после согласия**, А-14),
  `handed_off_at` (CHECK согласован с `state`), `last_message_at`,
  `booking_request_id` последней заявки. RLS: select owner/admin/registrar
  своего центра; **гранты только select** (А-10); readonly guard (А-12);
  `module_guard('ai_admin')` на insert (А-5); в экспорте центра.
- `receptionist_chat_links` — связь с Telegram, **не данные центра**
  (0071 Р16, А-9): `receptionist_chat_id`, `telegram_chat_id bigint > 0`;
  **частичный unique по `telegram_chat_id` для живых чатов** — один живой
  ИИ-чат на Telegram-чат (А-3). Без грантов, вне экспорта.
- `receptionist_messages`: `center_id`, `receptionist_chat_id` (составной FK
  с `center_id`), `role` (`parent` | `bot` | `staff`), `text`, `intent`,
  `tg_message_id` (unique для `parent` — повтор апдейта не платит дважды,
  А-9), `redacted_at`, `delivered_at` (для `staff`). Без `apply_audit` (А-11);
  гранты только select; readonly guard.
- **Триггеры-инварианты (А-5):**
  - переходы `active → handed_off → active`, `* → closed`, `closed` конечный;
  - сообщение `bot` — только при `state = 'active'` под блокировкой строки
    чата (сотрудник взял разговор — ответ модели не записывается);
  - любое сообщение — только при живом согласии; `staff` — только из RPC
    сотрудника (флаг сессии), не от `bot_worker`.
- `receptionist_turns` — попытки хода (резерв квоты, А-1): `center_id`,
  чат, `status` (`running` | `done` | `failed`), токены, цена.
- `services.show_price_to_clients boolean default false` — флажок владельца
  (А-7).

### 3. RPC бота (только `bot_worker`; `auth.uid() is null`, иначе 42501; `p_chat > 0`; А-10)

Центр **никогда** не приходит параметром — только из живой связи чата (А-3).

- `receptionist_open(p_chat, p_slug)` → карточка «согласие» или единый отказ
  «ИИ-администратор недоступен» (неизвестный slug = не опубликован = без
  модуля, А-14). Чат не создаёт.
- `receptionist_consent(p_chat, p_slug)` → закрывает живой ИИ-чат этого
  Telegram-чата с другим центром и создаёт новый (одна транзакция, А-3).
- `receptionist_begin(p_chat, p_tg_message_id, p_text)` — шлюз хода (А-1,
  А-12): живой чат, `state = active`, модуль `ai_admin` и `ai`,
  `booking_published` (в ней `center_writable` и модуль `booking`), часовой
  потолок и месячный лимит под `pg_advisory_xact_lock('center_limit:…')`,
  дубль `tg_message_id` → null. Пишет сообщение родителя и строку попытки
  (резерв). Отдаёт `today`, пояс, услуги и специалистов (без цен), последние
  N сообщений **этого** чата. При исчерпании лимита или недоступности —
  переводит чат в `handed_off` и отдаёт «передам администратору» без модели.
- `receptionist_finish(p_turn, p_reply, p_intent, tokens…)` — **не бросает**
  (как `assistant_finish`, 0064): пишет ответ бота (если `state` всё ещё
  `active`), расход в `ai_usage` по `ai_model_rates()`.
- `receptionist_prices(p_chat)` — цены только услуг с флажком, суммы
  форматирует база (А-7); фиксированный список полей держит pgTAP.
- `receptionist_slots(p_chat, p_service, p_teacher, p_from, p_to)` → вызов
  `booking_free_slots(slug, …)` центра чата — те же обрезки и горизонт без
  копии (А-8). Специалист в режиме `any` → «запишу в лист ожидания» или
  передача человеку.
- `receptionist_book(p_chat, p_service, p_teacher, p_starts_at, p_child,
  p_parent, p_phone)` → `submit_booking_request(slug, …)`: лимит удержания
  0115, лимиты по телефону и центру, событие `booking.requested`; связь
  заявки с чатом. Телефон — из `request_contact`. «Время заняли» → бот
  заново показывает окна, без автоповтора.
- `receptionist_handoff(p_chat, p_reason)` — одно событие на переход (А-13).
- `receptionist_outbox_claim()` / `receptionist_outbox_done(p_message)` —
  ответы сотрудников к доставке: бот забирает их сам раз в 10 с (А-6);
  `chat_id` не попадает в `events`.
- `receptionist_redact()` — стирание текста старше 90 дней (`text = null`,
  `redacted_at`), зовёт n8n по расписанию (А-11).
- `bot_unlink_telegram` / `/stop` закрывает живой ИИ-чат (А-11).

### 4. RPC сотрудника (`authenticated`, `can_front_desk()`, `center_writable`; А-6)

`receptionist_take(p_chat_uuid)`, `receptionist_return(p_chat_uuid)`,
`receptionist_reply(p_chat_uuid, p_text)` (пишет `staff`, ставит в очередь
доставки). Уведомления стойке: передача, новое сообщение родителя в
`handed_off`, чат без ответа 15 минут (А-6, А-13).

### 5. Событие `receptionist.handoff` (А-13)

Строка `notification_event_types` и шаблон; ветка в `event_messages` —
перевыпуск от последнего определения (grep; на 7.12 — 0109); получатели —
`notification_front_desk_targets`; в `payload` нет текста сообщений; повтор
передачи того же чата — без второго события (частичный unique).

### 6. Бот (`apps/tg-bot`, без новых зависимостей)

- Маршрутизация текста (А-3): живой `bot_pending_actions` (заметка
  специалиста) **важнее** ИИ-чата; только личные чаты (`chat.type =
  'private'`); ветка `/start ask_<slug>` — до `link_telegram`, как `voice_`.
  `ask_` + slug ≤ 64 символа `[A-Za-z0-9_-]`.
- Ход: `begin` → правила → (при неуверенности) один вызов OpenAI → `finish`
  → отправка в Telegram. Сначала запись в базу, потом отправка (А-5).
- Ключ `OPENAI_API_KEY` — у бота на Railway (вписывает владелец).

### 7. Веб

`/app/bookings` → «Чаты ИИ»: переписка, «Взять разговор», ответ, «Вернуть
боту». `/app/settings/services` — флажок «показывать цену клиентам».
`/app/settings/booking` — ссылка на бота. `ai_usage_summary`/лимиты — вид
расхода «бот» отдельно (А-17).

### 8. Риски

- Модель придумывает цену/окно — цифры только из RPC; ответ с суммой,
  которой нет в данных центра, бот не отправляет (передача человеку).
- ПД детей в OpenAI — граница ADR-009 (7.12), Vitest на состав запроса.
- Спам — отдельный лимит, часовой потолок, правила до модели.
- **Бот на Railway не оплачен** — на проде этап не заработает до оплаты.

### 9. Критерии готовности

pgTAP `tests/0119_receptionist.test.sql`:
- модуль: `ai_admin` у `ai`/`trial`/`grant`; `block` `ai` или `ai_admin`
  останавливает ход; insert чата без модуля — PT403 от триггера;
- доступ: каждая `receptionist_*` бота — только `bot_worker` (ACL), с
  сессией — 42501, `p_chat <= 0` — отказ; `authenticated` без записи в новые
  таблицы; RPC сотрудника — только front desk своего центра;
- изоляция: второй центр через согласие закрывает первый; контекст не
  отдаёт сообщения прежнего центра; центр — из связи, не из параметра;
  `telegram_chat_id` не виден admin/registrar и не в экспорте;
- состояния: `bot` при `handed_off` — отказ триггера; до согласия — нет
  строк; запрещённые переходы; `bot_worker` не пишет `staff`;
- квота: отдельный лимит и часовой потолок; резерв `running` учитывается;
  `finish` после превышения не падает и пишет расход; повтор
  `tg_message_id` не тратит; исчерпание → `handed_off` без модели;
- запись: та же заявка, что с витрины (лимит 0115, телефон, центр), связь с
  чатом, ветка `any`, «время заняли»;
- цены: только с флажком, список полей фиксирован;
- RLS: teacher/parent/finance/чужой центр — 0 строк; registrar читает;
- хранение: `redact` стирает только старше 90 дней; на сообщениях нет аудита;
- уведомления: одно событие на передачу, получатели — стойка, без текста;
- заборы: readonly 0050, экспорт, 0007, 0079, 0113.

Vitest: состав тела запроса к OpenAI; маршрутизация (заметка важнее ИИ);
классификатор на правилах и извлечение дат на русском при заданных `today`
и поясе — портированные наборы фраз.

Ручные: разговор с ботом на проде после оплаты Railway — цена (с флажком и
без), запись на окно, «позовите человека», ответ сотрудника из «Чатов ИИ».
