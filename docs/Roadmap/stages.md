# Этапы

Источник истины по плану работ. Архитектор пишет этапы, агент идёт по файлу
сам, владелец ставит `✅` после приёмки кликом.

Формат этапа: **Промт** (что делать), **Чек-лист** (что проверить кликом),
**Ручные шаги** (что владелец делает сам — секреты, тумблеры, prod).

**Перед UI-частью этапа — открой макет из `docs/Design/screens`.** Если его
там нет, сгенерируй экран в Stitch по описанию из промта этапа, сохрани
скриншот и ссылку, и только потом пиши код. HTML из Stitch не копируется:
переносятся структура и токены на shadcn/ui — [ADR-007](../Decisions/ADR-007-design-source.md).

## Перед этапом

Первое, что появляется на этапе, — не миграция, а раздел **Plan** в
`reports/stage-N.md`. Пока его нет, код не пишется.

В Plan четыре части:

1. **Что меняю** — поимённо: таблицы и колонки, функции и их сигнатуры,
   роуты и экраны. Не «расписание», а `lessons`, `create_lesson_series`,
   `/app/schedule`.
2. **Риски** — что в этом списке я понимаю хуже всего и где вероятнее
   ошибиться.
3. **Что может задеть** — существующие таблицы, политики, функции и экраны,
   которые меняются или начинают вести себя иначе. Отдельной строкой —
   что ломается у ролей `teacher` и `parent`: их права проверяются реже
   всего, а стоят дороже всего.
4. **Критерии готовности** — по каким проверкам этап считается закрытым.
   Это то же самое, что чек-лист этапа, но своими словами и с номерами
   pgTAP-кейсов.

Plan — это ровно тот документ, который CLAUDE.md требует показать субагенту
`architect` перед миграцией. Правки после ревью вносятся в Plan, а не
держатся в голове: отчёт этапа потом пишется поверх того же файла, и видно,
что было задумано и что из этого поехало.

Номер миграции берётся **в момент начала этапа** — по факту содержимого
`packages/db/supabase/migrations`, а не по номеру из промта ниже. Промты
писались заранее, параллельные PR уже дважды занимали номер раньше (0013 и
0014), и файл с занятым номером стоит переименования всех ссылок на него.

## Модель и effort

На чём работать. Выбирается по цене ошибки, а не по размеру задачи:
миграцию на двадцать строк правит следующая миграция, а не редактор.

| Что делаем | Модель и усилие |
|---|---|
| Раздел **Plan** (выше) | `opusplan` |
| Миграция, RLS, pgTAP | `opus`, effort `xhigh` |
| Всё остальное: UI, server actions, `packages/core`, документация | `sonnet`, effort `high` |
| Мелочи: правка текста, переименование, комментарий | effort `medium` |
| Разбор красного CI | `opus`, effort `xhigh` |
| `max` | не использовать |

Почему именно так. Схема и права — единственное место, где ошибку не
видно ни глазами, ни тестом, если тест писал тот же, кто ошибся: `NULL not
in ('owner','admin')` выглядит рабочей проверкой и молча пропускает всех.
Красный CI в том же ряду: разбор требует держать в голове разом миграции,
тесты, фикстуры и чужие ветки — на экономии здесь уже терялись часы
(дубль номера миграции, RLS, отдавшая тесту NULL вместо строки).

## Контекст

- **Внутри этапа при заполнении контекста больше 60% — `/compact`.** Не
  дожидаясь предела: сжатие на 90% теряет ровно те детали, ради которых
  этап и начинался.
- **После записи `reports/stage-N.md` — `/clear`.** Отчёт и есть точка
  передачи: всё, что нужно следующему этапу, уже в нём, в `stages.md` и в
  `docs/`. Тянуть дальше историю предыдущего этапа — тянуть и его
  неактуальные решения.

## Definition of Done

Этап закрыт, когда верно всё перечисленное. Пункт, который не применим
(этап без UI, этап без новых таблиц), отмечается в отчёте словом «не
применимо» и причиной — молча пропускать нельзя.

- [ ] **Миграция + pgTAP.** Инвариант — констрейнт или триггер, не проверка
      в функции (CLAUDE.md). Каждый новый инвариант — с тестом.
- [ ] **Core-логика + Vitest.** Расчёты (деньги, даты, остатки) живут в
      `packages/core` и покрыты тестами на граничных значениях, а не только
      на счастливом пути.
- [ ] **RLS проверен под каждой ролью.** Отдельный pgTAP-кейс на `owner`,
      `admin`, `teacher`, `parent` — и на «чужой центр». Проверяется не
      только «видит своё», но и «не видит чужое»: второе ломается тише.
- [ ] **zod-валидация.** Схемы входа в `packages/contracts`, один и тот же
      разбор на клиенте и на сервере.
- [ ] **Обработка ошибок.** Новые коды и констрейнты разобраны в
      `apps/web/lib/errors.ts` — единственном месте, где ошибки Postgres
      превращаются в русский текст. Компоненты ошибки не парсят.
- [ ] **Loading и empty states.** У каждого нового экрана есть состояние
      загрузки и состояние «ещё ничего нет» с подсказкой, что сделать.
- [ ] **Мобильный вид проверен на preview.** Именно открыт на узкой ширине,
      а не «свёрстано на flex, значит поедет».
- [ ] **Строки интерфейса — не в JSX.** Начиная с этапа 3 новый текст
      кладётся в `apps/web/messages/ru.json` и берётся оттуда по ключу.
      Русский остаётся единственным языком; смысл в том, чтобы к моменту
      кыргызского и английского (Backlog) не выковыривать строки из ста
      компонентов. Экраны этапов 3–5 написаны до этого правила — их строки
      переезжают вместе с ближайшей правкой самого экрана, отдельной
      задачи на разовый перенос нет.
- [ ] **Документация дополнена строками этапа:** `docs/Database.md` (новые
      таблицы, политики, функции), [`docs/BUSINESS_RULES.md`](../BUSINESS_RULES.md)
      (правила, которые теперь держит база),
      [`docs/FEATURE_MATRIX.md`](../FEATURE_MATRIX.md) (кто что видит и
      может), ADR — если по дороге принято решение, которое переживёт этап.
- [ ] **CHANGELOG.** Запись в `docs/CHANGELOG.md` по Keep a Changelog.

| Этап | Что | Статус |
|---|---|---|
| 0 | Фундамент: тенант, роли, RLS, аудит, outbox | ✅ |
| 1 | Сотрудники и приглашения | ✅ |
| 2 | Ученики и плательщики | ✅ |
| 3 | Расписание | ✅ |
| 4 | Посещения и абонементы | ✅ |
| 5 | Финансы и зарплата | ✅ |
| 6 | Telegram-бот и n8n | ✅ |
| 7 | Клиника: диагностика, цели, ДЗ, AI-резюме | ✅ |
| 8 | SaaS: тарифы, лимиты, онбординг, prod | ⬜ |
| 9 | Речевая карта: цели из диагностики, печать для школы и ПМПК | ⬜ |
| 10 | Погашение долга за занятия | ✅ |
| 11 | Уведомления: по часам центра, долг, срок, отметка, расписание | ⬜ |
| 12 | Родитель в боте по ссылке с карточки плательщика | ⬜ |
| 13 | Тип центра, модули и словарь | ✅ |
| 14 | Отработки пропусков | ✅ |
| 15 | Абонемент на несколько услуг | ✅ |
| 16 | Штраф за пропуск | ✅ |
| 17 | «Учёба»: уровни групп и оценки | 🟡 |
| 19 | Онлайн-запись: свободные окна и лист ожидания | ✅ |
| 20 | Модули по тарифу и пульт платформы ([отчёт](../../reports/stage-20.md)) | ✅ |
| 21 | Импорт учеников из Excel и CSV ([отчёт](../../reports/stage-21.md)) | ✅ |
| 22 | ИИ-администратор в Telegram ([отчёт](../../reports/stage-22.md)) | 🟡 |
| 23 | Пульт владельца: здоровье центров ([отчёт](../../reports/stage-23.md)) | 🟡 |
| 24 | Сигналы как в топовых CRM: «Могут уйти» и недовольный родитель ([отчёт](../../reports/stage-24.md)) | 🟡 |

---

## Этап 0 — фундамент ✅

Отчёт: [reports/stage-0.md](../../reports/stage-0.md) — не писался, этап шёл
до введения формата отчётов. Итог в [CHANGELOG](../CHANGELOG.md).

## Этап 1 — сотрудники и приглашения ✅

## Этап 2 — ученики и плательщики ✅

---

## Общие правила для агента

Действуют на каждом этапе:

- Перед началом прочитать `docs/Architecture.md`, `docs/Database.md`, все `docs/Decisions/*`, отчёт предыдущего этапа.
- Схема — только файлами миграций по конвенции из `docs/Database.md`. MCP — только чтение.
- Слои в порядке: миграция → pgTAP → `packages/core` (+Vitest) → `packages/contracts` → repo/actions → UI → `docs/Database.md`, `CHANGELOG`, ADR при решениях.
- Все тексты на русском. Деньги — integer в тыйынах. Никаких DELETE — `deleted_at`.
- Каждое бизнес-событие — `emit_event`. Типы событий — в `packages/contracts/events.ts`.
- В конце этапа: PR, дождаться CI и deploy-staging, пройти чек-лист кликом, записать `docs/Roadmap/reports/stage-N.md` по TEMPLATE (обязательно «Отступления от ТЗ» и «Что это даёт»).
- Останавливаться только на пунктах «Требует пользователя».

---

## Этап 3 — Расписание ✅

**Цель.** Админ создаёт занятия (индивидуальные и групповые), система не даёт накладок, препод видит только свои.

**Промт.**
```
Миграция 0006_schedule.sql:
1. rooms (кабинеты): id, center_id, name, capacity int default 1, is_active, + конвенции. apply_tenant_rls/apply_audit.
2. services (услуги): id, center_id, name, duration_min int not null default 45, default_price_tiyin int, kind text check in ('individual','group'), is_active. RLS/audit.
3. groups: id, center_id, name, service_id, teacher_id, room_id, max_students int, is_active. RLS/audit. group_students(group_id, student_id, joined_at, left_at) с RLS по центру группы.
4. lessons: id, center_id, service_id, teacher_id uuid not null, substitute_teacher_id, room_id, group_id (null = индивидуальное), student_id (для индивидуального), starts_at timestamptz not null, ends_at timestamptz not null, status text default 'planned' check in ('planned','done','cancelled'), cancel_reason text, series_id uuid (для повторов), notes, + конвенции. Check: (group_id is null) <> (student_id is null).
   EXCLUDE USING gist (teacher_id with =, tstzrange(starts_at, ends_at) with &&) where (deleted_at is null and status <> 'cancelled') — препод не может быть в двух местах. Аналогично для room_id и для student_id. Нужен btree_gist.
   RLS: tenant_admin; teacher_read_own: select если teacher_id = my_teacher_id() or substitute_teacher_id = my_teacher_id(); teacher_update_status: update только полей status/notes своих уроков (через отдельную функцию, не прямой update); parent_read: select уроков своих детей.
5. Расширить политику students.teacher_read_own_students: primary_teacher_id = my_teacher_id() OR exists(lessons где teacher_id = my_teacher_id() и student_id = students.id).
6. Функции: create_lesson_series(p jsonb) — создаёт повторяющиеся уроки по дням недели до даты, один series_id; cancel_lesson(id, reason); cancel_series_from(series_id, from_date, reason); substitute_teacher(lesson_id, new_teacher_id) → emit 'lesson.substituted'; teacher_vacation(teacher_id, from, to) — отмена уроков за период с reason 'vacation', emit 'teacher.vacation'.
7. События: lesson.created, lesson.cancelled, lesson.substituted, teacher.vacation.

pgTAP: накладка по преподу — исключение; накладка по кабинету — исключение; отменённый урок не блокирует слот; teacher видит только свои; teacher не может создать урок; родитель видит уроки только своих детей.

core: schedule.ts — generateSeriesDates(start, weekdays[], until, time), детект пересечений на клиенте для мгновенной подсказки. Тесты.

UI:
- /app/schedule — вид «Неделя» (колонки дни, строки полчаса) и «День». Фильтр по специалисту/кабинету. Клик по пустому слоту → Dialog создания: услуга, ученик или группа, специалист, кабинет, время, повтор (дни недели + до даты). При накладке — inline-ошибка с указанием, с чем пересекается.
- Клик по уроку → панель: детали, «Отменить» (причина), «Заменить специалиста», «Перенести» (drag-and-drop или смена времени).
- Для teacher — только свои уроки, только просмотр + кнопка «Провёл» / «Отменить» (через функцию).
- /app/settings/services, /app/settings/rooms, /app/groups — CRUD.
- Кнопка «Отпуск специалиста» в карточке teacher → teacher_vacation с предпросмотром списка отменяемых уроков.
- Меню: «Расписание» всем.
```

