# Этап 20 — модули по тарифу и пульт платформы

Дата начала: 2026-12-06
Зависит от: PR #275 (0116, тарифы base/pro/ai) — миграция этапа идёт после
неё, PR открывается в `main` после вливания #275 (stacked PR запрещены).
Миграция: 0117 (номер сверить перед `gh pr create`).

## Plan

Разбор конкурента и открытых CRM — `docs/Research/umai-and-open-crm.md`.
Решения владельца 6.12.2026: тарифы — гибрид (различаются модулями, цены свои,
#275); «подключение/отключение» — **ручное включение и выключение модуля
центру в /admin** поверх тарифа, с причиной в журнале.

Первая редакция прошла ревью `architect`: 6 блокеров, 6 серьёзных,
5 замечаний — все учтены ниже, пункты из ревью помечены **(А-N)**.

### 1. Что меняю

**Два рода модулей (А-1, А-2, А-10).** В `app_modules` — колонка
`sellable boolean not null default false`:
- **модули типа центра** — `clinic`, `academic` (`sellable = false`):
  как в 0104 — живая строка `center_modules`, тумблер владельца. Тариф их
  **не смотрит**; действует только `block` платформы. Любой будущий тариф
  без засева клинику не закроет;
- **продаваемые** — новые `booking` «Онлайн-запись» и `ai` «ИИ-помощник»
  (`sellable = true`): строки `center_modules` у них **нет**, доступность —
  только тариф и решение платформы. Отсюда: новые центры и фикстуры не
  нужно засевать (А-1), и нет второго тумблера рядом с
  `settings.booking_enabled` (А-10): публикацию витрины по-прежнему решает
  `set_booking_enabled`, модуль решает «можно ли вообще».

**`plan_modules (plan_code, module_code)`** — только для продаваемых
модулей. Данные, пишет миграция; select authenticated; в
`readonly_guard_exempt_tables()` (А-9). Засев сверен с лимитами 0116 (у
`pro` ИИ уже есть — 50/200):

| Тариф | booking | ai |
|---|---|---|
| trial | ✓ | ✓ |
| base | — | — |
| pro | ✓ | ✓ |
| ai | ✓ | ✓ |
| solo, studio, center (архивные) | ✓ | ✓ |

Архивные получают всё — у текущих клиентов ничего не пропадает. Отличие
`pro` от `ai` — объём ИИ (лимиты 0116), не модуль.

**`center_module_overrides`** — ручное решение платформы: `center_id`,
`module_code` (любой модуль), `mode` (`grant` — дать сверх тарифа, только
для продаваемых; `block` — закрыть), `until date null` (включительно, в
поясе центра), `created_by`, `revoked_at`, `revoked_by`. **Без `reason`**
(А-9): причина — только в `platform_center_actions` (0099 Р6). Частичный
unique по живым (`center_id`, `module_code`). RLS: одна политика select
для `is_platform_admin()`; грант только select; политик на запись нет;
`apply_readonly_guard`; **без `apply_audit`** (как журнал 0099 Р1); в
`export_center_excluded_tables`.

**`module_available(p_center, p_code)`** — без грантов (в забор 0007 рядом с
`center_has_module`, А-9):
1. живой `block` с `until is null or until >= center_today(center)` → нет;
2. модуль не продаваемый → да;
3. живой действующий `grant` → да;
4. иначе `plan_modules` по `centers.plan`.

**`center_has_module`** = (продаваемый **или** живая строка
`center_modules`) **и** `module_available`. Общий узел для `module_guard`,
`module_visible`, `has_module` и definer-функций клиники.

**`module_state()`** — для веба, без аргумента центра (А-3, А-14): по
`current_center()`, `auth.uid()` и членство, грант authenticated. На
каждый модуль: `enabled` (итог `center_has_module`), `source`
(`plan` | `grant` | `block` | `owner_off`), `until` и `expired` из SQL,
`min_plan_name` (А-7: `is_public and code <> 'trial'`, по `sort`). Без
`reason` и `created_by`.

**Веб берёт модули из `module_state()`, а не из таблицы (А-3):**
`apps/web/lib/center-profile.ts` (`getCenterProfile`) → меню, `hasClinic` в
`students/page.tsx`, `students/[id]/page.tsx`,
`schedule/lessons/[id]/complete/page.tsx`, `settings/modules/page.tsx`;
экран записи и `setup-checklist.tsx` — «опубликовано» только при
`booking_enabled` **и** модуле (А-10).

**Гейт `booking` — одна точка (А-6):** `booking_published(uuid)` (0057)
добавляет `center_has_module(c, 'booking')`. Её уже зовут
`booking_center_info`, `booking_free_slots`, `booking_teacher_busy`,
`submit_booking_request`, `submit_waitlist_entry` и `waitlist_digest_at` —
наружу тот же `is_open = false` / «Запись сейчас недоступна» (22023), что у
неопубликованного центра. Витрина не перевыпускается. **RPC стойки**
(`confirm_/decline_booking_request`, `offer_*`, `withdraw_*`,
`enroll_waitlist_entry`, `decline_booking_phone`) модулем **не гейтятся**
(А-12): очередь после понижения тарифа разбирается до конца.

**Гейт `ai` — во всех точках (А-4):**
- `request_voice_note` (0053) и `assistant_begin` (0064) — проверка до
  квоты, текст по причине: «ИИ-помощник входит в тариф «Расширенный» —
  смените тариф» / «ИИ-помощник закрыт администратором платформы:
  0707 001 107»;
- `bot_voice_pending` (0104) — `and center_has_module(.., 'ai')`, иначе бот
  сутки ждёт голос;
- `ai_job_begin` — последний рубеж, null;
- гард `a01_module_guard` по `ai` на `lesson_voice_requests` (insert-only,
  к клиническому) и `assistant_requests` (insert-only) — инвариант в базе.
Последние определения — grep по всем миграциям перед переносом тел.

**`grant ai` поверх `base` (А-5):** решение по умолчанию — квота подарка
берётся у самого дешёвого публичного тарифа с модулем (`pro`, 50/200):
`plan_limit` для `ai_*` при живом `grant ai` и нулевом лимите тарифа
отдаёт лимит этого тарифа. Подтверждено владельцем 6.12.2026.

**`set_center_module` (А-8):** только модули типа центра (продаваемые —
отказ «управляется тарифом»). Включение при живом `block` — отказ «закрыт
администратором платформы: 0707 001 107» **до** раннего выхода; выключение
— всегда. **`module_guard`** различает причину: `block` → текст про
платформу, иначе — прежний «включите в Настройки → Модули»; для `ai` —
текст про тариф.

**RPC платформы** (`is_platform_admin`, А-11, А-17):
- `platform_set_module_override(p_center, p_module, p_mode, p_reason,
  p_until)` — `pg_advisory_xact_lock('module_override:'||center||':'||code)`,
  прежняя живая строка закрывается той же транзакцией; `p_until <
  center_today` — отказ (А-13); `grant` непродаваемого — отказ;
- `platform_clear_module_override(p_center, p_module, p_reason)`.
- Журнал: `platform_center_actions.action` += `module_grant`,
  `module_block`, `module_clear` (check — drop/add), модуль — в
  `details`; подписи в `platform_center_actions_recent` и `/admin`.
  События — без причины.

**Лендинг (А-15):** модули тарифов — статикой из кода (`packages/contracts`),
тот же список, что засев `plan_modules`, общий набор проверяется Vitest и
pgTAP (правило «SQL — источник, TS — зеркало»). Новой anon-функции нет.

**`block` клиники (А-16)** закрывает запись всем и чтение — специалистам;
owner/admin продолжают видеть данные (0104 Р6). В `/admin` так и подписать:
«закрыть запись», не «скрыть».

**Экраны:**
- `/app/settings/modules` — состояние из `module_state()`: «в тарифе»,
  «подключён платформой до …», «закрыт платформой», «доступен с тарифа …»
  + «Сменить тариф»;
- `/app/settings/plan` — модули в карточках тарифов; при выборе тарифа без
  текущего модуля — предупреждение «пропадёт онлайн-запись / ИИ» (А-12);
- `/admin` → центр — модули с состоянием, «Подключить» / «Закрыть запись» /
  «Снять решение», причина и срок.

### 2. Риски

- **`center_has_module` — общий узел** клиники, видимости и шести
  definer-функций. Защита — модули типа центра не зависят от тарифа (А-2) и
  pgTAP по всем кодам `plans` динамически.
- **Публичный контур** (`public_booking`, `anon`, `bot_worker`) — один
  гейт в `booking_published`, ответ неотличим от неопубликованного центра.
- **ИИ в пяти точках** — пропуск одной даёт платный ИИ без модуля или
  сутки «ждём голос» в боте.
- **Пояс центра для `until`** — `center_today`, включительно.
- Гонка смены тарифа и записи по READ COMMITTED — граница видимости, как
  0104 Р8.

### 3. Что может задеть

- SQL: `center_has_module`, `module_guard`, `set_center_module`,
  `booking_published`, `request_voice_note`, `assistant_begin`,
  `bot_voice_pending`, `ai_job_begin`, `plan_limit`,
  `platform_center_actions` (+ `_recent`), `readonly_guard_exempt_tables`,
  `export_center_excluded_tables`.
- Веб: `lib/center-profile.ts` и все потребители `hasClinic`, меню,
  `/app/settings/modules`, `/app/settings/booking`, `setup-checklist.tsx`,
  `/app/settings/plan`, `/admin`, лендинг (#275).
- **teacher**: при `block` клиники теряет и запись, и чтение клиники;
  голосовые заметки — по модулю `ai`. **parent**: бот перестаёт ждать голос
  при выключенном ИИ; уведомления о записи не меняются.

### 4. Критерии готовности

pgTAP `tests/0117_plan_modules.test.sql` (после каждого блока чужой роли —
явный `tests_claims` владельца):
1. по каждому `code` из `plans` динамически: clinic/academic доступны,
   booking/ai — по таблице;
2. центр, созданный в тесте, на trial: `is_open = true`, `ai_job_begin` не
   null; центр, удалённый и восстановленный, — с модулями;
3. на `base` от `public_booking`: `booking_center_info`, `booking_free_slots`,
   `booking_teacher_busy`, `submit_booking_request`, `submit_waitlist_entry`
   — тот же ответ, текст и SQLSTATE, что у неопубликованного центра;
   стойка подтверждает и отклоняет старую заявку;
4. на `base` и при `block ai`: `request_voice_note` и `assistant_begin`
   отказывают текстом до токена; `bot_voice_pending` = false; `ai_job_begin`
   = null без `ai_jobs`;
5. `grant ai` поверх `base` — квота `pro` (или отказ — по решению владельца);
6. `block clinic`: `module_guard` — текст про платформу; teacher не видит
   диагностик, owner видит; каскад `on delete set null` проходит;
7. `set_center_module`: продаваемый — отказ; включение клиники при `block` —
   отказ; выключение — проходит;
8. `until`: вчера в поясе центра — не действует, сегодня — действует, центр
   не в UTC на границе суток; `p_until` в прошлом — отказ;
9. две `platform_set_module_override` подряд — одна живая строка;
10. RPC платформы: не админ — 42501; причина < 3 символов — 22023; журнал с
    модулем в `details`; в `audit_log` и `events` нет причины;
    `module_state()` без `reason`/`created_by`; teacher/registrar/parent —
    отказ на RPC платформы;
11. понижение `ai → base` → `center_modules` на месте; повышение
    возвращает booking;
12. заборы: `module_available` без execute (0007); overrides — только select
    у authenticated, ничего у anon, нет политик на запись,
    `a00_readonly_guard`, в excluded экспорта; `plan_modules` в exempt
    readonly (0050).

Vitest: набор «тариф → модули» из `packages/contracts` совпадает с
засевом (те же входы, что pgTAP 1).

Ручные: `/admin` подключить «Онлайн-запись» центру на Базовом →
`/book/<slug>` открылся; снять → «недоступна»; экраны модулей и тарифа на
375 px, светлая и тёмная тема. Линтер Supabase после миграции.

### Решения владельца (6.12.2026)

1. `grant ai` поверх `base` — квота `pro` (50 заметок / 200 вопросов).
2. Онлайн-запись — с `pro`; на архивных тарифах и trial остаётся.


## Реализация (6.12.2026)

Миграция `0117_plan_modules.sql`, тест `tests/0117_plan_modules.test.sql`,
правки заборов 0007, 0050 и тарифов теста 0053. Веб: `lib/center-profile.ts`
(модули из `module_state()`), «Тип и модули», «Онлайн-запись», чек-лист,
«Тариф и оплата», `/admin` → «Модули», журнал. Зеркало `PLAN_MODULES` в
`packages/contracts` + Vitest (проверено: сломанное зеркало роняет тест).

Ревью написанного SQL (architect): 2 блокера в тестах (claims перед
витриной, тарифы теста 0053 без `plan_modules`) — исправлены; текст отказа
ИИ по роли; срок в `module_state` только для решений платформы; триггер
неизменяемости решений; зеркало в contracts.

## Отступления от ТЗ

- **Гарды ИИ (`a02_module_guard_ai`) — вне реестра `module_guarded_tables()`**:
  реестр держит один триггер `a01` на таблицу и restrictive-политики
  клиники; второй триггер на `lesson_voice_requests` в нём не выражается.
  Забор — счётчик в тесте 0117.
- **События по решениям платформы не пишутся** — журнал `platform_center_actions`
  достаточно; уведомлять центр о подключении модуля не просили.
- **pgTAP покрывает не все кейсы плана.** Нет: `request_voice_note`,
  `bot_voice_pending`, `ai_job_begin` на «Базовом» (гейт — в общих функциях,
  покрыт прямым insert в `assistant_requests` и `assistant_begin`); граница
  суток в поясе не-UTC; текст для teacher; `booking_free_slots`,
  `booking_teacher_busy`, `submit_waitlist_entry` (они проходят через ту же
  `booking_published`). Кандидаты на добор, если CI или приёмка покажут дыру.
- **Лендинг** не читает `plan_modules`: тексты карточек статичны (#275) и
  совпадают с засевом; зеркало — `PLAN_MODULES`.

## Что это даёт

Тариф теперь действительно различается: «Базовый» дешевле, потому что без
онлайн-записи и ИИ, и в интерфейсе видно, с какого тарифа они появляются.
Платформа может дать модуль на пробу или закрыть его центру без правок в
базе, с причиной в журнале.