**Доработка.** Этап закрыт в объёме промта выше. Ниже — то, что добавлено к
плану после приёмки; идёт отдельной миграцией, номер — по факту каталога.

```
1. Статусы урока. Сейчас lessons.status знает три значения
   ('planned','done','cancelled'). Расширить до семи:
   planned    — создан, никто не подтверждал;
   confirmed  — родитель подтвердил (кнопка из напоминания, этап 6);
   arrived    — ребёнок пришёл, занятие идёт;
   done       — проведено;
   cancelled  — отменено заранее, слот свободен;
   no_show    — не пришёл без предупреждения (слот занят, деньги обычно
                списываются — решает статус посещения, не этот);
   rescheduled — перенесено, ссылка на новый урок.
   Менять check на lessons.status и всё, что на него смотрит: EXCLUDE-
   констрейнты (сейчас исключают только 'cancelled' — решить, освобождает
   ли слот 'rescheduled'), mark_lesson_status, подсчёт зарплаты
   (pays_teacher × lessons.status='done'), фильтры расписания.
   Переход между статусами — функцией, не прямым update: набор допустимых
   переходов сам по себе инвариант.

2. reassign_teacher(p_teacher_id, p_mode, p_new_teacher_id, p_from).
   Увольнение специалиста, у которого есть будущие уроки. Два режима:
   'transfer' — перевести на другого (проверить его накладки ДО записи, иначе
   EXCLUDE уронит половину переноса), 'cancel' — отменить с причиной.
   Сегодняшние и прошлые уроки не трогаются никогда: они уже в зарплате и в
   истории. Предпросмотр (сколько уроков, с какими накладками) — как у
   teacher_vacation. Событие teacher.reassigned.

3. Оптимистичная блокировка урока. Два администратора открыли один урок и
   правят время: сейчас побеждает тот, кто сохранил вторым, и первый об этом
   не узнаёт. Все функции правки урока принимают updated_at, который клиент
   прочитал, и отказывают с 40001, если строка успела измениться. Колонка и
   триггер moddatetime уже есть по конвенции (docs/Database.md) — нового в
   схеме только параметр функций и текст ошибки в errors.ts.

4. Запрет удаления кабинета с уроками. Архивация rooms сейчас не смотрит на
   будущие уроки в этом кабинете — отказывать, называя их количество.

pgTAP (edge cases, сверить с уже написанными — часть покрыта 0006):
- накладка по преподу, по ребёнку, по кабинету — три отдельных кейса;
- перенос серии: cancel_series_from с середины не трогает прошлые;
- отпуск: teacher_vacation отменяет ровно период, не шире;
- увольнение с будущими уроками: 'transfer' переносит и не создаёт накладок
  у принимающего; 'cancel' отменяет; прошлые уроки целы в обоих режимах;
- архивация кабинета с будущими уроками — исключение;
- два админа правят один урок: второй update с устаревшим updated_at — 40001.
```

**Чек-лист.**
1. Создать 2 услуги, 1 кабинет, 2 специалиста. Индивидуальный урок пн 10:00 → второй тому же преподу пн 10:30 (45 мин) → ошибка накладки с текстом.
2. Серия ср+пт до конца месяца → уроки созданы, один series_id. Отмена серии с середины → отменены только будущие.
3. Замена специалиста → под новым преподом урок виден, под старым — нет.
4. Отпуск специалиста на неделю → предпросмотр 3 урока → все cancelled, reason vacation, событие.
5. Под teacher: расписание только своё, «Провёл» работает, создать урок невозможно (UI и SQL).
6. Родитель (пригласить с role parent) видит уроки только своего ребёнка.

**Требует пользователя.** Нет.

---

## Этап 4 — Посещения и абонементы ✅

**Цель.** Отметка посещения одним кликом с автоматическим списанием, заморозка, долги, автопродление.

**Промт.**
```
Миграции 0008_subscriptions.sql и 0009_attendance.sql, плюс по итогам ревью:
0010_stage4_hardening.sql (изоляция калькуляторов, замороженные факты отметки,
coalesce в проверке роли) и 0011_role_guards.sql (тот же coalesce в девяти RPC
этапов 0–3 — их держит второй рубеж emit_event, но текст ошибки чужой).
Номера дальше сдвинуты на два.
1. attendance_statuses: id, center_id, code text, name text, color text, deducts_lesson bool, pays_teacher bool, counts_absence bool, notify_parent bool, is_default bool, sort int. RLS/audit. При create_center — seed 4 статуса: пришёл (deduct, pay), опоздал (deduct, pay), болел (no deduct, no pay, absence), прогул (deduct, pay, absence).
2. subscription_types: id, center_id, name, service_id, kind text check in ('lessons','period','unlimited'), lessons_count int, period_days int, price_tiyin int not null, is_active. RLS/audit.
3. subscriptions: id, center_id, student_id not null, payer_id not null, type_id, lessons_total int, lessons_used int default 0, price_tiyin int, lesson_price_tiyin int (расчётная = price/lessons, округление вниз), starts_at date, ends_at date, freeze_from date, freeze_to date, allow_negative bool default false, status text check in ('active','frozen','exhausted','expired','cancelled'), notes. RLS: admin; parent_read свои; teacher — не видит вообще.
4. attendance: id, center_id, lesson_id not null, student_id not null, status_id not null, subscription_id (что списали), marked_by, marked_at, comment. Unique(lesson_id, student_id). RLS: admin; teacher — select/insert/update на своих уроках (через функцию mark_attendance). audit.
5. Функция mark_attendance(lesson_id, student_id, status_code, comment): проверяет право (admin или teacher урока), выбирает активный абонемент ученика по услуге (ближайший к концу), если deducts_lesson — lessons_used+1, при lessons_used >= total → status exhausted; если абонемента нет и allow_negative у центра выключен — записывает attendance с subscription_id null и emit 'attendance.no_subscription'. Пометить lesson.status='done'. emit 'attendance.marked'. Массовая: mark_attendance_bulk(lesson_id, jsonb).
6. Функции: freeze_subscription(id, from, to) — сдвигает ends_at на длительность, status frozen, emit; unfreeze; transfer_remaining(from_sub, to_student) — перенос остатка; refund_calc(sub_id) → сумма возврата = остаток × lesson_price.
7. View student_balance: student_id, active_subscription_id, lessons_left, ends_at, debt_tiyin (сумма attendance без абонемента × цена услуги). Доступ admin + parent свои.
8. Триггер после mark_attendance: если lessons_left <= 2 → emit 'subscription.low_balance'; если 2 подряд counts_absence → emit 'student.absent_streak'.
9. События: attendance.marked, attendance.no_subscription, subscription.created, subscription.frozen, subscription.low_balance, subscription.exhausted, student.absent_streak.

pgTAP: teacher не видит subscriptions; mark_attendance чужого урока — исключение; списание уменьшает остаток; статус «болел» не списывает; freeze сдвигает ends_at; low_balance событие при остатке 2.

core: subscription.ts — lessonPrice, refundAmount, freezeShift, nextExpiry; тесты.

UI:
- В расписании: клик «Провёл» → панель отметки: для группы список учеников с кнопками статусов (цвета из attendance_statuses), для индивидуального — сразу статусы. Показывать остаток занятий рядом с именем, красным если 0.
- /app/students/[id] вкладка «Абонементы»: список, «Продать абонемент» (тип → цена подставляется, редактируемая), «Заморозить», «Перенести остаток», «Вернуть» (показывает расчёт). Вкладка «Посещения»: история.
- /app/settings/attendance-statuses и /app/settings/subscription-types — CRUD.
- /app/debts — список учеников с долгом/нулевым остатком, кнопки WhatsApp.
- Дашборд: карточки «Сегодня занятий», «Заканчиваются абонементы (≤2)», «Долги».
- Родитель: /app/my — дети, остаток, ближайшие занятия, история посещений.
```

**Доработка.** Требования к покрытию pgTAP, добавленные к плану после
приёмки. Часть уже держится констрейнтами и обработчиками (`subscriptions_
not_overdrawn`, `unique (lesson_id, student_id)`, ветка `unique_violation`
в `mark_attendance`, запрет отметки в дни заморозки из
`0015_freeze_state_unification.sql`) — сверить с написанными тестами и
дописать недостающее, а не заводить второй набор.

```
- Остаток не уходит в минус, пока у абонемента allow_negative = false.
  Проверять не только «лишняя отметка отбита», но и обратное: с
  allow_negative = true та же отметка проходит и остаток становится
  отрицательным — иначе тест зелёный и при случайно инвертированном флаге.
- Урок не списывается дважды. Два кейса, у них разные причины падения:
  (а) две строки attendance на пару (lesson_id, student_id) — отбивает
      unique-констрейнт;
  (б) mark_attendance, вызванная дважды подряд с тем же статусом (двойной
      клик, ретрай сети), — второй вызов идемпотентен: остаётся одна
      строка attendance и одно списание, не два.
- Отметка на замороженном абонементе — исключение 22023 с датой окончания
  заморозки в тексте, и строки attendance после отката не остаётся.
- Отметка на истёкшем (ends_at в прошлом) и на исчерпанном (остаток 0 без
  allow_negative) абонементе: занятие всё равно отмечается, но уходит в
  долг с subscription_id = null — «отметка не блокируется деньгами»
  (reports/stage-4.md). Это отдельный кейс от заморозки: там исключение,
  здесь молчаливый долг, и перепутать их легко.
```

**Чек-лист.**
1. Продать абонемент 8 занятий за 4 000 сом → lesson_price 500.00, остаток 8.
2. Отметить «пришёл» → остаток 7, lesson done. «Болел» → остаток не меняется. Два «прогул» подряд → событие absent_streak.
3. Заморозить на 7 дней → у абонемента на срок (period) ends_at +7; у абонемента на количество занятий (kind='lessons') ends_at не появляется вообще — двигать нечего (решение 11.09.2026, см. reports/stage-4.md). Статус состояния — вычисляемый (`subscription_state` = 'frozen' по диапазону дат), колонка `subscriptions.status` этого больше не хранит. Отметить посещение во время заморозки — исключение, только для нового списания.
4. Довести остаток до 2 → событие low_balance; до 0 → exhausted; отметить ещё → attendance без абонемента, долг в /app/debts.
5. Под teacher: отметка работает, `select * from subscriptions` → 0 строк, остаток в UI виден числом (через student_balance? — нет: teacher видит только «есть/нет абонемента», без сумм — проверить).
6. Под parent: /app/my показывает остаток своего ребёнка, чужого — нет.

**Требует пользователя.** Нет.

---

## Этап 5 — Финансы и зарплата ✅

**Цель.** Платежи, источники, замок месяца, расчёт зарплаты по проведённым занятиям.

**Промт.**
```
Миграция 0012_finance.sql:
1. payment_sources: id, center_id, name (наличные, Mbank, O!Dengi, Elcart, перевод), is_active, sort. Seed при create_center. RLS admin.
2. payments: id, center_id, payer_id not null, student_id, subscription_id, amount_tiyin int not null, source_id, paid_at timestamptz default now(), kind text check in ('payment','refund','correction'), comment, + конвенции. RLS admin only; parent — select свои. audit.
3. expenses: id, center_id, category text, amount_tiyin, paid_at, comment. RLS admin.
4. financial_periods: center_id, month date (первое число), closed_at, closed_by. Триггер на payments/expenses/attendance: запрет insert/update/delete если дата попадает в закрытый месяц (кроме kind='correction' с датой текущего месяца).
5. Расширить subscriptions: paid_tiyin int default 0; триггер на payments обновляет; status частичной оплаты в view.
6. installments (рассрочка): subscription_id, due_date, amount_tiyin, paid_at. Функция create_installment_plan(sub_id, n, first_date). Событие 'installment.due' — cron-функция помечает просроченные, emit.
7. teacher_rates: teacher_id, service_id (null = все), model text check in ('per_lesson','per_hour','percent_payment','per_student'), value int (тыйыны или проценты×100), valid_from. RLS admin; teacher — select свои.
8. salary_lines view/функция calc_salary(teacher_id, month): по attendance с pays_teacher=true и lessons.status='done', по ставке на дату; итог + детализация. salary_adjustments (бонус/штраф): teacher_id, month, amount_tiyin, reason.
9. Views: revenue_by_month, revenue_by_teacher, revenue_by_service, cash_by_source — admin only.
10. Функция close_month(month): проверки (нет уроков в planned за месяц), closed_at, emit 'period.closed'.
11. События: payment.received, payment.refunded, period.closed, salary.calculated, installment.due, installment.overdue.

pgTAP: teacher не видит payments; запись платежа в закрытый месяц — исключение; correction в открытый — ок; calc_salary считает только done + pays_teacher; parent видит свои платежи и не видит чужие.

core: salary.ts — модели расчёта, тесты на каждую; finance.ts — округления, частичная оплата.

UI:
- «Продать абонемент» из этапа 4 → сразу форма оплаты: сумма (по умолчанию полная), источник, дата; чекбокс «Рассрочка» → n платежей, даты.
- /app/finance: вкладки «Платежи» (таблица, фильтры, добавить платёж/возврат), «Расходы», «Рассрочки» (просроченные красным, WhatsApp), «Периоды» (замок месяца с предпросмотром незакрытых уроков).
- /app/salary: месяц → таблица по специалистам → раскрытие детализации → бонус/штраф → «Утвердить» (emit salary.calculated). Печать/PDF ведомости.
- /app/settings/teacher-rates — ставки.
- Дашборд admin: выручка месяц/план, касса по источникам, долги, рассрочки просроченные.
- Teacher: /app/my-salary — свой месяц, детализация, без чужих данных.
- Parent: /app/my → «Платежи» — история.
```

**Доработка.** Две новые роли и требования к покрытию pgTAP, добавленные к
плану после начала этапа.

```
1. Роли registrar и finance. До этого этапа они существуют только в
   docs/FEATURE_MATRIX.md как колонки — в схеме их нет:
   memberships.role и invitations.role ограничены check in
   ('owner','admin','teacher','parent').

   registrar — стойка/ресепшен: ученики, плательщики, расписание, посещения,
   абонементы, платежи и рассрочки. НЕ видит зарплаты и расходы — ни сумм,
   ни ставок: это данные о сотрудниках, а не о клиентах.
   finance — бухгалтер: платежи, расходы, зарплаты, периоды, отчёты. НЕ видит
   клинические данные (этап 7: diagnostics, goals, homework, lesson_notes) и
   не видит заметок к занятиям. Ученик для него — строка с ФИО и балансом.

   Главное, что придётся тронуть: apply_tenant_rls зашивает
   my_role() in ('owner','admin') в политику tenant_admin КАЖДОЙ таблицы
   (0004_staff.sql). Добавление ролей — это не «ещё одна политика», а правка
   процедуры и переприменение ко всем таблицам разом. Решить до миграции:
   расширять ли tenant_admin списком ролей или оставлять его владельцу с
   админом, а registrar/finance пускать отдельными политиками по таблицам.
   Второе многословнее, но не даёт бухгалтеру доступ к таблице, о которой
   на этапе 5 ещё никто не думал, — а таких таблиц впереди весь этап 7.

   Проверить заодно: invitations.role check, change_member_role (сейчас
   admin вправе назначать только 'teacher' — куда в этой лестнице встают
   две новые роли), FEATURE_MATRIX.md — колонки перестают быть планом.

2. pgTAP:
   - Зарплата не считается дважды. Уникальность на (teacher_id, month) у
     утверждённого расчёта: повторный approve_salary за тот же месяц тому
     же специалисту — исключение, а не вторая строка. Отдельным кейсом —
     что переутверждение после reopen_month возможно (иначе замок месяца
     станет ловушкой).
   - Возврат после отмены: отмена абонемента с остатком → payment kind
     'refund' на остаток × lesson_price, повторный возврат по тому же
     абонементу — исключение.
   - Частичная оплата: продажа на 4 000 с оплатой 2 000 → paid_tiyin 2 000,
     абонемент действует; доплата 2 000 → paid_tiyin 4 000 и ни тыйына
     сверх (переплата — отдельное решение, не молчаливое сложение).
   - Замок месяца: платёж датой закрытого месяца — исключение; kind
     'correction' текущим числом — проходит; close_month при незакрытых
     уроках в planned — исключение с их числом в тексте.
```

**Чек-лист.**
1. Продать абонемент 4 000, оплата 2 000 Mbank + рассрочка 2×1 000 → paid 2 000, 2 installments.
2. Ставка препода 300 сом/занятие → 5 «пришёл» + 1 «болел» → зарплата 1 500. Бонус 500 → 2 000. Под teacher — видит 2 000 и детализацию, /app/salary недоступна.
3. Закрыть прошлый месяц → добавить платёж датой прошлого месяца → ошибка; correction — ок.
4. Возврат по абонементу с остатком 3 → сумма = 3 × lesson_price, payment kind refund, subscription cancelled.
5. Просроченная рассрочка (дата вчера) → в списке красным, событие overdue.

**Требует пользователя.** Нет.

---

## Этап 6 — Telegram-бот и n8n ✅

**Цель.** События из outbox превращаются в сообщения. Родитель и специалист получают уведомления в Telegram.

**Промт.**
```
Миграция 0013_notifications.sql:
1. telegram_accounts: user_id, chat_id bigint unique, linked_at. Функция link_telegram(code) — привязка по одноразовому коду из бота.
2. message_templates: center_id, event_type, channel ('telegram','whatsapp_link'), text (с плейсхолдерами {child}, {date}, {left}), is_active. Seed дефолтных RU шаблонов при create_center: lesson.reminder, subscription.low_balance, student.absent_streak, installment.due, homework.assigned, lesson.summary.
3. notification_log: center_id, event_id, recipient_user_id, channel, status, sent_at, error. RLS admin.
4. Функция dispatch_events() — pg_cron каждую минуту: непрочитанные events → POST на n8n webhook (url в centers.settings или глобальный из vault), помечает processed_at. Ретрай 3 раза, потом status failed + emit 'event.failed'.
5. Cron-функции: lesson.reminder (за 18 ч до starts_at, emit по каждому уроку), daily_digest (08:00 по центру → emit 'digest.daily' с JSON: уроки сегодня, low_balance, долги, просроченные рассрочки).

apps/tg-bot (grammY, отдельный деплой, service_role key в env): /start <code> → link_telegram; /today — уроки специалиста; /balance — родителю остаток; inline-кнопки «Подтвердить приход» для родителя за день до урока (пишет lesson_confirmations). Webhook-режим.

n8n (экспорт JSON в /n8n): Router — по event.type → подпроцессы: notify (шаблон → подстановка → Telegram по chat_id получателей; если нет chat_id — записать в notification_log 'no_channel' и показать в UI кнопку WhatsApp deep-link), digest → owner/admin в Telegram, event.failed → тебе (владельцу платформы).

UI:
- /app/settings/notifications — шаблоны по событиям, вкл/выкл, предпросмотр.
- /app/settings/integrations — статус n8n webhook, «Привязать Telegram» (показать код для /start).
- В карточке плательщика: бейдж «Telegram привязан / не привязан», кнопка «Отправить приглашение в бот» (deep-link t.me/bot?start=code через WhatsApp).
- /app/notifications — лог отправок с ошибками.
```

**Чек-лист.**
1. Owner привязывает Telegram → /today отвечает списком.
2. Родитель привязывает → урок завтра → за 18 ч приходит напоминание с кнопкой «Подтвердить» → нажатие видно в карточке урока.
3. Остаток 2 → родителю сообщение по шаблону; шаблон отредактирован → следующее сообщение с новым текстом.
4. Убить n8n на 5 минут → события копятся с processed_at null → включить → все доставлены, ничего не потеряно.
5. 08:00 → owner получает дайджест.
6. Родитель без Telegram → в notification_log 'no_channel', в UI кнопка WhatsApp с подставленным текстом.

**Требует пользователя.** Создать бота через @BotFather (токен → секрет `TELEGRAM_BOT_TOKEN`); n8n webhook URL → секрет; деплой tg-bot (Railway/Fly/VPS с Hermes) — токены вводишь ты.

---

## Этап 7 — Клиника: диагностика, цели, ДЗ, AI-резюме ✅

**Статус.** Разрезано на три части 19.09.2026 (согласовано владельцем, см. `reports/stage-7.md`). 7a — клиническое ядро без ИИ (0036–0040, PR #77–#86). 7b — голос и ИИ на уровне базы (0041–0042), провайдер один — OpenAI. 7c — месячный отчёт (0043), уведомления по ДЗ (0045), видео к ДЗ решено вести через WhatsApp специалиста, Storage не нужен. Сверх плана: тренд по цели (0046), доставка резюме родителю и отказа диктовки специалисту (0047), панель заметок с «Утвердить» и экран отчёта за месяц (PR #103, #105). Живая приёмка 22.09.2026 пройдена владельцем целиком: голосовое → черновик с оценкой по цели (0048) → «Утвердить» → резюме родителю в Telegram (`sent` 08:05), отчёт за сентябрь родителю (`sent` 08:25). Подробности и находки — `reports/stage-7.md`, раздел «Живая приёмка 22.09.2026».

**Цель.** То, чего нет ни у одного конкурента СНГ: прогресс ребёнка и AI-резюме занятия из голосового.

**Промт.**
```
Миграция 0014_clinical.sql:
1. diagnostics: student_id, date, teacher_id, conclusion text, sounds jsonb (по звукам: {"р": "искажение", "л": "отсутствие"}), speech_areas jsonb (звукопроизношение/фонематика/лексика/грамматика/связная речь — уровень 1–5), attachments jsonb, + конвенции. RLS: admin + teacher своих учеников (через ту же политику, что students) + parent read-only conclusion.
2. goals: student_id, area text, sound text, stage text check in ('isolated','syllables','words','phrases','speech','automated'), title, target_date, status ('active','achieved','paused'), created_by. goal_progress: goal_id, lesson_id, date, score int 0–100, note. RLS как diagnostics.
3. exercise_library: center_id (null = общая библиотека платформы), area, sound, stage, title, instructions text, media_url, age_from, age_to, tags text[]. RLS: общая читается всеми, своя — по центру.
4. homework: student_id, lesson_id, assigned_at, due_at, exercises jsonb (ids + свободный текст), status ('assigned','submitted','reviewed'), parent_note, teacher_feedback. homework_media: homework_id, storage_path, kind ('video','audio','photo'), uploaded_by. Storage bucket 'homework' с политикой по center_id в пути.
5. lesson_notes: lesson_id, teacher_id, raw_transcript text, soap jsonb {subjective, objective, assessment, plan}, parent_summary text, goals_touched jsonb, source ('voice','text','manual'), model text, tokens_in, tokens_out, cost_tiyin, status ('draft','approved'), approved_at. RLS: admin, teacher свои; parent — только parent_summary после approved.
6. ai_usage: center_id, kind, tokens, cost_tiyin, at — для тарификации. Функция check_ai_quota(center_id) по плану.
7. События: diagnostic.created, goal.achieved, homework.assigned, homework.submitted, lesson.summary_ready, lesson.summary_approved.

n8n: подпроцесс voice_summary: событие 'lesson.voice_received' (из tg-bot: специалист отправил голосовое с reply на урок или выбрал урок кнопкой) → скачать файл → Whisper (ru) → Claude (system prompt: логопед-ассистент, вход: транскрипт + цели ученика + прошлые 3 заметки; выход строгий JSON soap + parent_summary + goals_touched с score) → insert lesson_notes draft → emit summary_ready → специалисту в Telegram кнопки «Утвердить / Править». Аудио не хранить — удалить после транскрипта. Утверждение → parent_summary родителю по шаблону.

core: clinical.ts — прогресс по цели (среднее последних 5 score), следующий этап, тесты; prompt-builder для Claude с тестом на валидный JSON.

UI:
- Карточка ученика: вкладки «Диагностика» (карта звуков — сетка согласных с цветом статуса, кликом меняется), «Цели» (список по областям, прогресс-бар, график score по датам, кнопка «Достигнута»), «Домашние задания» (лента, медиа от родителей, фидбек), «Заметки занятий» (SOAP, кнопки утверждения).
- В панели урока после «Провёл»: «Записать резюме» → текстом или «Отправьте голосовое в бот, урок выбран» (deep-link). Черновик появляется через realtime.
- /app/library — библиотека упражнений с фильтрами, «Добавить в ДЗ».
- Родитель /app/my: прогресс ребёнка (звуки, цели), ДЗ с загрузкой видео (Storage, до 100 МБ), резюме занятий.
- /app/settings/ai — использование за месяц, лимит по тарифу.
- Отчёт родителю за месяц: кнопка «Сформировать» → HTML/PDF: посещения, цели, динамика, рекомендации → отправить в Telegram.
```

**Доработка.** Главный экран этапа, добавлен к плану после: не набор
вкладок в карточке ученика, а один сценарий, который специалист проходит
на занятии сверху вниз.

```
Экран «Провести занятие» — открывается из панели урока вместо нынешней
кнопки «Провёл». Порядок блоков жёсткий, это последовательность работы, а
не меню:

1. Ребёнок — ФИО, возраст, сегодняшний статус посещения. Для группы —
   список, каждый проходит шаги 2–5 отдельно.
2. Цели — активные цели этого ребёнка с текущим прогрессом. Отметить
   score за сегодня прямо здесь, не уходя в другую вкладку.
3. Прошлое занятие — SOAP и parent_summary предыдущего занятия, свёрнуто.
   Специалист вспоминает, на чём остановились, не листая историю.
4. Заметка — текстом или «отправьте голосовое в бот» (черновик приедет
   через realtime, см. voice_summary выше).
5. ДЗ — упражнения из библиотеки с фильтром по звуку и этапу целей из
   шага 2, плюс свободный текст. Срок по умолчанию — следующее занятие.
6. «Завершить» — одна кнопка, одна транзакция.

complete_lesson(p_lesson_id, p jsonb) — всё перечисленное одним вызовом:
attendance по каждому участнику (через ту же логику, что mark_attendance,
не дублировать подбор абонемента), списание, lesson_notes, goal_progress,
homework, lessons.status = 'done', события. Либо проходит целиком, либо не
проходит ничего: занятие, отмеченное наполовину (списали, а заметку
потеряли), хуже неотмеченного — по нему не видно, что работа сделана.

Частично заполненный экран переживает уход со страницы: черновик в
localStorage по lesson_id, чистится после успешного complete_lesson.
Занятие уже отмеченное — экран открывается на чтение с кнопкой «Править»,
чтобы повторное «Завершить» не списало второй раз (идемпотентность из
доработки этапа 4).

pgTAP: complete_lesson с ошибкой в любом из шагов (например, ДЗ ссылается
на упражнение чужого центра) не оставляет ни attendance, ни заметки, ни
прогресса; повторный вызов на уже проведённом занятии не создаёт второго
списания; teacher вызывает только на своём занятии.
```

**Чек-лист.**
1. Диагностика: отметить «р» искажение, «л» отсутствие → карта звуков окрашена, событие.
2. Цель «р в слогах» → 3 занятия с score 40/60/80 → прогресс-бар и график.
3. Специалист отправляет голосовое в бот → через ≤60 с черновик SOAP в карточке урока → «Утвердить» → родителю summary в Telegram. Аудио в Storage отсутствует.
4. Родитель загружает видео ДЗ → специалист видит, пишет фидбек → родителю уведомление.
5. Под teacher чужого ребёнка — diagnostics/goals 0 строк. Под parent — только parent_summary, raw_transcript недоступен.
6. Отчёт за месяц сформирован и отправлен.

**Требует пользователя.** Ключи OpenAI (Whisper) и Anthropic → секреты n8n.

---

## Этап 8 — SaaS: тарифы, лимиты, онбординг, prod ⬜

**Цель.** Продукт можно продавать: тарифы, ограничения, оплата подписки, prod-окружение.

**Промт.**
```
Миграция 0015_saas.sql:
1. plans: code, name, price_som_month int, limits jsonb {teachers, students, ai_notes_month, telehealth bool, branches}, features text[]. Seed: solo 2000, studio 5000, ai 10000 (уточнить у владельца).
2. centers: plan_expires_at, billing_email, invoices jsonb. platform_payments: center_id, amount, source, paid_at, months. Функция extend_subscription.
3. Триггеры лимитов: teachers (active count), students (active), ai_usage — исключение с понятным русским текстом «Тариф Solo: 1 специалист. Перейдите на Studio».
4. Trial: 14 дней, за 3 дня — emit 'trial.ending', по истечении — read-only режим (RLS: with check false для не-owner, баннер).
5. Мультифилиал: branches (center_id, name, address); lessons/rooms/teachers.branch_id nullable; фильтр в расписании. Только план studio+.
6. Экспорт данных центра: функция export_center() → JSON всех таблиц центра (admin), кнопка в настройках. Удаление центра: deleted_at + очистка через 30 дней (cron).
7. Публичная витрина записи: /book/[slug] — родитель выбирает услугу, специалиста, слот → lead в students(status lead) + lesson planned → уведомление админу. Rate limit.

UI:
- /app/settings/plan — текущий план, лимиты с прогрессом, «Сменить план», история платежей, «Оплатить» (реквизиты Mbank/Elcart QR + загрузка чека → владельцу платформы в Telegram → extend_subscription вручную; автоматика — позже).
- Баннеры trial/expired. Onboarding-чеклист на дашборде: добавить специалиста → услугу → ученика → урок → отметить посещение (галочки).
- Лендинг (перенести из старого репо) → apps/landing или /(marketing), CTA → регистрация.
- /admin (роль platform_admin в отдельной таблице platform_admins по user_id): список центров, план, оплата, продлить, MRR.

Prod:
- Новый Supabase проект `logocrm-prod`, регион Frankfurt, без seed. Confirm email ON, Leaked Password Protection ON, MFA для owner, PITR/бэкапы.
- GitHub Environment `production` с секретами и required reviewers (владелец). Workflow deploy-prod.yml — только вручную (workflow_dispatch) + подтверждение.
- Vercel: два проекта (staging/prod) или один с environments; домен.
- Sentry DSN, n8n prod instance, tg-bot prod.
- ADR-007-production-checklist.md с чеклистом из ADR-004 + этот список.
```

**Доработка.** Воронка, добавлена к плану после. Публичная витрина записи
(п. 7 промта) приводит лид — здесь он превращается в ученика или теряется,
и видно, на каком шаге.

```
1. Воронка на students.status. Сейчас check in
   ('lead','active','paused','archived') — расширить до семи шагов:
   lead         — оставил заявку (витрина /book, звонок, направление);
   contacted    — с ним связались;
   consultation — записан на консультацию;
   assessment   — прошёл диагностику (этап 7 создаёт diagnostics);
   trial        — пробное занятие;
   active       — занимается;
   completed    — курс окончен (это не archived: archived — скрыт из
                  списков, completed — дошёл до конца и может вернуться).
   'paused' и 'archived' остаются: это не шаги воронки, а состояния рядом
   с ней. Переход в active и completed — не только руками: продажа
   абонемента и первое посещение двигают статус сами, иначе воронка
   расходится с фактом так же, как расходился status='frozen'
   (0015_freeze_state_unification.sql).

2. funnel_events: student_id, from_status, to_status, at, by, source,
   reason. Пишется триггером на students.status — история переходов, а не
   текущее значение: без неё нельзя ни посчитать конверсию, ни узнать,
   сколько лид простоял на шаге. Конверсия считается по этой таблице, не
   по students.

3. Дашборд конверсии (owner/admin): сколько лидов на каждом шаге сейчас,
   переходы за период, конверсия шаг→шаг и lead→active целиком, среднее
   время на шаге, источники лидов. Застрявшие (в статусе дольше N дней) —
   отдельным списком с кнопкой WhatsApp: это единственная часть экрана, по
   которой можно что-то сделать сегодня.

pgTAP: переход пишет строку в funnel_events с обоими статусами; продажа
абонемента переводит lead → active автоматически; teacher и parent не
видят funnel_events вовсе (это коммерческие данные центра, не клинические).
```

**Чек-лист.**
1. План solo → добавить второго специалиста → русская ошибка про тариф. Сменить на studio → ок.
2. Trial истёк (подкрутить дату) → баннер, teacher не может отметить посещение, owner видит «Оплатить».
3. Загрузить чек → владельцу платформы в Telegram → продлить в /admin → баннер исчез.
4. /book/slug → запись → lead + planned lesson + уведомление админу.
5. Экспорт центра → JSON со всеми таблицами; удалить тестовый центр → deleted_at, данные недоступны через API.
6. Prod: регистрация реального центра → приглашение специалиста → урок → посещение → SOAP из голосового. Sentry ловит тестовую ошибку.

**Требует пользователя.** Создание prod-проекта Supabase, секреты `production`, домен, Vercel, ключи Sentry, финальные цены тарифов, ручной deploy-prod.

---

## Этап 9 — Речевая карта: цели из диагностики, печать для школы и ПМПК ⬜

**Статус.** Предложен и согласован 2.10.2026 (после сравнения с РечКартой и SLP Toolkit). Решения владельца: стартовый этап для «искажение», «отсутствие», «замена» — «Постановка»; подпись на карте не нужна. Реализация — `0085_goals_from_diagnostic.sql`: цели только по звукам (у цели этап обязателен, а этапы — работы над звуком; цели по областям — позже), правило — CASE в SQL вместо таблицы правил (один стартовый этап на все статусы), печатный вид — `/app/students/[id]?print=1`, след — событие `student.speech_card_opened` при рендере на сервере (печать через меню браузера иначе прошла бы мимо журнала).
Заключение уже структурировано (справочник по Левиной, 0059) и подсказывается
по шкалам (0061) — этот этап закрывает два оставшихся разрыва: цели не
связаны с диагностикой, а речевую карту нельзя отдать в школу или на ПМПК.

**Цель.** Цепочка «диагностика → цели → занятия → прогресс» без ручного
перепечатывания: по карте звуков и шкалам специалист одной кнопкой получает
набор целей, а речевую карту печатает или сохраняет в PDF.

**Решения до промта (не пересматриваются без владельца).**
- **Правила, а не ИИ.** Цели выводятся из карты звуков и шкал детерминированно,
  в SQL. Данные ребёнка не уходят в модель, результат воспроизводим и
  проверяем pgTAP. ИИ здесь не нужен: формулировки — шаблоны, а не текст.
- **SQL — источник истины, без TS-зеркала.** Предложения отдаёт RPC, браузер
  их только показывает; считать в браузере нечего.
- **PDF без новых зависимостей** (как CSV в 0058): страница для печати с
  print-CSS и «Сохранить как PDF» в диалоге печати браузера. Word — в Backlog.

**Промт.**
```
Миграция (номер — по каталогу, см. CLAUDE.md), ревью плана architect до кода:

1. Правило «звук → цель». Таблица goal_suggestion_rules — глобальный
   справочник платформы (как funnel_stages, 0055): kind ('sound' | 'area'),
   match text (статус звука 'искажение' / 'отсутствие' / 'замена' или ключ
   шкалы из SPEECH_AREA_KEYS), stage_code (код из goal_stages, 0036),
   title_template text ('Звук {sound}: {stage}' / 'Лексика: расширение
   словаря'), sort, is_active. Сид — таблица от владельца (см. «Требует
   пользователя»). Закрыта на запись для всех ролей, читает authenticated.

2. Инвариант «одна активная цель на звук и этап»: частичный уникальный
   индекс goals (student_id, lower(sound), stage_id) where status = 'active'
   and deleted_at is null and sound is not null. Констрейнт, а не проверка в
   функции (CLAUDE.md). До индекса — запрос на дубли в staging и prod;
   найденные — владельцу, не удалять.

3. goal_suggestions(p_diagnostic_id uuid) returns table (key text, kind,
   sound, area, stage_id, stage_title, title, reason, already_active bool) —
   security definer, гейт как у чтения диагностики: owner/admin центра,
   teacher — только своего ученика (та же функция, что в политике
   diagnostics); parent и бухгалтер — 42501. Звук «норма» не даёт цели;
   шкала даёт цель при значении ≤ 2 (порог 0061 Р1). already_active —
   цель уже есть (показываем, но не предлагаем создать второй раз).
   Этап — goal_stages центра по stage_code; центр мог переименовать этап,
   код стабилен.

4. create_goals_from_diagnostic(p_diagnostic_id uuid, p_keys text[]) returns
   int — одна транзакция: пересчитывает goal_suggestions (ключи от клиента —
   только выбор, не данные), создаёт выбранные через create_goal (0038, не
   дублировать его проверки), пропускает already_active, событие
   goals.created_from_diagnostic {diagnostic_id, count}. Ключ, которого
   нет в пересчёте, — 22023 с русским текстом.

5. Гранты: обе функции — revoke public, anon; grant authenticated. 0007 —
   добавить в список authenticated.

pgTAP (tests/<номер>):
- карта {"р":"искажение","л":"норма","ш":"замена"} + шкала лексики 2 →
  предложения р и ш на этапе постановки и цель по лексике; л нет;
- повторный create — 0 новых, индекс держит второй прямой insert;
- teacher чужого ученика, parent, finance — 42501; чужой центр — 42704;
- ключ не из пересчёта — 22023, ничего не создано.

UI:
- Вкладка «Диагностика»: под картой звуков блок «Предложенные цели» —
  список с чекбоксами (уже активные — серым, без чекбокса), «Создать
  выбранные». Ответ — только с сервера, без оптимистичного UI. После
  успеха — переход к разделу «Цели» карточки (#goals).
- /app/students/[id]/card — речевая карта для печати: данные ребёнка,
  анамнез, артикуляционный аппарат, карта звуков, слоговая структура,
  просодика, чтение и письмо, заключение (код + текст), активные цели с
  этапом. Дата и подпись специалиста внизу. print-CSS: A4, без меню и
  кнопок. Кнопка «Печать / PDF» в карточке ученика. Доступ — как к
  клиническим разделам карточки (owner/admin, teacher своего ученика);
  родителю — нет. Перед печатью — RPC log_speech_card_export(student_id):
  событие student.speech_card_exported в audit — данные ребёнка уходят из
  системы, как в выгрузке центра (0056).
```

**Чек-лист.**
1. Диагностика с «р — искажение», «ш — замена», лексикой 2 → три
   предложенные цели; «Создать выбранные» → цели в карточке, этап
   «Постановка».
2. Повторно открыть ту же диагностику → эти цели серые, создать второй раз
   нельзя.
3. Под teacher чужого ученика блок пустой, прямой вызов RPC — отказ.
4. «Печать / PDF» → карта на одной-двух страницах A4, без кнопок; в журнале
   событий — student.speech_card_exported.
5. Под parent ссылка на /card не показана, прямой переход — отказ.

**Требует пользователя.**
- Таблица правил от логопеда (владелец): какой этап стартовый для
  «искажение», «отсутствие», «замена» (предложение — «Постановка» для всех
  трёх) и формулировки целей по шкалам (лексика, грамматика, связная речь,
  фонематика) при уровне ≤ 2.
- Нужна ли в карте подпись руководителя центра и печать — поле в
  настройках центра или нет.

---

## Этап 10 — погашение долга за занятия ✅

Найдено аудитом финансов 5.10.2026: долг за занятия без абонемента
(`student_debts`, 0031) и перерасход (`overdrawn_tiyin`, 0070) не уменьшались
ничем — ни платёж, ни абонемент. Спека этапа 4 описала только начисление.

**Решения владельца (5.10.2026):**
- долг закрывается и оплатой, и абонементом;
- перерасход гасится так же, как долг;
- «Списать долг» — только владелец, с причиной;
- покрыть долг можно только абонементом этого же ребёнка, пакетом занятий
  (не безлимит, не «на срок»), той же услуги;
- /app/debts открыт всем, кто принимает платежи (`can_payments`).

**Часть A — `0087_lesson_debt_settlement.sql`:** оплата и списание.
Гасит только явно помеченный платёж (`payments.covers_lesson_debt`): на prod
лежит платёж «за 8 занятий» без абонемента, неявная схема обнулила бы чужой
долг. Счёт занятий — `lesson_debt_accounts_unchecked`; границы — триггеры
под блокировкой по ребёнку; RPC `accept_lesson_debt_payment`,
`refund_lesson_debt_credit`, `write_off_lesson_debt` со сверкой
`p_expected_*`.

**Часть B — `0088_lesson_debt_cover.sql`:** покрытие неоплаченных отметок новым
абонементом. Только вариант с построчным покрытием (`attendance_id`,
`unique`), без переписывания истории отметок: закрытые месяцы, утверждённая
зарплата и выручка не трогаются. Покрытые занятия входят в `lessons_used`
через `recalc_subscription_usage`, а не через `subscription_lessons_left`, —
иначе CHECK, состояние и выбор абонемента при отметке не увидят покрытие.
Сделано: таблица `lesson_debt_covers` (запись только из RPC и триггеров),
RPC `cover_lesson_debt_preview`, `cover_lesson_debt` (сверка
`p_expected_remaining_tiyin`), `uncover_lesson_debt`; покрытие закрывается само,
когда отметка перестала быть долговой или занятие отменено/удалено; архив
абонемента покрытие не снимает — оплаченные им занятия остаются оплаченными. В карточке ученика — кнопка «Покрыть неоплаченные занятия (N)» на
действующем пакете с подтверждением суммы.

**Дальше (0089):** прямой перенос перерасхода старого абонемента на новый.

**Попутно — `0089_overdraw_survives_refund_archive.sql`:** перерасход не
теряется при возврате и архиве. `refund_subscription` больше не прибавляет к
`lessons_written_off` отрицательный остаток (пакет с перерасходом раньше нельзя
было отменить — CHECK), `refund_calc` не даёт отрицательного «к возврату», счёт
долга видит перерасход и архивных пакетов.

**В долги (ревью 0089):**
- отмена или архив частично оплаченного пакета стирает недоплату за уже
  отработанные занятия: «просрочка» (0070) и экспорт долгов (0058) берут только
  живые неотменённые пакеты, рассрочка гасится при отмене (0020). **Решение
  владельца 6.10.2026: запретить** — база не даёт отменить или заархивировать
  пакет, пока за отработанные занятия не заплачено («сначала примите оплату или
  спишите долг»). Делается в 0090 (план ниже);
- `transfer_remaining` (0055) не проверяет `status = 'cancelled'`: после правки
  отметки задним числом можно перенести занятия с отменённого пакета;
- карточка ученика не показывает архивный пакет, чей перерасход остался в долге.

**Решения владельца по ревью плана 0090 (6.10.2026):**
- недоплату за отработанный пакет может списать только владелец, с причиной;
  касса не меняется, после списания пакет закрывается;
- корректировку по абонементу проводит только владелец;
- при переносе остатка внесённые сверх отработанного деньги переходят вместе
  с занятиями, перенос — только между детьми одного плательщика (0091).
- (сам, по ревью) безлимит без срока: отработано 0, если по нему не было ни
  одной отметки, иначе вся цена.

**0090 — `0090_close_requires_paid.sql`: закрыть абонемент можно, только если отработанное оплачено:**
- `subscription_worked_unchecked(id)` — стоимость отработанного: пакет —
  0 без отметок, цена при остатке ≤ 0, иначе used × цена занятия; period —
  цена − refund_calc; безлимит без срока — 0/цена по отметкам;
- при отмене или архиве снимок `subscriptions.settled_worked_tiyin`
  (триггер, колонка закрыта на запись) и CHECK «внесено + списано ≥
  снимок» на строке — держит и возвраты/корректировки после закрытия;
- возврат выплачивает внесённое сверх отработанного (а не least(к возврату,
  внесено), 0030 Р1), сверка `p_expected_payout_tiyin`;
- `write_off_subscription(id, expected_shortfall, reason)` — только owner:
  списывает недоплату и закрывает пакет; таблица списаний под RLS
  `can_payments`, запись только из RPC;
- корректировка по абонементу — только owner (триггер на payments);
- `subscription_summary` отдаёт отработанное, выплату и недоплату — форма
  возврата не считает деньги в браузере (`refundPayout` из core уходит).
- карточка: «Принять оплату» по существующему абонементу
  (`accept_subscription_payment`), при недоплате — текст вместо «Вернуть» и
  у владельца «Списать недоплату и закрыть».

**0091 — `0091_transfer_moves_money.sql`, перенос остатка вместе с деньгами:** внесённое сверх отработанного
переходит на новый пакет парой корректировок (флаг
`logocrm.subscription_transfer` уже заложен в 0090), перенос только между
детьми одного плательщика, явный отказ по отменённому, проверка сессии
первой строкой.

## Этап 11 — уведомления: по часам центра, долг, срок, отметка, расписание ⬜

Основа уведомлений есть с этапа 6 (очередь событий, n8n, шаблоны, журнал).
Разбор 7.10.2026 нашёл пробелы: напоминание уходило за 18 часов и всегда со
словом «завтра» — занятие в 20:00 получало «завтра в 20:00» в 02:00 ночи того
же дня; родителю не напоминали о долге и об окончании абонемента на срок;
галочка «Уведомлять родителя» у статуса посещения ничего не делала.

**Решения владельца (7.10.2026):**
- напоминание о занятии — накануне в 18:00 по часам центра;
- долг родителю — раз в неделю (понедельник 10:00), пока долг есть; центр
  может выключить, по умолчанию включено;
- абонемент на срок — родителю за 3 дня до окончания;
- галочка «Уведомлять родителя» начинает работать; сидовые «Болел»/«Прогул»
  снимаются — центр включает сам;
- специалисту — его занятия на завтра в Telegram вечером;
- отключение напоминаний самим родителем — не в этапе.

**Промт — `0097_parent_notifications.sql`:**
- планировщики с временем параметром (`*_at(p_now)`, без грантов): напоминание
  о занятии (18–21 накануне, догоняющее 8–21 в день занятия, если до начала
  больше часа; отметка `(lesson_id, starts_at)` — перенос даёт новое
  напоминание), расписание специалисту (18–21), долг (первый прогон недели с
  понедельника 10:00, один расчёт на центр), срок абонемента (за 0–3 дня,
  10–20, не продлён, не заморожен);
- вход n8n: `lesson_reminders()` — только напоминания о занятиях;
  `notification_schedules()` — новые рассылки, отдельной нодой;
- отметка со статусом с галочкой — свой триггер и событие
  `attendance.status_changed` со `status_id`; доставка молчит, если статус
  сменили, событие старше 12 часов, занятие старше 3 суток или тому же
  получателю то же уже уходило;
- `event_messages`: `{day}` в напоминании, ветки четырёх новых типов; всё
  перечитывается на момент доставки и только в центре события;
- шаблон заводится только в канал из справочника (`teacher.schedule` —
  только telegram).

**Чек-лист (кликом):**
- [ ] «Настройки → Уведомления»: четыре новых карточки, у «Расписание
      специалисту» только Telegram; у напоминания есть `{day}`;
- [ ] занятие на завтра → в 18:00–21:00 родителю «завтра в …»;
- [ ] специалист с привязанным Telegram получает список на завтра;
- [ ] в понедельник после 10:00 родитель должника получает напоминание с
      суммой, как в «Долгах»;
- [ ] абонемент на срок, до конца 3 дня → родителю дата окончания;
- [ ] статусу «Прогул» поставить галочку → отметка «Прогул» → сообщение
      родителю; исправление на «Пришёл» до отправки → не уходит.

**Ручные шаги:**
- n8n, сценарий `schedule`: пятая нода `notification_schedules` по образцу
  второй (`n8n/README.md`);
- перед первым понедельником сверить «Долги» центров — сумма уходит родителям.

## Этап 12 — родитель в боте по ссылке с карточки плательщика ⬜

На prod 7.10.2026 ноль родительских аккаунтов при 26 плательщиках: все
уведомления родителям без адресата. Вход родителя был только приглашением на
почту с регистрацией в вебе.

**Решения владельца (7.10.2026):**
- личная ссылка на бота с карточки плательщика (и QR), администратор шлёт её
  в WhatsApp; родитель жмёт «Запустить» — подключён, без почты и пароля;
- выдают ссылку только владелец и администратор;
- телефон не сверяется; на карточке видно, кто подключился, и «Отключить».

**Промт — `0098_parent_bot_link.sql`:** бот-аккаунт родителя (auth.users без
почты + `bot_accounts` + членство parent + привязка чата) — весь контур
уведомлений, `/balance`, «Подтвердить приход» работает без правок. Ссылка
одноразовая, 3 дня, в базе только sha256 кода; `create_payer_telegram_link`
(owner/admin), `link_payer_telegram` (бот), `/stop` — `bot_unlink_telegram`,
`payer_telegram_status` для карточки. Бот-аккаунт не повышается до
сотрудника; веб-код перехватывает чат у бот-аккаунта.

**Чек-лист (кликом):**
- [ ] карточка плательщика → «Подключить Telegram» → ссылка, QR, «Отправить в
      WhatsApp»;
- [ ] открыть ссылку в Telegram → «Готово! Вы подключены…»; бейдж «Telegram
      привязан», в списке — имя из Telegram;
- [ ] `/balance` показывает ребёнка; вечером приходит напоминание о занятии;
- [ ] повторное открытие той же ссылки другим Telegram — «уже использована»;
- [ ] «Отключить» на карточке → бот отвечает «чат не привязан»; `/stop` —
      «Сообщения отключены».

**Ручные шаги:**
- убедиться, что Railway выкатил новую версию бота (команда `/stop` в меню);
- открыть Authentication → Users в Supabase после первого подключения на
  staging: список пользователей открывается, бот-родитель без почты виден.

## Этап 13 — тип центра, модули и словарь ✅

Фундамент для учебных центров (решение владельца 19.10.2026, ADR-013): один
продукт для логопедических и учебных центров без ветвлений в ядре. Сам этап
новых функций не добавляет — только основу, на которую лягут отработки, доля
списания, мульти-абонементы и модуль «Учёба». Ревью архитектора плана: 6
блокеров и 9 замечаний учтены в ADR-013.

**Решения (ADR-013):**
- тип центра `centers.kind` (lookup `center_kinds`: `speech`, `education`) —
  обычная настройка; «тип → стартовые модули» — данные `center_kind_modules`;
- модули — таблица `center_modules` (выключение — `disabled_at`, не DELETE),
  не `settings.features`; модули `clinic` и `academic` (пустой каркас);
- запись в выключенный модуль запрещает триггер на таблицах модуля, а не
  проверка в RPC; действует и без сессии (контур бота);
- модули засевает триггер на `centers`, этапы целей — всем центрам;
- голосовой контур проверяет модуль до платных вызовов;
- **Р6 — решение владельца 19.10.2026:** при выключенной клинике её не видят специалист
  и родитель (owner, admin и выгрузка — видят);
- словарь — целые фразы по типам, тексты ошибок из базы не трогаем;
- существующие центры: `speech` + `clinic`, у них ничего не меняется.

**Промт — `0104_center_kinds_modules.sql` (номер — по факту каталога):**
- lookup `center_kinds`, `app_modules`, `center_kind_modules` по шаблону
  Database.md (`code`, `title`, `sort`), RLS включён, select — authenticated;
  засев до `alter table centers`;
- `centers.kind text not null default 'speech' references center_kinds` —
  заполняется default'ом, без UPDATE и без `disable trigger user`;
- триггер `BEFORE UPDATE OF kind` на `centers`: только owner,
  `center_writable`, событие `center.kind_changed` (`emit_event_internal`);
- `center_modules (id, center_id, module_code, created_at, updated_at,
  disabled_at, created_by)`, частичный unique по живым строкам; только
  select-политика через членство; `apply_audit`, `apply_readonly_guard`;
  revoke записи у всех ролей, включая `service_role` (забор 0079);
- `center_has_module(p_center, p_code)` — definer, без грантов;
  `has_module(p_code)` — по `current_center()`, grant authenticated;
- `set_center_module(p_code, p_enabled)` — owner, readonly-центр (PT402) —
  отказ, upsert без 23505, событие `center.module_changed`, аудит;
- триггер `AFTER INSERT` на `centers` засевает модули по `new.kind`;
  backfill — обычный insert `clinic` всем центрам, включая удалённые;
- `seed_goal_stages` — всем центрам (идемпотентно); проверить порядок
  триггеров засева;
- `create_center`: `drop function create_center(text, text)` и новая
  `create_center(p_name, p_city, p_kind default 'speech')` с явными грантами —
  без перегрузки (иначе PGRST203 у онбординга); то же для
  `platform_create_center`; последнее определение `create_center` — 0001:421;
- `apply_module_guard(table, module)` + триггер `a01_module_guard` на:
  diagnostics, diagnostic_clinical_forms, diagnostic_referrals,
  student_anamnesis, student_articulation, syllable_assessments,
  prosody_assessments, reading_writing_assessments, goals, goal_progress,
  goal_stages, monthly_reports, lesson_voice_requests, lesson_note_goal_scores;
  список «таблица → модуль» — одной функцией; свой SQLSTATE;
- `ai_job_begin` (последнее определение 0053:285): `center_has_module` до
  квоты и вставки в `ai_jobs`, null + одно событие;
- Р6: `center_has_module` в хелперы видимости клиники для teacher и parent
  (`clinical_teacher_sees`, `clinical_*_visible`, `clinical_role_allowed`,
  `student_diagnostics_brief`, `student_goals_brief`) — последние определения
  по grep;
- заборы: 0050 (таблиц без `center_id` теперь +3, перевыпуск
  `readonly_guard_exempt_tables` от 0098:676), 0056 (`export_center_tables` от
  0102:824, `export_center_info` с `kind`), 0007 (новые функции, новая
  сигнатура `create_center`, `center_has_module` — в закрытые), 0079;
- контракты: `center.module_changed`, `center.kind_changed`, `kind` в
  `center.created`.

**Веб:**
- регистрация: выбор «Логопедический / коррекционный центр» или «Учебный
  центр» двумя карточками;
- «Настройки → Модули» (owner): тумблеры с описанием, что появится и что
  скроется («данные не удаляются; специалисты и родители их не видят, пока
  модуль выключен»); тип центра там же;
- словарь: ключи — целые фразы по типам в `ru.json`; навигация, заголовки
  (`generateMetadata` вместо статических `metadata`), формы сотрудника,
  кабинета, занятия, пустые состояния;
- навигация и карточка ученика: вкладка «Обследование», панели целей,
  месячного отчёта, голосовой заметки, блоки целей в форме проведения и в
  черновике заметки — только при `clinic`; маршруты модуля без флага —
  `notFound()`;
- тип и модули читаются на сервере в layout одним запросом.

**Тесты (pgTAP 0104):**
- backfill: все центры, включая удалённые, — `speech` + `clinic`; прямой
  insert в `centers` с `education` получает `academic` без `clinic`;
  `platform_create_center` получает модули;
- `create_center` с двумя аргументами (позиционно и по имени) работает,
  перегрузки нет (`count(*)` по `pg_proc` = 1);
- `goal_stages` есть у обоих типов;
- гард: отказ на insert/update каждой таблицы списка при выключенном `clinic` —
  под authenticated и без сессии; забор «каждая таблица списка под
  триггером»; прямой PATCH `goal_stages` owner'ом — отказ;
- ядро: `complete_lesson` с прогрессом целей и `approve_lesson_note` с
  оценками при выключенном модуле — явный отказ, посещение не отмечено;
- `ai_job_begin` при выключенном модуле — null, строки в `ai_jobs` нет,
  событие одно;
- `set_center_module`: owner да; admin/registrar/finance/teacher/parent нет;
  чужой центр нет; readonly нет; повтор без 23505; прямая запись в
  `center_modules` owner'ом и admin'ом — отказ; событие и аудит;
- `kind`: прямой PATCH owner'ом — событие; admin — отказ; readonly — отказ;
- чтение после выключения: owner видит; teacher и parent — не видят (Р6), после
  включения — снова видят;
- экспорт: `kind` и `center_modules` в выгрузке; гранты: у
  `center_has_module` ни одного, `has_module` анониму недоступна;
- Vitest: ключи словаря у обоих типов совпадают, пустых нет;
- e2e: регистрация учебного центра → «Преподаватели», нет «Обследования»,
  клинический маршрут — 404; логопедический центр — без изменений; обход
  страниц под ролями — для обоих типов.

**Чек-лист (кликом):**
- [ ] новый учебный центр: в меню «Преподаватели», «Аудитории», на карточке
      ученика нет вкладки «Обследование»;
- [ ] «Настройки → Модули» → включить «Клиника» → вкладка появилась; выключить
      → пропала у специалиста, ранее внесённая диагностика вернулась при
      повторном включении;
- [ ] существующий логопедический центр на staging — всё как было;
- [ ] телефон 375 px, светлая тема (тёмной в приложении нет).

**Вне этапа:** содержимое модуля «Учёба», привязка модулей к тарифам,
отдельный лендинг и имя для учебных центров, тексты бота и ошибок из базы по
типу центра (новые тексты — нейтрально).

## Этап 14 — отработки пропусков ✅

Первая функция для учебных центров поверх этапа 13 (решение владельца
19.10.2026, анализ AlfaCRM / Hollihop / «Мой Класс» и правил Jackrabbit,
TutorBird). Ядро, не модуль: отработки нужны и логопедам. Выключены, пока
центр их не настроил. Ревью архитектора плана: 12 блокеров и 13 замечаний —
учтены ниже.

**Решение владельца (19.10.2026):** отработка — за **оплаченный** пропуск.
Право дают только статусы, которые списывают занятие. Новый статус
«Пропуск с отработкой» (списывает, даёт право); «Болел» остаётся бесплатным
пропуском без отработки. Иначе ребёнок проходит 9 занятий за 8 оплаченных.

**Как работает для пользователя:**
- «Настройки → Отработки» (owner/admin): срок в днях с даты пропуска и, по
  желанию, лимит отработок на абонемент; в «Статусах посещения» — флаг
  «даёт право на отработку» (только у списывающих статусов);
- пропуск со статусом «Пропуск с отработкой» — у ребёнка появляется
  отработка до даты;
- карточка ученика, блок «Отработки»: доступные (до какого числа),
  записанные, использованные, сгоревшие, отменённые; «Записать на
  отработку» — занятия той же услуги в будущем, не позже срока: урок другой
  группы со свободным местом или индивидуальное занятие (список считает база);
- в панели отметки — метка «отработка»; отметка не списывает с абонемента,
  специалисту начисляется по цене пропущенного занятия;
- запись отменяется до отметки; отмена, перенос, смена услуги или группы
  занятия-цели снимает запись, право снова доступно.

**Решения:**
- `makeup_policies (center_id pk, valid_days > 0, per_subscription_limit
  > 0 | null, disabled_at)` — нет живой строки = выключено; запись —
  `set_makeup_policy` (owner/admin). Выключение не трогает уже выданные
  права — их можно использовать до срока; новых не выдаётся;
- `attendance_statuses.grants_makeup` + check `not grants_makeup or
  (deducts_lesson and not is_present)`; колоночный грант; статус
  `absent_makeup` засевается всем центрам и новым (`seed_attendance_statuses`);
- `makeup_credits`: ученик, исходная отметка (частичный unique по
  неотменённым), услуга, абонемент на дату пропуска (общая функция 0103 —
  для лимита), цена (снимок цены исходной отметки), `expires_on` (дата
  пропуска в поясе центра + срок), `used_attendance_id`, `cancelled_at` +
  `cancel_reason`. Только select-политики; писать — триггеры и RPC;
- **выдача и отмена права — AFTER-триггер на `attendance`** под блокировкой
  строки права и абонемента: статус даёт право и политика включена —
  выдать (лимит превышен — молча не выдать, отметка не падает); статус
  перестал давать право — отменить живое право и закрыть его запись; право
  уже использовано — отказ с понятным текстом. Отметка на отработке права
  не выдаёт никогда;
- `makeup_bookings`: право (одна живая запись на право), занятие, ученик,
  `closed_at` + `closed_reason`; unique (занятие, ученик) по живым.
  **BEFORE-триггер** держит совместимость: право живое и не сгорело, то же
  центр и ученик, услуга совпадает (`is not distinct from`), занятие живое,
  не отменено, в будущем, не раньше даты пропуска и не позже `expires_on`;
  ребёнок не в составе занятия (своя группа на дату, своё индивидуальное);
  место в группе по `max_students` под блокировкой строки занятия;
  запись — `book_makeup`, отмена — `cancel_makeup_booking` (стойка;
  после отметки — отказ);
- **триггер на `lessons`** (BEFORE UPDATE до пересборки состава): отмена,
  удаление, перенос, смена услуги или группы занятия-цели закрывают живые
  записи (право снова доступно); отмена или удаление исходного занятия
  отменяет неиспользованное право вместе с записью;
- архив ученика закрывает его записи и отменяет неиспользованные права;
- `rebuild_lesson_participants` перевыпускается: состав = группа или свой
  ученик ∪ живые записи (distinct); `lesson_participants.via_makeup` —
  признак строки-отработки;
- `clinical_teacher_taught` перевыпускается без строк-отработок: запись в
  чужую группу не открывает специалисту клинику ребёнка (ADR-005);
  базовая карточка (`teacher_teaches_student`) — открывает, иначе нечего
  отмечать;
- `attendance_fill_and_check` перевыпускается: на INSERT `makeup_credit_id`
  из живой записи (клиентское значение перетирается), на UPDATE заморожен;
  с ним — без выбора абонемента, `deducted = false` при любом статусе, цена
  = цена права (процентная ставка специалиста не ноль); `pays_teacher` — по
  статусу. Использование права — AFTER-триггер: отметка с присутствием
  (`is_present`) или списывающим статусом использует право; иначе право
  остаётся записанным;
- удаление отметки, на которую ссылается право, — отказ (FK restrict);
- `lesson_attendance_balances` — вид `makeup` раньше всех веток, числа null;
- видимость: owner/admin/registrar — select; специалист — только метка в
  панели; родитель и бухгалтер — нет;
- экспорт центра, readonly-guard, аудит, заборы 0007/0050/0079.

**Уточнения после ревью написанного SQL (14 находок):** любая отметка на
отработке её расходует; пропуск в долг права не даёт; `absent_makeup`
засеян в архив и достаётся при включении, при выключенных отработках статус
с правом не принимается; исходное занятие с пройденной отработкой не
отменить, отмена цели возвращает право; вступление в группу закрывает
записи; составные FK и порядок блокировок «право → запись».

**Вне этапа:** отработка в другом центре, самозапись родителя, уведомление
в бот, метка «отработка» в боте и колонка в CSV посещаемости, связь прав с
возвратом или отменой абонемента (право остаётся до срока), доля списания за
пропуск (следующий этап).

## Этап 15 — абонемент на несколько услуг ✅

Решение владельца 20.10.2026 (анализ «Мой Класс», случай KadamLogo: СМК и
логопед у одного ребёнка, 47 200 сом долга из-за абонемента на одну услугу).
Ядро, не модуль. Семейный абонемент (братья и сёстры) — отдельным этапом.

**Как работает для пользователя:**
- в «Типах абонементов» у типа можно отметить несколько услуг (например
  «Индивидуальное занятие» и «Услуги СМК занятие»); ни одной — «любая
  услуга», как сейчас;
- абонемент такого типа списывается с занятий любой из отмеченных услуг; метка
  в панели отметки, покрытие долга и подсказка о долге считают так же;
- у проданного типа набор услуг не меняется (как сегодня основная услуга) —
  иначе задним числом поменялось бы, что покрывают уже проданные абонементы.

**Решения:**
- `subscription_type_extra_services (type_id, service_id, center_id)` —
  дополнительные услуги к `subscription_types.service_id` (основная); есть
  только у типа с основной услугой; `deleted_at`, частичный unique по живым,
  составные FK; запись — RPC `set_subscription_type_services(type, services[])`
  (owner/admin), набор целиком; основная услуга — первая из набора;
- **одна копия правила** — `subscription_type_covers(type_id, service_id)`:
  тип без основной услуги — любая; иначе основная или живая дополнительная.
  Ей пользуются `attendance_subscription_candidates_unchecked` (0103),
  `lesson_debt_cover_plan` и `lesson_debt_covers_guard` (0088) — все три
  перевыпускаются;
- **триггер**: у типа с проданными абонементами набор дополнительных услуг не
  меняется (продолжение `subscription_types_guard_sold_fields`, 0015);
  дополнительная услуга того же центра, не совпадает с основной; снять
  основную услугу у типа с дополнительными — отказ;
- экспорт центра, readonly-guard, аудит, заборы 0007/0050/0079.

**Вне этапа:** семейный абонемент, перенос остатка между абонементами разных
услуг, изменение набора у проданного типа.

## Этап 16 — штраф за пропуск ✅

Решение владельца 20.10.2026: доля за пропуск — **штраф деньгами**, а не доля
занятия с абонемента (абонемент остаётся в целых занятиях). Так делают Pike13 и
Glofox («late cancel fee»). Ядро, не модуль. Ревью архитектора плана: 3
блокера — схема переделана на отдельное поле суммы штрафа (ADR не нужен,
решения — в шапке 0107).

**Как работает для пользователя:**
- в «Статусах посещения» у статуса — поле «Штраф, % цены занятия» (например
  «Предупредил поздно» — 50%); только у статуса без списания, без
  присутствия, без права на отработку и не по умолчанию;
- отметка таким статусом не трогает абонемент, а ставит в долг семьи долю цены
  занятия (цена занятия в абонементе, который списал бы это занятие, иначе
  цена услуги);
- штраф виден везде, где долг: «Долги», карточка, «Деньги семьи», бот,
  напоминания; гасится оплатой или авансом;
- в панели отметки — метка «штраф N сом» (специалисту без суммы); владелец
  там же отменяет штраф с причиной; отмена держится при смене статуса.

**Решения (0107):**
- `attendance_statuses.fee_percent` (1..100 или null) + check; колоночный грант;
- `attendance.fee_tiyin` + поля отмены; у штрафной отметки `deducted = false`,
  `subscription_id` и `price_tiyin` — снимок занятия, замораживаются как у
  «Болел»: выручка, посещаемость, покрытие долга, CSV штраф не видят, круги
  смены статуса идемпотентны;
- база штрафа — снимок цены (у несписывающей отметки на INSERT — цена занятия
  абонемента по pick, иначе цена услуги); база 0 — штрафа нет;
- `lesson_debt_accounts_unchecked` складывает долг за занятия и живые штрафы;
- отработка штрафом не облагается (check); отмена — `cancel_attendance_fee`,
  возврат — `restore_attendance_fee`, только владелец; отмену держит триггер;
- у безлимита база 0 — штрафа нет при любом порядке отметок.

**Вне этапа:** окно бесплатной отмены в часах на услуге, автоматический штраф
без отметки, штраф в выручке отдельной строкой, колонка штрафа в CSV.

## Этап 17 — «Учёба»: уровни групп и оценки 🟡

Решение владельца 21.10.2026: модуль `academic` (ADR-013) наполняется первым
— уровни групп и оценки за занятие с табелем. Сертификаты и отчёт
успеваемости родителю в бот — этап 18. Модуль, не ядро: логопедам не нужен,
у `speech`-центров выключен; у `education` включён с создания (0104).

**Как работает для пользователя:**
- «Настройки → Учёба» (owner/admin): шкала оценок — 5, 10 или 100 баллов
  (по умолчанию 5) и справочник уровней («Beginner», «A1», «A2»…) с
  порядком, архивом и восстановлением;
- в группе — поле «Уровень» и кнопка «Перевести на следующий уровень» (по
  порядку справочника, с даты); история уровней группы видна в карточке
  группы;
- в панели отметки у присутствующего ученика — оценка (выбор из шкалы) и
  короткий комментарий; ставит специалист своего занятия, owner или admin;
- табель: в группе — матрица «ученики × занятия за период» с оценками,
  отметками и средним; в карточке ученика — «Успеваемость» по группам и
  уровням;
- модуль выключен — экраны и поле оценки скрыты, база запись отклоняет;
  уже поставленные оценки видят только owner/admin (как клиника, Р6 ADR-013).

Ревью архитектора плана: 6 блокеров и 10 замечаний — учтены ниже.

**Решения:**
- **ядро не пишет в таблицы модуля триггером** (Б1): отмена занятия или
  отметка «Болел» оценку не удаляют — строка остаётся, а табель и средние
  учитывают только оценки живых неотменённых занятий с `is_present = true`.
  Круги «Пришёл → Болел → Пришёл» и «отменили → вернули» оценку не теряют;
  выключенный модуль не ломает отметку и отмену занятия;
- **все четыре таблицы закрыты на запись** (Б2, образец 0104/0105): `revoke
  all` у public/anon/authenticated/service_role, `grant select`, только
  select-политики; пишут definer-RPC. Забор 0079 — в список;
- `academic_levels (id, center_id, name, sort, deleted_at)`, `unique (id,
  center_id)`, unique (center_id, lower(name)) по живым; «следующий» — по
  (sort, name, id) в SQL. RPC `save/archive/restore_academic_level`
  (owner/admin); архив уровня, на который ссылается текущая или будущая
  запись группы, — отказ с названиями групп; дубль при восстановлении —
  русский текст;
- `group_levels (id, center_id, group_id, level_id, started_on, ended_on,
  deleted_at)` — история уровня группы, не колонка `groups` (ядро). Check
  `ended_on is null or ended_on > started_on`; EXCLUDE `(group_id with =,
  daterange(started_on, ended_on, '[)') with &&) where deleted_at is null`
  (пустой конец — NULL = без границы). **Текущий уровень — запись, чей
  диапазон содержит сегодня по поясу центра** (Б6), а не «последняя».
  `set_group_level(group, level, from)` под блокировкой группы: `from` строго
  позже `started_on` последней записи, иначе 22023; закрывает последнюю и
  открывает новую. `undo_group_level(group)` архивирует последнюю и снимает
  `ended_on` у предыдущей. Переводят те, кто правит группы (owner, admin,
  registrar);
- `academic_settings (id, center_id unique, grade_max in (5, 10, 100))`;
  шкала центра — одна SQL-функция, нет строки = 5, дефолта в TS нет; запись
  — `set_grade_scale` (owner). Шкалу панели отдаёт RPC панели;
- `lesson_grades (id, center_id, lesson_id, student_id, attendance_id,
  value, max_value, comment, graded_by, deleted_at)`: FK `attendance_id →
  attendance (id, center_id)`; unique (lesson_id, student_id) по живым; check
  `value between 1 and max_value`, `comment` ≤ 500 — **внутренний**,
  родителю не показывается. BEFORE-триггер (имя после `a00`/`a01`): отметка
  ребёнка на этом занятии с `is_present` (строка отметки `for share`),
  занятие живое и не отменено; **состав `lesson_participants` не
  проверяется** — он пересобирается и теряет исключённых задним числом;
  `max_value` и `graded_by` ставит триггер; на UPDATE заморожены
  `center_id`, `lesson_id`, `student_id`, `attendance_id`, `graded_by`,
  `max_value` — правка старой оценки идёт в её шкале, панель берёт максимум
  из строки (Б5);
- **ставит оценку тот, кто ведёт занятие** — `teacher_of_lesson` (основной
  или заменяющий, как `mark_attendance`), owner, admin (Б3).
  `set_lesson_grade` — идемпотентный upsert; `clear_lesson_grade` — архив;
  `center_writable` (PT402). Индивидуальное занятие — оценка есть, уровня
  нет; отработка — оценка с меткой «отработка», к уровню своей группы не
  относится;
- **видимость** (Б4), одно правило в RLS и в функциях: owner/admin — всё;
  специалист — оценки и отметки только занятий, где он `teacher_of_lesson`;
  родитель, registrar, finance — пусто (родитель — этап 18). Каждая функция:
  `auth.uid()` и центр → `module_visible('academic')` → ветка роли →
  принадлежность центру → предикат;
- **табель** — `group_gradebook(group, from, to)` и `student_grades(student,
  from, to)`: один запрос на диапазон; строки — факты периода (отметки и
  оценки занятий группы), а не текущий `group_students`; дата занятия и
  уровень на дату — по поясу центра; **среднее нормировано** (`value /
  max_value`), показывается в текущей шкале, до 0,1 (Б5). Перенос или смена
  группы занятия уводит оценку вместе с занятием — принято;
- гард модуля `academic` на всех четырёх (`module_guarded_tables`
  перевыпускается целиком, сверка grep), restrictive `<tbl>_module_visible`;
  **никакого засева на `centers`** (порядок AFTER-триггеров, урок 0104);
  `apply_audit`; выгрузка 0056, readonly 0050, забор 0007; финансовый
  период не нужен — оценки не деньги; событий нет;
- ADR не нужен; правило «ядро не пишет в модуль» и видимость табеля —
  раздел «Уточнения при реализации (0110)» в ADR-013 и шапка 0110.

**Вне этапа:** сертификаты и печать, отчёт успеваемости родителю и в бот,
личный уровень ученика вне группы, домашние задания с оценкой, веса оценок,
оценки по критериям (грамматика/лексика), экзамены.

## Этап 19 — онлайн-запись: свободные окна и лист ожидания ✅

Решение владельца 21.10.2026. Повод: центры с полным расписанием (пример —
сторис логопедического центра «все места заняты, запишитесь в лист
ожидания») собирают очередь в Директе. Публичная витрина `/book/[slug]`
(0057) уже есть, но показывает только занятое время: рабочих часов
специалиста в схеме нет (0057 Р9 — осознанно), и записаться некуда, если
окон нет. Ядро, не модуль. Номер 19 — этап 18 занят отчётом успеваемости
модуля «Учёба» (PR #248). Ревью архитектора плана: 7 блокеров и 12
замечаний — учтены ниже.

**Как работает для пользователя:**
- «Сотрудники → специалист → Онлайн-запись» (owner/admin): режим записи —
  «по рабочим часам», «любое время» (как сейчас) или «закрыта»; для режима
  «по часам» — интервалы по дням недели, например Пн–Пт 9:00–13:00 и
  14:00–18:00. Специалист видит свои часы;
- публичная ссылка центра: услуга → специалист → свободные окна на 14 дней
  кнопками («Пн 27 окт · 16:00», в поясе центра) → имя ребёнка, имя и
  телефон родителя → «Отправить заявку». Заявка, как и раньше, ждёт
  подтверждения стойки (0057 Р1). Специалист в режиме «любое время» —
  форма 0057 (дата + время); «закрыта» — на витрине не показывается;
- «Нет подходящего времени? Встать в лист ожидания»: имя и дата рождения
  ребёнка, услуга, специалист (необязательно), удобные дни и время, имя и
  телефон родителя, комментарий;
- «Заявки» → вкладка «Лист ожидания»: очередь по времени подачи, фильтр по
  услуге и специалисту, «Предложили время», «Записать» (ученик и плательщик
  с явным выбором, как при подтверждении заявки), «Отказался»; счётчик в
  меню; у заявок — «Отклонить все с этого номера»;
- стойке в Telegram: новая запись в лист ожидания; раз в день по часам
  центра — «в листе ожидания N детей, подходящих им окон на неделю K», если
  K > 0;
- «Настройки → Публичная запись»: ссылка с кнопкой «Скопировать», горизонт
  витрины (7–31 дней, по умолчанию 14), шаг сетки (15/30/60 минут, по
  умолчанию 30).

**Решения:**
- **режим записи специалиста** — `teachers.booking_mode` → lookup-таблица
  `booking_modes` (any/hours/closed), по умолчанию any — у существующих
  центров ничего не меняется. Режим задаётся явно, а не выводится из
  наличия часов: очистка часов не должна возвращать «любое время» (Б3).
  Запись — `set_teacher_booking(teacher_id, mode, intervals jsonb)`
  (owner/admin);
- `teacher_work_hours (center_id, teacher_id, weekday 1..7, starts_at time,
  ends_at time, deleted_at)`: составной FK `(teacher_id, center_id)`, CHECK
  `ends_at > starts_at` и `ends_at < '24:00'`, EXCLUDE пересечения
  интервалов одного специалиста в один день по живым строкам (`int4range`
  минут). Гранты — только `select`; специалист видит свои, стойка — все,
  родитель и бухгалтер — ничего. jsonb — полная неделя: дня нет — в этот
  день часов нет. Функция блокирует строку специалиста `for update`
  (параллельная правка), проверяет активность и центр и возвращает живые
  заявки и planned-занятия, выпавшие из новых часов, с пометкой, что ничего
  не отменено;
- настройки витрины — `settings.booking_horizon_days` и
  `settings.booking_step_min` через `set_booking_settings`; допустимые
  значения держит валидирующий триггер на `centers` по образцу
  `centers_validate_timezone` (0086) — прямой PATCH владельца мимо функции
  иначе даёт горизонт 100 000 дней и шаг 1 минута (Б2); читатель настроек
  дополнительно зажимает значения в [7; 31] и {15, 30, 60};
- **одна копия правила окна — генератор** `booking_slots_unchecked(center,
  service, teacher, from, to)` (set-returning, security definer с первой
  строкой `auth.uid() is not null → 42501`, без грантов): кандидаты через
  `generate_series` в поясе центра (`(дата + time) at time zone tz`, день
  недели — `isodow`), окно целиком внутри рабочего интервала, шаг от начала
  интервала, длительность — `services.duration_min`, только
  `kind = 'individual'`, [now + 30 минут; сегодня + горизонт]; занятость
  отсекается одним anti-join по `tstzrange &&` против занятий в форме
  предиката EXCLUDE lessons (`deleted_at is null and status <>
  'cancelled'`, `effective_teacher_id`) и против удерживающих заявок за
  весь интервал (Б7). Окно на стыке соседних интервалов (12:30 при 9–13 и
  13–18) теряется — осознанно;
- `booking_free_slots(p_slug, p_service_id, p_teacher_id, p_from, p_days)`
  для `public_booking` — обёртка над генератором: `p_from` зажимается от
  `center_today`, `p_days` — до горизонта, специалист обязателен и в
  режиме hours; отдаёт только `teacher_id/starts_at/ends_at`. Чужой или
  неактивный специалист/услуга, групповая услуга, чужой slug — единый отказ
  «запись недоступна» (0057 Р4). «Любой специалист» не делаем: связи
  «специалист — услуга» в схеме нет, и окна психолога попали бы на услугу
  логопеда;
- **удержание окна заявкой ограничено механизмом** (продолжение 0057 Р1/Р8,
  Б1): не больше одной живой заявки на телефон в центре (частичный unique
  `(center_id, parent_phone) where status = 'new'`), заявка держит окно 24
  часа от `created_at` — потом окно снова видно, заявка остаётся в очереди;
  стойке — «Отклонить все с этого номера». Частичный индекс
  `booking_requests (teacher_id, starts_at) where status = 'new'`;
- `submit_booking_request` перевыпускается: в режиме hours время обязано
  совпасть с окном генератора на этот день (одной проверкой — сетка, lead
  time, горизонт, длительность), иначе «это время уже заняли — выберите
  другое»; в режиме any — как 0057; closed — единый отказ; групповая услуга
  — отказ. Advisory-lock — двухаргументная форма с классом, порядок везде
  «телефон → специалист», берётся до проверки. `statement_timeout` на роль
  `public_booking`;
- гонка «заявка ↔ занятие, поставленное стойкой вручную» принимается:
  `create_lesson_series` заявок не видит, подтверждение тогда получает
  «Слот уже занят» — данные держит EXCLUDE lessons; живые заявки в
  календаре — вне этапа;
- лист ожидания — `waitlist_entries` (не `booking_requests`: у заявки
  обязательны специалист и время): услуга (составной FK, только
  individual), специалист nullable (составной FK), `child_name`,
  `child_birth_date` (CHECK относительно `created_at`: не позже даты подачи
  и не раньше 25 лет до неё; точная проверка по `center_today` — в
  функции), удобные дни `smallint[]` (NULL — любой день, пустой массив
  запрещён CHECK), удобное время `from/to` (оба заданы или оба пусты,
  `to > from`), `parent_name`, `parent_phone` (нормализованный, как 0057
  Р6), комментарий ≤ 500 знаков, имена непустые после trim — всё CHECK;
  статус — lookup `waitlist_statuses` (waiting/offered/enrolled/withdrawn).
  Переходы: waiting → offered | withdrawn | enrolled, offered → withdrawn |
  enrolled, конечные неизменны — триггер; `(status = 'enrolled') =
  (converted_student_id is not null)` и связка `decided_at` с конечным
  статусом — литералами в CHECK. Писать — только RPC; читает только стойка
  (registrar — `apply_role_rls`), специалист, бухгалтер и родитель — нет;
- `submit_waitlist_entry(p_slug, …)` для `public_booking`: проверки
  публикации и единый отказ, как у заявки; лимит по телефону и центру общий
  с заявками (обе таблицы за час, тот же lock). Дубль — частичный unique
  `(center_id, parent_phone, lower(btrim(child_name)), service_id) where
  status in ('waiting','offered')`; на `unique_violation` — **тот же
  успешный ответ**, что на новую запись (Б4): ответ «вы уже в очереди»
  раскрывал бы постороннему факт обращения ребёнка к логопеду;
- стойка: `offer_waitlist_entry`, `withdraw_waitlist_entry`,
  `enroll_waitlist_entry(id, payer_id)` — сначала атомарный захват `update
  … where status in ('waiting','offered') returning` (0057 Р13), потом
  ученик; при `payer_id = null` — явный `insert payers` с перехватом
  `unique_violation`, как в `confirm_booking_request`;
  `create_student_with_payer` — только с готовым `p_payer_id`, её поиск по
  телефону в этом пути не участвует (Б5). Предпросмотр совпадения по
  телефону — отдельная функция, как `booking_request_payer_match`;
- уведомления: `waitlist.created` стойке (`notification_front_desk_targets`,
  `mandatory = false`); payload — только id, текст собирает `event_messages`
  в центре события, без даты рождения и комментария (там может быть
  диагноз). Дайджест — `waitlist_digest_at(p_now)` без грантов: окно 10–20
  по часам центра, раз в день держит таблица `waitlist_digest_runs
  (center_id, day)` с PK и `insert … on conflict do nothing` (Б6, по
  образцу `teacher_schedule_sent`, 0097); K — окна на 7 дней, совпавшие с
  удобными днями/временем ожидающих; только центры с ожидающими и
  специалистами в режиме hours, readonly-центры пропускаются.
  `notification_schedules` перевыпускается от 0097 (смена `RETURNS TABLE` —
  drop+create, заново грант `bot_worker`, правка ноды n8n);
- `booking_center_info` перевыпускается (drop+create): режим специалистов,
  горизонт и шаг; заново грант `public_booking`, TS-типы из CI;
- экспорт центра (`export_center_tables` — от версии 0108):
  `teacher_work_hours`, `waitlist_entries`; `export_center_excluded_tables`
  — `waitlist_digest_runs`; глобальные `booking_modes`, `waitlist_statuses`,
  `waitlist_digest_runs` — в `readonly_guard_exempt_tables` (от 0104);
  комментарий к `centers.settings` (0086) и `docs/Database.md` — два новых
  ключа; `notification_event_types`, `message_templates` (дефолты ровно на
  объявленные каналы, забор 0034);
- заборы тестов: 0007 (внутренние без грантов: генератор, читатель
  настроек, `waitlist_digest_at`; authenticated: `set_teacher_booking`,
  `set_booking_settings`, offer/withdraw/enroll, предпросмотр; `bot_worker`:
  `notification_schedules`), 0050 (таблиц без `center_id` +2 — lookup),
  0057 (public_booking исполняет пять функций), 0079 (три новые таблицы),
  0034. Номер миграции — после 0108, сверить перед `gh pr create`.

**pgTAP (сверх заборов):** окна в поясе UTC+5 и Asia/Bishkek на один день,
isodow, окно, не влезающее в конец интервала, DST-зона; отменённое и
удалённое занятие окно освобождают, замена занимает заменяющего, групповое
занятие специалиста занимает; окно раньше now + 30 минут не отдаётся;
подача вне сетки и на горизонт + 1 день — отказ; вторая заявка на окно и
вторая живая заявка с номера — отказ; заявка старше 24 часов окно не
держит; прямой PATCH недопустимых настроек — отказ; closed и очистка часов
не дают «любое время»; чужие/неактивные/групповые — единый отказ;
`booking_free_slots` под authenticated — 42501; повтор в листе ожидания (в
том числе в offered) — тот же ответ без второй строки; enroll с
null-плательщиком при совпадающем телефоне — понятная ошибка без привязки,
повторный enroll — «уже обработана»; видимость registrar/teacher/finance/
parent; прямые insert/update на новые таблицы — отказ; readonly-центр —
единый отказ на подаче и PT402 у стойки; два вызова дайджеста за день —
одно событие, вне окна — ноль; пересекающиеся интервалы — 23P01 с русским
текстом. Vitest: isodow ↔ дни недели формы, форматирование окна в поясе
центра (общие кейсы с pgTAP).

**Вне этапа:** мгновенная запись без подтверждения стойкой, «любой
специалист» (нет связи специалист — услуга), кабинет в расчёте окон,
отпуска и разовые выходные (режим closed — грубая замена), живые заявки в
календаре стойки, автоматическое предложение окна родителю в Telegram (на
проде нет родительских аккаунтов), лист ожидания в группу, онлайн-оплата.

## После этапа 8

Backlog из `docs/Backlog.md` → этапы 9+. Кандидаты: телетерапия (WebRTC), приложение специалиста (PWA), бенчмарки между центрами, автоматический приём оплаты подписки, кыргызский язык интерфейса.
