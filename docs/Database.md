# База данных

Postgres 15 (Supabase). Все изменения схемы — только через миграции в
`packages/db/supabase/migrations`. Ручных правок в Studio быть не должно:
`supabase db reset` их сотрёт.

## Конвенции для всех таблиц

Каждая новая таблица с данными центра обязана соответствовать шаблону:

| Колонка      | Тип           | Правило                                                     |
|--------------|---------------|-------------------------------------------------------------|
| `id`         | `uuid`        | `primary key default gen_random_uuid()` — никаких serial     |
| `center_id`  | `uuid`        | `not null default current_center() references centers(id)`   |
| `created_at` | `timestamptz` | `not null default now()`                                     |
| `updated_at` | `timestamptz` | `not null default now()` + триггер `moddatetime`             |
| `created_by` | `uuid`        | `default auth.uid()`                                         |
| `deleted_at` | `timestamptz` | soft delete; **`DELETE` не выполняется никогда**             |

Дополнительно:

- **Деньги — `integer` в тыйынах.** 1 сом = 100 тыйынов. Никаких `numeric`,
  `float` и «сомов с копейками». Конвертация — `toTiyin` / `toSom` из
  `@logocrm/core`. Причина: округление денег должно быть одинаковым в БД,
  на сервере и в браузере.
- **Статусы — lookup-таблицы, не `enum`.** Postgres-энам нельзя изменить в
  транзакции миграции без боли, а центры хотят свои статусы. Шаблон:
  `lesson_statuses(code text primary key, title text not null, sort int)`,
  ссылка `status_code text not null references lesson_statuses(code)`.
- **Расширяемые поля — `custom_fields jsonb not null default '{}'`.** Всё, что
  нужно одному центру и не нужно остальным, живёт там, а не в новой колонке.
- Названия таблиц — во множественном числе, snake_case: `students`, `lessons`,
  `lesson_attendances`.
- Индекс на `center_id` обязателен: он ведущий во всех запросах из-за RLS.
- **Индекс покрытия составного FK — БЕЗ `where`.** Партиальный индекс
  (`where deleted_at is null` и т.п.) не может обслужить проверку ссылочной
  целостности: RI-запрос Postgres при `delete` родителя не содержит этого
  предиката, планировщик его не возьмёт. Советник Supabase (`get_advisors`,
  `unindexed_foreign_keys`) на это НЕ ловит — партиальный индекс он
  засчитывает как покрытие, поэтому «советник молчит» не значит «FK
  покрыт» (0068 Р12 — построил партиальный индекс именно ради тишины
  советника, тишина оказалась ложной, снят 0069). Критерий, которому
  действительно верить: непартиальный btree-индекс, чьи ведущие колонки —
  все колонки FK в его порядке. Пример готовой проверки в pgTAP —
  `packages/db/supabase/tests/0069_fk_index_debt.test.sql`.
- **`center_id` nullable — только когда строка бывает платформенной**
  (пример: `message_templates`, где `center_id is null` значит «текст по
  умолчанию для всех центров»). Такая таблица не проходит целиком под
  `apply_tenant_rls`, а `default current_center()` из шаблона выше ей не
  положен, потому что явный `null` в insert должен доходить до колонки, а не
  подменяться дефолтом. Следствие: запись из приложения — **только через
  RPC** (`security definer`, `center_id := current_center()` внутри
  функции), никогда не прямой `insert`/`update` формы. 0034 сделал таблицу
  nullable, но не завёл RPC — первое же сохранение через форму падало RLS
  (`center_id` уходил `NULL`, не подставлялся ничем); нашлось на живой
  приёмке этапа 6, починено 0037.

## Как добавить таблицу

```sql
-- packages/db/supabase/migrations/00NN_students.sql

create table public.students (
  id            uuid primary key default gen_random_uuid(),
  center_id     uuid not null default public.current_center()
                  references public.centers (id) on delete cascade,
  full_name     text not null,
  birth_date    date,
  custom_fields jsonb not null default '{}'::jsonb,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  created_by    uuid default auth.uid(),
  deleted_at    timestamptz
);

create index students_center_idx on public.students (center_id) where deleted_at is null;

create trigger students_set_updated_at
  before update on public.students
  for each row execute function extensions.moddatetime(updated_at);

call public.apply_tenant_rls('students');
call public.apply_audit('students');
```

**Сессионные функции в политиках — только в `(select …)`** (0113):
`current_center()`, `my_role()`, `my_teacher_id()`, `my_payer_id()`,
`can_finance()`/`can_front_desk()`/`can_payments()` без аргумента,
`is_platform_admin()`, `auth.uid()`. Без обёртки Postgres вызывает их на
каждой строке (`my_role()` — поиск в `memberships`): 118 абонементов читались
90 мс вместо 1 мс. Генераторы `apply_*` уже дают обёрнутую форму, забор
`tests/0113_rls_initplan.test.sql` роняет CI на политике без обёртки. Функции
с аргументом из строки (`parent_of_student(student_id)`) не оборачиваются.
Менять `request.jwt.claims` и читать таблицы с RLS в одном SQL-операторе
нельзя: обёрнутое значение посчитано до первой строки.

`apply_tenant_rls` даёт доступ `owner`/`admin`. Роли `teacher` и `parent`
добавляются отдельными политиками:

```sql
create policy students_select_teacher on public.students
  for select to authenticated
  using (
    center_id = (select public.current_center())
    and (select public.my_role()) = 'teacher'
    and deleted_at is null
    and exists (
      select 1 from public.lessons l
       where l.student_id = students.id
         and l.teacher_id = public.my_teacher_id()
    )
  );
```

## Служебные объекты

### `centers`

Тенант. `settings` jsonb хранит `city` и `features`. `plan` ∈
`trial | solo | studio | ai`. Записи не удаляются — `deleted_at`.

Прямой `INSERT` запрещён политиками: центр создаётся только через
`create_center(p_name, p_city)`.

### `memberships`

`(user_id, center_id)` — составной primary key, `role`, плюс `teacher_id` и
`payer_id` — ссылки на строки пользователя в таблицах центра (заполняются, когда
эти таблицы появятся).

### Функции

| Функция                        | Что делает                                              |
|--------------------------------|---------------------------------------------------------|
| `current_center()`             | `center_id` из JWT `app_metadata`                        |
| `my_role()`                    | роль в текущем центре                                    |
| `my_teacher_id()`              | `teacher_id` из membership                               |
| `my_payer_id()`                | `payer_id` из membership                                 |
| `role_in(uuid)`                | роль в произвольном центре (security definer)            |
| `is_member(uuid)`              | состоит ли пользователь в центре                         |
| `has_feature(text)`            | включена ли фича в `settings->'features'`                |
| `switch_center(uuid)`          | смена активного центра (нужен `refreshSession()` после)  |
| `create_center(text, text)`    | создать центр + membership owner + переключиться на него |
| `emit_event(text, jsonb)`      | записать событие в outbox — только из тел definer-RPC (0075: клиенту не доступна) |
| `slugify(text)`                | slug с транслитерацией кириллицы                         |

`role_in`, `is_member`, `my_*` объявлены `security definer` не ради привилегий,
а чтобы политики на `memberships` не уходили в рекурсию: политика читает
`memberships`, что снова запускает политику.

### `apply_tenant_rls(tbl)`

```sql
using       (center_id = current_center() and my_role() in ('owner','admin') and deleted_at is null)
with check  (center_id = current_center() and my_role() in ('owner','admin'))
```

`deleted_at is null` намеренно отсутствует в `WITH CHECK`: soft delete — это
`update ... set deleted_at = now()`, и при наличии условия в `WITH CHECK`
политика запретила бы собственный механизм удаления.

### `audit_log` + `apply_audit(tbl)`

After-триггер на insert/update/delete пишет `old_data`/`new_data` целиком плюс
`user_id` (`auth.uid()`). Читать может только `owner`/`admin` своего центра.

### `events` + `emit_event(...)`

Transactional outbox. Событие пишут функции `emit_event` (из тел definer-RPC), `emit_event_internal` (триггеры), `emit_event_unchecked` и `emit_event_platform` (без сессии), `emit_clinical_event`; прямой INSERT
недоступен ролям приложения. С 0075 сама `emit_event` не исполняется ролью
`authenticated` (EXECUTE только у владельца) и вызывается только из тел
`security definer`-функций: раньше любой участник центра мог через PostgREST
записать системное событие произвольного типа и с произвольным payload. Забор —
в pgTAP (`0075`): ACL по `aclexplode`, все вызывающие — definer, вью, политики,
значения по умолчанию и триггеры её не зовут. С 0079 у `service_role` нет ни
одной привилегии на `events`, `audit_log`, `lesson_participants`, `funnel_events`
(таблицы, которые пишут только функции и триггеры), а их последовательности —
только у владельца. Забор по фактическому ACL — `tests/0079`; новую такую
таблицу автор миграции добавляет в его список. Остальные таблицы у `service_role`
по-прежнему открыты. Индекс `events_unprocessed_idx` частичный
(`where processed_at is null`), поэтому очередь читается дёшево независимо от
общего размера таблицы.

У `emit_event` есть третий параметр `p_center_id` — он нужен только вызовам
изнутри `security definer`-функций (например `create_center`), когда нового
`center_id` в JWT ещё нет. Из приложения не вызывается вовсе (0075).

## Как добавить миграцию

```bash
cd packages/db
supabase migration new add_students   # создаст 2026...._add_students.sql
# правим файл
supabase db reset                     # прогон всех миграций с нуля + seed
supabase test db                      # pgTAP
pnpm db:types                         # перегенерировать src/database.types.ts
```

Правило: миграции неизменяемы после мержа в `main`. Ошибку исправляет
следующая миграция, а не редактирование старой.

**Номер берётся по факту каталога в момент начала работы**, а не из промта
этапа в `docs/Roadmap/stages.md`: промты писались заранее и успели устареть.
Номер — первичный ключ в `supabase_migrations.schema_migrations`, поэтому два
файла с одним префиксом дают `duplicate key value violates unique constraint
"schema_migrations_pkey"` и роняют `db reset`, а за ним Playwright и деплой.

Git об этом молчит: имена файлов разные (`0021_revenue_views.sql` и
`0021_center_scoped_fks.sql`), конфликта при мерже нет, PR выглядит
mergeable. Поэтому есть проверка `pnpm --filter @logocrm/db check:versions` —
она же первым шагом джоба `db` в CI, до подъёма Supabase.

Проверка ловит ветку, отставшую от занятого номера (на `pull_request` CI
видит merge-коммит с `main`). Чего она не ловит: два PR, влитых почти
одновременно, — у каждого на момент прогона номер был свободен. Так уже
падал `main` 11.09.2026. От этого защищает только настройка ветки в GitHub
**Require branches to be up to date before merging**, и это тумблер
владельца, а не код.

## Сотрудники и приглашения (0004)

### `teachers`

Карточка специалиста. Живёт **отдельно от аккаунта**: её заводят до того, как
человек зарегистрировался, и она переживает отзыв доступа. `profile_id`
связывает карточку с `auth.users` и заполняется в `accept_invitation`.

Кроме политики `tenant_admin` есть `teachers_read_self`: специалист видит
ровно одну строку — ту, на которую указывает `my_teacher_id()`.

### `invitations`

Приглашение по ссылке. Единственный секрет — `token` (48 hex-символов из
`gen_random_bytes(24)`). У таблицы **нет** `deleted_at`, поэтому RLS ставится
как `call apply_tenant_rls('invitations', false)`.

Отмена приглашения — это `expires_at = now()`, а не `DELETE`: строка остаётся
в аудите, а из `pending_invitations_view` пропадает.

### Функции

| Функция | Кто может | Что делает |
|---|---|---|
| `invitation_preview(token)` | **anon** | название центра, роль, признак валидности — и ничего больше |
| `accept_invitation(token)` | authenticated | membership + активация карточки + событие + `switch_center` |
| `create_invitation(..., p_payer_id)` | owner/admin | карточка и приглашение одной транзакцией; родитель — только к живой карточке плательщика или к новой по ФИО + телефону (0060), возвращает `payer_id`/`payer_created` |
| `revoke_membership(user)` | owner/admin | снимает доступ, гасит карточку |
| `change_member_role(user, role)` | owner/admin | смена роли; в `parent` — нельзя (0060), из `parent` — снимает `payer_id` |
| `link_parent_payer(user, payer)` | owner/admin | привязать / перепривязать / отвязать (`null`) родителя к карточке плательщика; событие `membership.payer_linked` (0060) |
| `user_email(user)` | authenticated | email участника своего центра — для витрин |

Родитель без карточки (0060). До 0060 `create_invitation` вообще не
заполняла `invitations.payer_id` — каждый приглашённый родитель приходил в
центр «ничьим» и видел пустой кабинет, а чинилось это запросом в базу.
Теперь инвариант держит CHECK `invitations_parent_payer_check`
(`role <> 'parent' or payer_id is not null`, объявлен `NOT VALID`:
исторические строки нарушают его и править их нельзя, но новые insert/update
проверяются в полную силу — `NOT VALID` отключает только разовое
сканирование истории). Прямого `insert` в `invitations` у `authenticated`
нет с 0024; констрейнт держит `service_role`, миграции и любой будущий
грант. Висящие parent-приглашения без карточки миграция протушила —
владелец перевыпускает ссылку уже с плательщиком. Новая карточка из
приглашения — тот же нормализованный номер и то же событие `payer.created`,
что у `create_student_with_payer`; телефон, который уже есть у живой
карточки, — отказ `22023` «выберите из списка» (не `23505`: общий разбор
ошибок для `23505` ищет имя констрейнта в тексте, у собственного `raise` его
нет), гонка на `payers_center_phone_uniq` ловится `exception
when unique_violation` с тем же текстом.

`invitation_preview` — единственная функция проекта, доступная анониму. По
неизвестному токену она возвращает NULL-ы, чтобы перебором нельзя было узнать
названия центров.

Администратор ограничен жёстче владельца: не может приглашать администраторов,
назначать роли кроме `teacher` и трогать владельцев. Иначе он повышает себя до
владельца через подставного пользователя.

### Витрины

`staff_view` и `pending_invitations_view` объявлены с
`security_invoker = true`. Без этого вью выполнялась бы от владельца и обходила
RLS нижележащих таблиц — то есть стала бы дырой в изоляции тенантов. С 0060 у
обеих есть `payer_id`/`payer_name` (карточка родителя); `full_name` остаётся
«ФИО специалиста». Пересоздание через `drop view` теряет `revoke` из 0024 —
после каждого `create view` блок `revoke all … from public, anon,
authenticated` + `grant select … to authenticated` обязателен: на витрине
лежит `invitations.token`.

`auth.users` роли `authenticated` целиком не выдаётся (там хеши паролей всех
пользователей сервиса), поэтому email приходит через `user_email()` со своей
проверкой прав.

## Ученики и плательщики (0005)

### `payers`

Плательщик — родитель или опекун. **Отдельная сущность, а не поля на ребёнке**:
один родитель платит за нескольких детей, и деньги, долги и рассылки живут на
нём. Слить дубли задним числом почти невозможно, поэтому на телефон стоит
уникальный индекс по нормализованному номеру:

```sql
create unique index payers_center_phone_uniq
  on public.payers (center_id, public.normalize_kg_phone(phone))
  where deleted_at is null;
```

`+996 700 12-34-56`, `0700123456` и `700123456` — один и тот же номер, и второго
плательщика с ним завести нельзя. В разных центрах — можно.

### `students`

Ребёнок. Контактов здесь нет намеренно — см. [ADR-005](Decisions/ADR-005-column-privacy.md).
`payer_id` обязателен: ребёнок без плательщика в системе бессмыслен.
`on delete restrict` не даёт удалить плательщика, за которым числятся дети.

Политики сверх `tenant_admin`:

- `students_teacher_read_own` — специалист видит детей, где он `primary_teacher_id`;
- `students_parent_read_own` — родитель видит детей своего `payer_id`.

### Витрины

| Витрина | Для кого | Что даёт |
|---|---|---|
| `students_teacher_view` | специалист, родитель | ученик без контактов; колонок phone/email/payer_id нет физически |
| `payers_with_stats` | владелец, администратор | плательщик + число детей |

### Функции

| Функция | Что делает |
|---|---|
| `normalize_kg_phone(text)` | `0700123456` → `+996700123456`, мусор → NULL |
| `age_years(date)` | полных лет |
| `payer_display_name(uuid)` | имя плательщика тем, кому таблица закрыта |
| `find_payer_by_phone(text)` | «эта мама уже есть, у неё двое детей» |
| `create_student_with_payer(...)` | ребёнок и плательщик одной транзакцией |
| `archive_student` / `restore_student` | смена статуса + событие |
| `was_access_revoked()` | был ли у текущего пользователя отозван доступ |

`normalize_kg_phone` продублирована в TypeScript (`@logocrm/core/phone`), потому
что нужна и в браузере. Наборы примеров в обоих тестах совпадают намеренно:
разойдутся реализации — появятся дубли плательщиков.

## Расписание (0006)

### Занятость проверяет база

| Констрейнт | Что не даёт сделать |
|---|---|
| `lessons_teacher_no_overlap` | поставить специалиста на два занятия сразу — по `effective_teacher_id`, поэтому ловит и замену |
| `lessons_room_no_overlap` | занять кабинет дважды |
| `lesson_participants_no_overlap` | посадить ребёнка на два занятия, включая пару «группа + индивидуальное» |

Все три — частичные: `where (deleted_at is null and status <> 'cancelled')`,
поэтому отменённое занятие освобождает слот.

Касание границ пересечением не считается: `tstzrange` с `&&` разрешает
занятие 10:45–11:30 сразу после 10:00–10:45.

### `lesson_participants`

Служебная таблица: кто на занятии. Заполняется **только триггерами**, политик
на запись нет ни у кого, грант — `select` по видимости самого занятия.
Зачем она нужна и почему нельзя проверять в функции — [ADR-006](Decisions/ADR-006-lesson-participants.md).

### Функции

| Функция | Кто может | Что делает |
|---|---|---|
| `create_lesson_series(p jsonb)` | owner/admin | серия целиком или ничего; при конфликте — список дат в `detail` |
| `create_lesson_series_preview(p)` | owner/admin | что занято, для диалога |
| `series_dates(p)` | authenticated | только календарь, без занятости |
| `cancel_lesson`, `cancel_series_from` | owner/admin | отмена одного или хвоста серии |
| `substitute_teacher` | owner/admin | замена; занятость нового ловит EXCLUDE |
| `reschedule_lesson` | owner/admin | перенос; ошибка тем же форматом |
| `teacher_vacation` / `_preview` | owner/admin | отмена за период, включая замены |
| `mark_lesson_status` | teacher своих, admin любых | специалисту только `planned → done` и `planned → cancelled` |

Специалисту **не выдана** политика на `update lessons`: статус меняется только
через `mark_lesson_status`, где проверяются и право, и допустимость перехода.

### Часовой пояс

Время серии считается в поясе центра (`centers.settings->>'timezone'`,
по умолчанию `Asia/Bishkek`), а не в `TimeZone` сервера. Та же логика
продублирована в `@logocrm/core/schedule` — правила синхронизации в ADR-006.

**Валидность пояса держит триггер на запись** `centers_validate_timezone`
(0086): только точное имя из `pg_timezone_names`, проверка на INSERT и на
UPDATE, меняющем пояс. `center_timezone()` при чтении имя не проверяет — это
один поиск по ключу. До 0086 проверка при чтении сканировала tzdata (~50 мс на
вызов) и роняла `/app/salary` в `statement timeout`.

Остаточный риск: имя может исчезнуть из tzdata при обновлении Postgres без
всякой записи — тогда `at time zone` падает у центра, а дайджест — у всех.
**После каждого обновления Postgres в проекте** (staging и prod) выполнить:

```sql
select id, name, settings->'timezone' as tz
  from public.centers
 where jsonb_typeof(settings) = 'object'
   and settings ? 'timezone'
   and (jsonb_typeof(settings->'timezone') <> 'string'
        or not exists (select 1 from pg_catalog.pg_timezone_names z
                        where z.name = settings->>'timezone'));
```

Пусто — всё в порядке. Строки — поправить пояс этим центрам (триггер пустит
валидное имя).

## Права на функции — отдельная от RLS история

RLS не распространяется на функции. Любая функция в схеме `public`
автоматически:

- получает `EXECUTE` от роли `PUBLIC` (правило Postgres);
- получает `EXECUTE` от ролей `anon` и `authenticated` (default privileges
  Supabase);
- публикуется как эндпоинт `/rest/v1/rpc/<имя>`.

Поэтому каждая новая функция обязана заканчиваться явными правами:

```sql
revoke execute on function public.my_new_rpc(uuid) from public, anon;
grant  execute on function public.my_new_rpc(uuid) to authenticated;
```

А каждая `security definer`-функция — начинаться с проверок:

```sql
if auth.uid() is null then
  raise exception 'Требуется авторизация' using errcode = '42501';
end if;

if public.role_in(p_center_id) is null then
  raise exception 'Нет доступа к центру %', p_center_id using errcode = '42501';
end if;
```

Без второй проверки функция становится обходом RLS: она пишет от имени
владельца и не спрашивает, чей это центр. Подробности — [ADR-002](Decisions/ADR-002-tenant-rls.md).

## Тесты

`packages/db/supabase/tests/*.test.sql` — pgTAP. Каждая новая таблица с RLS
обязана получить тест «пользователь чужого центра не видит строку» — это
единственное, что защищает персональные данные детей.

Подмена пользователя в тесте:

```sql
select set_config('request.jwt.claims',
  '{"sub":"...","role":"authenticated","app_metadata":{"center_id":"..."}}', true);
set local role authenticated;
-- запросы
reset role;
```

## Абонементы и посещения (0008–0010)

### Таблицы

| Таблица | Что хранит | Записывают |
|---|---|---|
| `attendance_statuses` | статусы посещения центра: списывает / пропуск / уведомлять | owner, admin |
| `subscription_types` | прайс: занятия, период, безлимит | owner, admin |
| `subscriptions` | проданный абонемент; `lessons_used` **пересчитывается**, не инкрементируется | только `sell_subscription` / `transfer_remaining`; update — `notes`, `allow_negative`, `deleted_at` |
| `subscription_freezes` | заморозки как `daterange` с `EXCLUDE` | только `freeze_subscription` / `unfreeze_subscription` |
| `attendance` | отметка; `deducted`, `counts_absence`, `price_tiyin`, `subscription_id` заморожены триггером | insert — owner/admin/`mark_attendance`; update — только `status_id`, `comment` |

Все таблицы связаны составными FK `(id, center_id)`: обычный FK по `id`
пропускает ссылку в чужой центр — RLS режет чтение, а не ссылку.

### Инварианты, которые держит база

- **Остаток — производная величина.** `recalc_subscription_usage` считает
  `lessons_used` из строк `attendance` под `for update`. Инкремент в функции
  обходили прямой insert, смена статуса задним числом и отмена занятия.
- **Переполнение** — `CHECK subscriptions_not_overdrawn`, снимается только
  `allow_negative`. **Согласование цены** — `CHECK subscriptions_lesson_price_consistent`:
  `lesson_price_tiyin = price_tiyin / lessons_total`.
- **Абонемент выбирается по дате занятия**, не по «сегодня», и привязывается к
  отметке один раз — при первом списании. Круг «пришёл → болел → пришёл»
  остаётся на том же абонементе.
- **Заморозка** — только через RPC: `EXCLUDE` держит пересечение, но «уже
  заморожен» и сдвиг `ends_at` живут в функции. Открытый конец — неограниченная
  граница (`daterange(from, null)`), не дата `'infinity'`: для неё `upper_inf()`
  ложен, и разморозка не находила открытую заморозку (0008 → 0010).
- **Архив абонемента с остатком запрещён** триггером — сначала возврат или перенос.

### Функции

| Функция | Кому | Что делает |
|---|---|---|
| `sell_subscription` / `freeze_subscription` / `unfreeze_subscription` / `transfer_remaining` | owner, admin | все пути записи в абонементы |
| `refund_subscription(p_id, p_expected_tiyin, p_source_id)` | owner, admin, registrar (`can_front_desk`, 0026) | отмена с возвратом — платёжной строкой на `least(refund_calc, paid_tiyin)`, источник обязателен только если реально возвращаются деньги; повторный возврат держит `payments_refund_once_key` (0030) |
| `mark_attendance` / `mark_attendance_bulk` | owner, admin, teacher (своё занятие) | единственный прикладной путь отметки; статус занятия не трогает |
| `subscription_summary(uuid)` | owner, admin | остаток, состояние, дни заморозки, сумма возврата; чужой — исключение |
| `student_subscription_badge(uuid)` | все роли своего центра | «нет / заканчивается / есть», без сумм |
| `subscription_lessons_left` / `subscription_state` | внутренние | `security invoker`: чужой абонемент даёт **NULL**, а NULL у остатка значит и «безлимит». Из приложения не вызывать — только `subscription_summary` |
| `subscription_freeze_days` / `refund_calc` | внутренние | `security definer` + explicit-гейт `subscription_visible_to_caller` (не голый invoker+RLS: расчёту нужны `subscription_types`/`subscription_freezes`, закрытые напрямую для родителя/registrar/finance, 0054) — невидимый/чужой абонемент так же даёт **NULL**. Из приложения не вызывать — только `subscription_summary` |

`student_balance` — `security_invoker`, но строки берёт из `students_brief()`
(definer: owner/admin/registrar/finance — весь центр, parent — свои дети,
специалисту пуста), а `debt_tiyin` — из `student_debts()` (definer, явный
центр в теле, `left join` один раз на запрос). Так бухгалтер видит баланс без
доступа к `students` и `attendance` (0031); `student_balance_pick` остаётся
invoker.

### События

`subscription.created/frozen/unfrozen/refunded/transferred`, `attendance.marked`,
`attendance.no_subscription`, `subscription.low_balance` (ровно на остатке 2),
`subscription.exhausted` (на нуле), `subscription.overdrawn` (первый уход в
минус при `allow_negative`), `student.absent_streak` (два пропуска подряд по
времени занятий). Все с дедупликацией по данным в `events`, не по памяти:
остаток пересчитываемый, и без неё правка статуса слала бы событие второй раз.

### Проверка роли в definer-функциях

```sql
if coalesce(public.my_role(), '') not in ('owner', 'admin') then
  raise exception 'Недостаточно прав' using errcode = '42501';
end if;
```

`coalesce` обязателен. `NULL not in (...)` — это `NULL`, и `if` молча не
срабатывает: пользователь с живым JWT и уже отозванным членством проходил любую
такую проверку (0010 закрыла это в шести RPC этапа 4 и четырёх читающих
функциях этапов 0–3; остальные RPC этапов 0–3 держит второй рубеж в
`emit_event`, их черёд — 0011). В RLS-политиках `my_role() in (...)` при NULL
безопасно: строка просто не видна.

## Финансы (0013–0021)

### Два слова, два определения

Одно и то же слово в двух витринах с разными определениями — и отчёты
разъезжаются молча. Поэтому определения здесь, а не в шапках миграций.

| Понятие | Что считается | Где |
|---|---|---|
| **Выручка** (начисление) | `attendance.price_tiyin` по отметкам `deducted = true` занятий в статусе `done`; месяц — по `lessons.starts_at` в поясе центра | `revenue_by_month` / `revenue_by_teacher` / `revenue_by_service` (0021) |
| **Зарплата** | те же отметки: `done` и `pays_teacher`, атрибуция по `attendance.paid_teacher_id` | `calc_salary` (0017) |
| **Касса** | `payments` **и** `expenses` по `paid_at` в поясе центра; расход входит с инвертированным знаком. С 0101 — и переводы между кассами (`cash_transfers`, две ноги одной датой): итог источника честный, сумма по центру не меняется | `cash_by_source` (0021, 0101) |
| **Остаток кассы** (накопительный) | посчитано на последней неотменённой сверке кассы с днём ≤ D плюс движения кассы «после неё» (позже дня сверки, либо в её день и внесены после момента сверки); без сверки — все движения. Первая сверка — начальный остаток. Расхождение сверки — по текущим данным, при чтении. Не путать с «Оборотом за месяц» (`cash_by_source.total_tiyin`, бывшая подпись «Итого в кассе») | `cash_balances_unchecked`, `cash_report` (0102) |
| **Поступления** за день | только `payments` (знак — часть суммы: возврат и корректировка входят) по `paid_at` в сутках центра, расходы не входят; слово «касса» для этого числа не используется | `center_payments_day` (0072): `/cash` в боте (`can_finance`) и `payments_day_summary` в вебе (0100, `can_payments` — и стойке) |
| **Долг** по занятиям | отметки `deducted` без абонемента | `student_balance.debt_tiyin` (0015) |
| **Долг за занятия** (на экранах и в CSV) | долг по занятиям **плюс** перерасход по пакетам (`remaining` счёта занятий, 0087/0089) | `/app/debts` (`student_debt_summary`), `export_debts().lessons_debt_tiyin` (с 0100), `payer_money_summary` |
| **Недоплата** по абонементу (всего) | `price_tiyin − paid_tiyin`, независимо от графика рассрочки — «сколько всего должны» | `subscription_payment_summary`, `installments_view`, `export_debts().subscriptions_unpaid_tiyin` (0018–0020, 0058) |
| **Просрочка** по абонементу | с планом рассрочки — недобор до графика `greatest(base_paid − paid, 0)` плюс **остатки** просроченных строк (`installments_view.row_remaining_tiyin`, state `overdue`), не больше `price − paid`; без плана — вся недоплата немедленно — «кому писать сегодня». До 0100 бралась плановая сумма строк — частично оплаченная строка завышала просрочку | `subscription_overdue_unchecked` (0100, одна копия формулы) → `student_subscriptions_overdue()`, `student_balance.subscription_overdue_tiyin`, `payer_money_summary` |
| **К оплате по строке рассрочки** | `due_through_tiyin` = `greatest(base_paid + cumulative − paid, 0)` — закрыть всё по эту строку включительно (ровно сумма `pay_installment`); `row_remaining_tiyin` = `least(amount, due_through)` — остаток самой строки. У отменённого плана обе 0 | `installments_view` (0100) |
| **Выплачено / к выплате** (зарплата) | выплачено — Σ `expenses` со специалистом и месяцем зарплаты (отмены с минусом); к выплате — итог месяца (снимок или расчёт + корректировки) минус выплачено, минус — переплата | `salary_totals_unchecked` (0101, одна копия) → `salary_summary.paid_tiyin/due_tiyin`, `pay_salary` |
| **Скидка** | цена типа на момент продажи (`subscriptions.list_price_tiyin`) минус цена продажи; только у проданных с 0101 (раньше цену типа не хранили) | `subscription_discounts`, `subscription_discount_totals` (0101) |

«Недоплата» и «просрочка» по абонементу — тоже не взаимозаменяемы, хоть и
похожи внешне. «Недоплата» отвечает на вопрос бухгалтера «сколько нам
вообще должны» и не смотрит на график: семья, оформившая рассрочку и
внёсшая первый платёж, уже недоплатила по этому определению, хоть следующий
платёж и наступит только через месяц. «Просрочка» отвечает на вопрос
администратора «кому писать сегодня» и специально исключает такую семью,
пока её собственный срок не наступил — 0070 завела отдельную функцию, а не
переиспользовала формулу `export_debts`, именно чтобы не звать родителей
раньше срока с живой страницы `/app/debts`. Исключение с 0100: недобор до
графика (внесено меньше базы плана, например после корректировки владельцем)
срочен сразу — график его не покрывает.

Выручка и зарплата — **разные множества**: выручка идёт по `deducted`
(списано с ребёнка), зарплата — по `pays_teacher` (обязательство перед
специалистом). Это две галочки статуса посещения, администратор правит их
независимо («Прогул»: списывает, но не оплачивается). «Маржа = выручка −
зарплата» — не разность по одному множеству; тест 0021 фиксирует
расхождение как ожидаемое. `planned` (отметили, но не нажали «Проведено») и
`cancelled` (отменили после отметок) не входят ни туда, ни туда.

`attendance.pays_teacher` — снимок галочки статуса на момент отметки: смена
галочки старые отметки не меняет. Перевести прошлые отметки статуса на
текущую галочку умеет только `apply_status_pay_to_marks` (0112, `can_finance`,
с даты занятия, с предпросмотром): триггер отметки пропускает новое значение
лишь под транзакционным флагом `logocrm.status_pay_apply` и лишь равное
галочке статуса. Месяцы с живым снимком `salary_runs`, с выплатами
(`expenses.salary_month`) и закрытые `financial_periods` не трогаются — их
правят корректировкой. Ключ `salary_payout:` (специалист, месяц) общий с
`pay_salary` и `approve_salary`.

### Правила витрин

- `security_invoker = true`, `revoke all … from anon, authenticated`,
  `grant select … to authenticated`. Только select: автообновляемая вью с
  грантом на запись — путь мимо `record_payment`.
- Ролевой фильтр в теле (`my_role() in ('owner','admin')` и свой центр): у
  `attendance` есть политика специалиста, у `payments` — родителя, а
  агрегаты центра — не для них. Договорённость держит тест 0021: он
  перебирает **все** вью `public` из каталога — `security_invoker` у
  каждой, а у всех вне белого списка (четыре вью 0004/0005 без `revoke`)
  ещё и «`anon` не читает, `authenticated` не пишет»; новая вью без
  решения в белом списке роняет CI. Пустоту под teacher/parent тест
  проверяет по маскам `revenue_%`/`cash_%`.
- Пояс — центра, один раз на запрос (CTE), не на строку. Месяц витрины
  совпадает с месяцем замка `financial_period_guard` по построению.
- Join только к `lessons`; к `teachers`/`services`/`payers` — нет: под
  `security_invoker` их RLS (`deleted_at is null`) молча уносит строки
  архивного специалиста. Имена резолвит интерфейс. С 0031 сам join живёт в
  `revenue_facts()` (definer, `can_finance`, явный центр): бухгалтер без
  политики на `lessons`/`attendance` видит ту же выручку, что владелец, а
  teacher/parent — по-прежнему ноль строк, не ошибку. Цена — definer
  set-returning не инлайнится, фильтр по месяцу до `attendance` не доходит;
  на объёмах центра принято сознательно (шапка 0031, Р6).
- Ноль в `price_tiyin` — два случая, две колонки: `unlimited_visits`
  (безлимит) и `unpriced_visits` (без абонемента, у услуги нет цены —
  деньги не начислены). Безлимиты в выручку не входят ни одной суммой —
  смотреть кассу. `visits` (на ребёнка) ≠ `lessons` (на занятие).
- Агрегаты — `bigint` с `coalesce(…, 0)`; неизвестный `payments.kind` — в
  `other_tiyin`, чтобы был громким, а не терялся из именованных колонок.
- Месяц без строки — не ноль: отсутствие строки трактует клиент, в одном
  месте.

### Бухгалтер и свободный текст (0031)

Роль `finance` не читает `students`, `payers`, `lessons`, `attendance`
целиком — там свободный текст о семье и занятии (`notes`, `custom_fields`,
`cancel_reason`, `comment`). Колоночных прав по роли нет (ADR-005), поэтому
то, что бухгалтеру нужно, отдают definer-функции без этих колонок; полный
список политик `tenant_registrar_*`/`tenant_finance_*` держит `tests/0031`.

| Функция | Кому | Что |
|---|---|---|
| `students_brief()` | owner, admin, registrar, finance — центр; parent — свои дети; остальным пусто | ученики без `notes`/`custom_fields`/`source`/`gender`; источник строк `student_balance` и экранов бухгалтера. Зеркало RLS `students` для этих ролей: меняешь политику — меняешь здесь |
| `payers_brief()` | owner, admin, registrar, finance; остальным пусто | плательщики с контактами, без `notes`/`custom_fields` |
| `student_debt_problems()` / `student_debt_summary(p_top)` | те же и parent — свои дети; teacher и без сессии пусто | единый источник «должника» (0076): список проблемных детей и итоги по корзинам (invoker над `student_balance` и `students_brief()`); открыты `authenticated` |
| `student_debt_page()` | owner/admin/registrar — всё; finance — без дат занятий; parent — свои дети без контактов; teacher и без сессии пусто | страница `/app/debts` одним запросом (0078): строки `student_debt_problems()` + контакты `payers_brief()` + последнее/ближайшее занятие; invoker, открыта `authenticated` |
| `student_debts()` | те же и parent — свои дети; остальным пусто | долг по отметкам без абонемента, строка на ребёнка; `left join` в `student_balance`. Намеренно не скаляр по uuid: у скалярной формы проверка прав строилась на `not (…)`, а у родителя без `membership.payer_id` сравнение давало NULL — и функция отдавала долг любого ребёнка (найдено ревью написанного кода) |
| `revenue_facts()` | owner, admin, finance; остальным пусто | списанные отметки проведённых занятий — источник `revenue_by_*` |
| `month_open_lessons_count(date)` | owner, admin, finance; иначе `42501` | тот же запрос, что в `close_month`: planned, без состава или с неотмеченным участником. `close_month` вызывает её — одна копия условия |

Отказ у источников строк — пусто, и без прав, и без `auth.uid()`: их читают
вью, а вью обязана вести себя как раньше — ноль строк, не исключение (так же
устроен `cash_by_source`, чей ролевой фильтр остался предикатом в теле).
`42501` — только у скалярного `month_open_lessons_count`: там «0» значит
«можно закрывать», и молчать нельзя.

Обе функции, читающие `attendance` по центру (`revenue_facts`,
`student_debts`), не инлайнятся планировщиком — под них заведён частичный
индекс `attendance (center_id) where deducted`.

### Инварианты `payments` (0013, 0030)

- **Знак — часть суммы**, не отдельный флаг: `payments_sign_matches_kind`
  (`kind = 'payment'` → `amount_tiyin > 0`; `'refund'` → `< 0`;
  `'correction'` — любой). `sum(amount_tiyin)` в любой витрине без `filter`
  по `kind` уже даёт правильную кассу.
- **Переплата** — инвариант только для `kind = 'payment'` с
  `subscription_id`: триггер `payments_recalc_paid_overpay_guard`
  (`payments_no_overpay()`), **AFTER**, по алфавиту после
  `payments_recalc_paid` — значит видит уже пересчитанный `paid_tiyin`, не
  считает прогноз сам. `kind = 'correction'` инвариант сознательно не
  проверяет: единственный путь провести переплату намеренно
  (`docs/Roadmap/stages.md:352-356`). Без списка колонок в `update of` —
  `kind` тоже должен попадать под проверку, отдельный список однажды уже
  давал обойти инвариант правкой не той колонки.
- **Повторный возврат** — частичный unique `payments_refund_once_key on
  payments (subscription_id) where kind = 'refund'`: `refund_subscription`
  сам это тоже проверяет (ради текста ошибки), но гарантия — в индексе,
  переживает прямой insert.

### Что не построено (этап 5)

«План» выручки (таблицы плана нет), pg_cron для `installments_notify`
(этап 6), UI платежей и рассрочек. Дата платежа в `record_payment` приходит
моментом из браузера, у `record_expense` — днём по поясу центра; перед UI
платежей привести к одному виду.


## Уведомления (0032–0034)

Первый этап, на котором `events` кто-то читает. Читает n8n: ходит в
PostgREST ролью `bot_worker` и забирает пачку. Почему не наоборот —
[ADR-008](Decisions/ADR-008-event-delivery.md).

### Роль `bot_worker`

Ни одного табличного гранта — только `execute` на функции очереди,
планировщиков и бота. Не `service_role`: у того остаются почти все таблицы
(`0024` снимал гранты только у `public`/`anon`/`authenticated`; 0079 закрыла
лишь outbox, аудит и денормализации), и ключ
n8n открывал бы карточки детей всех центров мимо узких функций 0031.

### Роль `public_booking`

Та же схема, что у `bot_worker`, для публичной витрины записи `/book/[slug]`
(0057): ни одного табличного гранта, только `execute` на функции витрины
(`booking_center_info`, `booking_teacher_busy`, `submit_booking_request`; с
0109 — `booking_free_slots`, `submit_waitlist_entry`). `statement_timeout`
роли — 5 секунд (0109).
Не `anon` — анонимный ключ Supabase лежит в браузерном бандле, а параметры
RPC были бы под контролем атакующего (rate limit по count(*) не устоял бы);
не `service_role` — тот же довод, что у `bot_worker`. JWT без `sub` заводит
владелец, используется только в `apps/web/lib/supabase/booking.ts` на
сервере (`SUPABASE_BOOKING_JWT`, не `NEXT_PUBLIC_*`).

Анонимный путь пишет только `booking_requests` — заявку на подтверждение,
не `students`/`lessons` напрямую (иначе публичный `EXCLUDE`-конфликт
`lessons_teacher_no_overlap` даёт отказ в обслуживании на расписание
специалиста). Подтверждает и превращает в ученика+занятие уже стойка
(owner/admin/registrar) через `confirm_booking_request` — обычная
`authenticated`-сессия, `can_front_desk()`.

`emit_event` (0002) требует `auth.uid() is not null` — у `public_booking`
его нет, поэтому заявка идёт через `emit_event_unchecked` (0018), как у
`bot_worker`.

### Очередь

| Функция | Что делает |
|---|---|
| `claim_events(limit)` | Забирает пачку: `for update skip locked` против двух прогонов, `order by id` на результате — иначе «абонемент закончился» обгонит «осталось 2» |
| `ack_events(ids)` | Закрывает — только то, что помечено `claimed_at` |
| `fail_events(ids, error)` | `attempts + 1`, возврат в очередь; на третьем провале терминал и `event.failed` (но не для самого `event.failed`) |
| `release_stale_claims(interval)` | Воркер умер между claim и ack: возвращает через `fail_events`, то есть с ростом `attempts` |

Колонки `events`: `claimed_at`, `attempts`, `last_error`. Все функции с
обратной проверкой `auth.uid() is not null` → 42501: очередь исполняется
только вне пользовательской сессии.

### Планировщики

`lesson_reminders()` — занятия в ближайшие 18 часов, по одному событию на
занятие; отметка в `lesson_reminders_sent` (первичный ключ и есть
инвариант, таблица закрыта на запись всем — колонку в `lessons` можно было
бы переписать `PATCH`-ом).

`daily_digest()` — сводка центру с местных 08:00, один раз в день
(`center_digest_runs`). Считает `subscription_state_unchecked`, а не
гейтованную версию: без пользователя та возвращает NULL, и счётчик молча
был бы нулевым.

`installments_notify()` (0020) — грант переехал с `service_role` на
`bot_worker`.

### Telegram

`telegram_accounts` — единственная не центровая таблица проекта: чат
принадлежит человеку, а членств у него может быть несколько. Уникальность
— частичными индексами `where unlinked_at is null`, поэтому отвязка и
повторная привязка проходят, а история остаётся.

`bot_today`, `bot_balance`, `confirm_lesson` ходят **мимо RLS** и потому
выписывают видимость заново: специалисту — его занятия, родителю — его
дети (через `lesson_participants`, иначе групповые занятия не видны),
бухгалтеру — ничего. Непривязанный чат получает отказ, а не пустой ответ.

**Действия специалиста из бота (0071):** «Отметить» (посещение кнопками
со статусами центра) и «Заметка» (текст одним сообщением → черновик
`lesson_notes`, `soap.objective`). Контекст «чат ждёт следующего шага» —
`bot_pending_actions`: один живой на чат, кнопка несёт один uuid, второй
лежит в контексте (лимит 64 байта). Права — белым списком ролей и
перепроверяются на каждом шаге; занятие — только сегодняшнее в поясе
центра; read-only — явная `bot_assert_writable` (guard 0050 контур бота не
покрывает). Существующую отметку бот не переписывает (другой статус —
отказ «на экране»). `bot_today` с 0071 отдаёт `starts_local` (время в
поясе центра) и `can_mark`/`can_note`.

**Триггеры посещения эмитят через `emit_event_internal`** (0071 Р1): у
`emit_event` гейт `auth.uid()`, и из контура `bot_worker` любая отметка
падала бы 42501. `emit_event_internal` — без грантов вовсе, только из тел
definer-триггеров; для RPC остаётся `emit_event` (сессия) и
`emit_event_unchecked` (воркер без сессии). Заметка из бота остаётся
черновиком: утверждение требует `parent_summary` (0047 Р3), его пишет
человек на экране. Три забора вокруг текста заметки (0071 Р17/Р18):
«ждём диктовку» держится до записи черновика ИИ (`consumed_at` ставится
при приходе файла — до Whisper, поэтому одного `consumed_at is null`
мало), чужой черновик не дописывается (автора дописки в контуре бота не
фиксирует ничто), ответ на устаревший ForceReply-промпт отвергается по
`prompt_message_id` ↔ `reply_to_message` (иначе текст лёг бы в карту не
того ребёнка). `bot_pending_actions` — в deny-list экспорта: `chat_id` —
не данные центра.

**Финансы в боте — только просмотр (0072).** `/debts` (owner/admin/
registrar/finance) и `/cash` (owner/admin/finance) отдают готовый русский
текст по каждому центру пользователя; специалисту и родителю — 42501 с
текстом, не пустой ответ. Ввода и изменения денег из бота нет намеренно: в
контуре `bot_worker` нет `auth.uid()`, и «кто провёл платёж» нигде не
фиксируется. Вся логика долга сессионная (`student_debts`, `students_brief`,
`student_subscriptions_overdue` берут центр и роль из claims и без сессии
молча пусты), поэтому помощник `bot_debts_center` **после проверки роли по
`memberships`** локально подменяет `request.jwt.claims` и читает
`student_balance` теми же функциями, что экран — второй копии правил долга
нет. Заборы подмены: помощник без грантов ни у кого (иначе «стать любым
пользователем» по ключу бота); только `set_config(..., true)`
(transaction-local; `false` пережил бы транзакцию на соединении пула);
прежнее значение возвращается ручным откатом, единственный выход — внизу;
самопроверка `auth.uid()`/`current_center()`/`can_payments()` после подмены —
иначе сессионные функции молча вернули бы «долгов нет»; внешние функции
STABLE (PostgREST исполняет их в read-only транзакции); сами помощники —
`security invoker`, чтобы случайный будущий `grant` не открыл данные. Вызывать
`bot_debts_center` можно только из STABLE-обёртки или под
`set transaction read only`: из cron/воркера в пишущей транзакции запись в окне
подмены прошла бы от чужого имени (важно для сводки 0073). Команды — только в
личном чате: у групп `chat_id` отрицательный, а личность в боте — это чат, не
автор сообщения (иначе список должников увидела бы вся рабочая группа).
Функциональный
`SET "request.jwt.claims"` на Supabase запрещён (permission denied) — отката
через SET-клаузу не существует. Два итога долга не складываются (долг за
занятия и просрочка по абонементам — разные деньги), «остаток исчерпан» — не
долг. **Единый источник «должника» (0076):** `student_debt_problems()` —
список проблемных детей (долг за занятия, перерасход, просрочка по абонементу,
исчерпанный остаток; порядок `sort_tiyin desc, full_name, student_id`) и
`student_debt_summary(p_top)` — итоги по корзинам, число уникальных детей
(`debtors_n`) и топ. Обе — `security invoker` над сессионными `student_balance` и
`students_brief()` (права по роли внутри: owner/admin/registrar/finance — весь
центр, parent — свои дети, teacher и без сессии — пусто), открыты `authenticated`.
Их читают `/app/debts`, дашборд админа, ассистент («Должники») и бот `/debts`
(`bot_debts_center` зовёт тот же агрегат под подменой claims). Итоги считает
SQL, а не TypeScript по строкам: PostgREST режет ответ по `max_rows` (1000).
Выровнены в 0077: `{debt}` утренней сводки (`digest_debt_text` зовёт
`bot_debts_center` от имени владельца центра, иначе администратора; сбой расчёта —
текст «не удалось посчитать — см. /debts», сводка не падает; `payload.debt_tiyin`
пишется `daily_digest`, но больше не читается) и `bot_balance` (по центрам
родителя через invoker-помощник `bot_balance_center` с подменой claims, как
`bot_debts_center`; долг за занятия = долг + перерасход, просрочка по абонементу
— отдельной колонкой). `export_debts()` выровнен в 0100: `lessons_debt` —
долг + перерасход; «недоплата» — по-прежнему другое определение, чем «просрочка». Записано долгом: при смене
плательщика/роли между расчётом и доставкой (0060) `{debt}` считается на момент
доставки, а не создания события; `{overdue}` (просроченные рассрочки) и `{low}` —
из payload на момент создания, и «просрочка по абонементам» в `{debt}` (абонемент
без плана рассрочки просрочен сразу, 0070) может стоять рядом с «просроченных
рассрочек — 0»; сбой расчёта `{debt}` оставляет только `raise warning` в логе.
Выровнены
TypeScript-читатели над `student_balance`: кабинет родителя
(`dashboard-parent.tsx` — «Долг за занятия» = долг + перерасход и отдельная строка
про просрочку по абонементу) и колонка «Долг» ассистента в `student_info`. `/app/debts` читает всё
одним вызовом `student_debt_page()` (0078, invoker): строки `student_debt_problems()`,
контакты из `payers_brief()` (удалённый плательщик — без контакта, `payer_id` сырой),
последнее занятие (начавшееся, не отменённое, не удалённое) и ближайшее (planned).
Finance получает строки без дат занятий (ему закрыт `lesson_participants`), parent —
свои дети без контактов. Раньше страница добирала уроки без лимита и `.in(ids)`.

**Сводка дня и поступления (0073).** Переменная `{payments}` шаблона
`digest.daily` — «за ДД.ММ: сумма (операций: N)» или «за ДД.ММ: платежей не
было», за сутки центра ДО даты сводки. Считается в `event_messages` при
доставке через `center_payments_day`, а не берётся из payload: `emit_event`
была открыта любой роли центра (до 0075) и проверяла только членство, не тип
события — цифра из payload подделывалась бы под подписью настоящей сводки (дыру закрыла 0075 —
`emit_event` больше не открыта клиенту; пересчёт при доставке остался защитой в
глубину: payload собирают definer-RPC, и часть его полей задаёт пользователь). Побочно: `daily_digest`
не менялась, контракт не менялся. (`{debt}` сводки до 0077 брался из
`debt_tiyin` payload и расходился с `/debts`; с 0077 считается тем же источником.)
Центр для суммы берётся только из `events.center_id` (его проверяет
`emit_event`), не из `payload->>'center_id'` — иначе родитель центра A читал
бы поступления центра Б через владельца A. Дефолты платформы обновлялись по
точному совпадению старого текста; строки центров с точной копией старого
дефолта — тоже (`saveTemplate` при любом сохранении, даже переключении
«Отправлять», пишет строку центра с полным текстом формы; иначе владелец, ничего
не менявший, остался бы без новой фразы молча). Тексты центров, где хоть один
знак отличается, не тронуты.

### Шаблоны и журнал

Дефолты платформы — строки `message_templates` с `center_id is null`;
строка центра перекрывает их (`order by center_id nulls last`). Копий при
создании центра нет: копия заморозила бы формулировку на дату создания.

`event_messages(event_id)` собирает «кому и какой текст»: получатели,
подстановка `{child}` и формат денег — всё в SQL, чтобы предпросмотр на
экране и отправка не разошлись. С 0035 отдаёт ещё две колонки: `subject_id`
— о ком сообщение, и `action` — готовые подпись и `callback_data` кнопки,
которые n8n кладёт в `reply_markup` как есть.

Две вещи, которые повторяются при каждой новой ветке `event_messages` и
забываются (0032, 0035, 0047): **шов** — события нового типа, накопленные
до миграции, закрываются `processed_at = now()` в той же миграции, иначе
первый `claim_events` после деплоя разошлёт историю; и **переменные по
каналу** — если текст не должен покидать telegram (`{summary}`, имя
ребёнка в сообщении специалисту), в другой канал переменная приходит
пустой строкой, а не отсутствует: `render_template` оставляет неизвестный
плейсхолдер в тексте буквально.

Формат `callback_data` — `c:<event_id>:<student_id>`, а не пара uuid:
Telegram ограничивает поле 64 байтами, а два uuid с префиксом дают 81, и
кнопка просто не отправилась бы. Занятие по событию находит
`confirm_lesson_by_event`, она же не даёт подтвердить приход на занятие,
которое уже прошло или отменено — кнопка в переписке живёт дольше занятия.

`notification_log` — машина состояний: `pending` при захвате, дальше
`sent`/`failed`/`no_channel`/`skipped`, и `failed → pending` только пока
`attempts < 3`. Переходы держит триггер. Уникальность —
`unique nulls not distinct (event_id, recipient_user_id, channel,
subject_id)`: строка «получателей нет» имеет пустого получателя и не должна
копиться, а ребёнок в ключе появился в 0035 — без него у родителя двоих
детей в одном групповом занятии второе сообщение попадало на ту же строку
и молча не уходило. Обязательность `subject_id` для сообщений о ребёнке
держит отдельный триггер: список исключений обратный (`digest.daily`,
`event.failed`), чтобы новый тип события был защищён по умолчанию.
Политики `tenant_finance_*` у журнала нет — в тексте имя ребёнка и
остаток (0031).


## Клиническое ядро (0036)

Восемь таблиц: `goal_stages`, `diagnostics`, `goals`, `goal_progress`,
`exercise_library`, `homework`, `homework_exercises`, `lesson_notes`.

**Упражнение «только специалист» в ДЗ не выдаётся (0081).** Тег проверяет
триггер `homework_exercises_check_center_refs` через
`exercise_is_specialist_only(tags)` (регистр и пробелы по краям не важны;
TS-зеркало `isSpecialistOnly` в `packages/core` только скрывает кнопки).
Проверяется новая выдача — insert, смена `exercise_id` или `center_id`, возврат
из архива; выданное до появления тега остаётся и мягко удаляется, как и строка
с удалённым упражнением. Для упражнений центра тег — самоограничение центра
(`save_exercise` его не запрещает снять); для платформенных теги меняет только
миграция.

**Родитель видит только упражнения из ДЗ своих детей (0082).** Политика
`exercise_library_read_all`: owner/admin/teacher — вся библиотека (роли явным
списком), parent — `id in (select parent_exercise_ids())`: упражнения из живых
строк живых ДЗ живых своих детей в текущем центре, кроме «только специалист».
`parent_exercise_ids()` — definer рядом с `homework_exercises` (без неё политика
упёрлась бы в RLS ДЗ), подзапрос считается один раз на запрос. registrar/finance
— по-прежнему ничего. Список ролей теперь и в этой политике, не только в
`clinical_role_allowed`. Web родителя названий упражнений в ДЗ пока не показывает.

**Видимость строже, чем у всего остального.** Регистратор и бухгалтер не
получают ни одной строки — включая справочник этапов и библиотеку
упражнений: через них видно, над чем центр работает. Специалист видит
клинику ребёнка, с которым у него есть **неотменённое** занятие
(`clinical_teacher_sees`); архивный ребёнок не виден. Отменённое занятие
доступа не даёт: иначе ошибочная запись, отменённая через минуту,
открывала бы диагнозы навсегда.

**Родителю таблицы закрыты целиком.** Он ходит через
`student_diagnostics_brief`, `student_goals_brief`, `student_notes_brief`
— функции, в возвращаемом типе которых колонок `sounds`, `speech_areas`,
`raw_transcript`, `soap` и `goal_progress.note` нет физически (ADR-005,
третье применение приёма). Черновик заметки не отдаётся ни при каких
условиях. Состав заданий родитель видит через
`clinical_homework_visible` — иначе ДЗ приходит без названий упражнений.

### Заключение как справочник (0059)

`diagnostics.conclusion_code` → `speech_conclusions` (по Левиной: норма,
ФНР, ФФНР, ОНР I–IV, ЗРР); клинические формы и направления — junction
`diagnostic_clinical_forms` / `diagnostic_referrals` (форма
`homework_exercises`: `deleted_at` + частичный unique — снятая форма
остаётся историей). Три справочника **глобальные**, как `funnel_stages`,
но с `is_active`: вывести код из оборота, не трогая строки, на которые он
ссылается. Запись — только `record_diagnostic`/`update_diagnostic`
(новые параметры в конце сигнатуры), `update_diagnostic` берёт `for
update` по строке `diagnostics` до правки связок: без замка две сессии
складывают два заключения в одно. `null` = «не передано», `'{}'`/`'[]'`
= «очистить».

Видимость связок — `clinical_diagnostic_visible(uuid)`: круг самой
`diagnostics` (owner/admin, teacher через `clinical_teacher_sees`), **без
родителя** — `clinical_visible_to_caller` его включает, и родитель
прочитал бы «направлена к психиатру» прямым запросом. Родителю через
`student_diagnostics_brief` уходит только `conclusion_name`.
`archive_diagnostic` гасит связки каскадом: `tenant_admin` на junction
фильтрует по своему `deleted_at`, не по диагностике.

Фильтр «все с ОНР III» в списке учеников — `student_conclusions()`
(роль внутри): `diagnostics` закрыта стойке и бухгалтеру, а embed отдал
бы им пустой массив без ошибки. `export_center_lookups()` — справочники
в выгрузку центра: коды в junction без них нечитаемы (0056, находка 11).
`null` в `conclusion_code` — и «до 0059», и «не определено» (Р11).
Подсказка из `speech_areas` — фаза 2, `suggest_speech_conclusion` (0061),
без своей таблицы.

### Подсказка заключения из speech_areas (0061)

`suggest_speech_conclusion(speech_areas jsonb) returns text` — чистая
функция (`language sql immutable`, ни одной таблицы), вычисляется на
чтении, не хранится. Первый план — денормализованная таблица-кеш с
AFTER-триггером — архитектор развернул: каст jsonb внутри триггера ронял
бы сохранение диагностики на любом кривом значении (свободный `jsonb` без
констрейнта, `record_diagnostic` открыт `authenticated`), а кеш протухал
бы без бэкфилла и пересчёта при смене эвристики. Вычисление на чтении
убирает разом таблицу, RLS, триггер, экспорт и `is_active`-проверку.

«Нарушено» — значение ≤ 2 на шкале `[1,5]` (порог владельца, 24.09.2026);
вне диапазона или нечисловое — как отсутствующий ключ. Нужны все пять
канонических ключей (`звукопроизношение`/`фонематика`/`лексика`/
`грамматика`/`связная речь`, зашиты литералами в обеих реализациях) —
иначе `null` («недостаточно данных», не догадка). Уровень ОНР **не**
угадывается: любое нарушение в лексике/грамматике/связной речи даёт общий
флаг `onr_suspected` (не код справочника — коллизия с `speech_conclusions`
проверена в pgTAP), а не `onr_1..onr_4` — уровень из среднего трёх шкал
перепутал бы тяжесть местами и не мог бы отличить ОНР I от ЗРР без
возраста ребёнка на входе. `zrr` не предлагается никогда — возрастная
категория, не выводится из баллов по областям. `norm` тоже не
предлагается никогда (находка ревью написанного SQL): функция не видит
`diagnostics.sounds` — карту звуков той же формы; пять шкал в норме при
искажённых звуках дали бы кнопку «Применить: Речь в норме», хотя дислалия
налицо. `null`, таким образом, означает и «недостаточно данных», и
«нарушений по шкалам не найдено» — для подсказки-намёка это не критично
(в отличие от `diagnostics.conclusion_code`, где два смысла `null`
разбираются отдельно, Р11 0059).

Источник истины — эта функция; `packages/core/src/nosology.ts` — зеркало
для мгновенной подсказки в форме, пока специалист печатает баллы (без
похода в базу на каждое изменение поля); один и тот же пронумерованный
список случаев — и в pgTAP, и в Vitest. Сегодня функцию вызывает только
pgTAP — приложение считает подсказку в браузере через TS-зеркало;
единственное, что удерживает реализации от расхождения, — совпадение
тестовых случаев, а не общий вызывающий код. Подсказка никогда не
проставляется в `conclusionCode` сама —
только кнопка «Применить» в `diagnostics-panel.tsx`.

### Анамнез — первый раздел речевой карты (0063)

`student_anamnesis` — профиль, не история: одна строка на ребёнка
(`unique(student_id)`, суррогатный `id` — иначе `audit_log` не адресуется
по `row_id`), собирается на первичке и дозаполняется. Беременность/роды,
ранние вехи развития и речи, заболевания, наследственность, условия
воспитания, слух/зрение на момент сбора. Родителю не видна ни в каком виде
(ADR-005) — чувствительнее, чем `sounds`/`speech_areas`: третьи лица,
наследственность.

Запись — единственный RPC `set_student_anamnesis(uuid, jsonb, timestamptz)`.
`jsonb`-патч с белым списком из 17 ключей вместо растущей от раздела к
разделу позиционной сигнатуры: ключ есть (даже со значением `null`/`""`) —
записать или снять поле, ключа нет — не трогать. Оптимистичная блокировка
по `updated_at` (`select ... for update`) — при правке существующей строки
`p_expected_updated_at` обязан совпасть, иначе `22023` без автоповтора.

Видимость — `clinical_student_visible(uuid)`, единая для всего
клинического блока (owner/admin, или teacher через `clinical_teacher_sees`);
`clinical_diagnostic_visible` (0059) с этой миграции — тонкая обёртка над
ней. Первое заполнение (анамнез чаще собирают ДО первого занятия) доступно
любому teacher центра; автор такой записи сохраняет к ней доступ и дальше,
даже без `clinical_teacher_sees` (приём 0038/0059 Р18) — но это исключение
не должно обходить проверку «ученик жив»: `created_by = auth.uid()` в
политике обязан идти через отдельную `student_alive(uuid)` (security
definer), а не через inline `exists(select ... from students)` — та
выполнялась бы от вызывающей роли и сама упиралась в RLS `students`
(`students_teacher_read_own` — только по `primary_teacher_id`), пряча
запись от собственного автора. Поймано только реальным CI, не ревью.

UI — `anamnesis-panel.tsx`: сводка заполненных полей всегда, форма —
по кнопке «Заполнить»/«Редактировать»; `key` формы — `updatedAt` строки,
иначе после сохранения React 19 не гарантирует, что неконтролируемые поля
покажут свежие значения с сервера.

### Артикуляционный аппарат — второй раздел речевой карты (0065)

`student_articulation` — той же формы профиль, что `student_anamnesis`
(0063), но ОТДЕЛЬНОЙ таблицей: иначе исключение автора анамнеза бесплатно
открыло бы и осмотр, `updated_at` двух разделов гасил бы правки друг друга
ложным «изменили параллельно», а `audit_log` перестал бы различать раздел.
Строение и подвижность губ/зубов/прикуса/нёба/языка/уздечки — фиксированные
клинические находки, не свободный текст.

Значения — латинские коды (`normal`/`limited`/`paretic`/…), не русские
слова в колонке (как `students.status`, `payments.kind`): правка
формулировки не должна быть миграцией данных. Русский текст — в
`apps/web/lib/errors.ts` (`CHECK_MESSAGES`), с ИМЕНОВАННЫМИ constraint —
безымянный автоконстрейнт при следующей правке набора значений сменит имя
молча, и `23514` перестанет матчиться. Список допустимых кодов живёт РОВНО
в одном месте — `CHECK` на колонке; `set_student_articulation` проверяет
только форму значения (`jsonb_typeof`), не членство в списке — две копии
списка расходятся, и RPC начинает отбивать код, который таблица бы
приняла, что хуже отсутствия проверки. Четыре поля, где находки реально
сочетаются (`lips_structure`, `teeth`, `soft_palate`, `tongue_structure`),
— `text[]` с `<@` (образец `notification_event_types.channels`, 0051), не
одно значение.

Круг доступа — `clinical_teacher_sees` ИЛИ назначенный `primary_teacher_id`
(`student_primary_teacher(uuid)`, security definer), СИММЕТРИЧНО чтению и
записи, не только «первому заполнению»: асимметричный вариант (primary_teacher_id
открывает только создание первой записи) воспроизводил тот же тупик, что
0063 Р10 чинила по CI — назначенный специалист без занятия видел бы пустую
страницу и тут же получал 42501, пытаясь её заполнить. Сравнение
`created_by = auth.uid()` в проверке прав — только через `coalesce(...,
false)`: при `created_by is null` (строки ещё нет, или заполнено мимо RPC)
голое `=` даёт SQL `NULL`, а `if not (... or NULL ...)` в plpgsql трактует
`NULL` как «не сработало» и пропускает `raise` — посторонний специалист
проходил бы проверку прав молча. Пойман только вторым проходом ревью, не
первым и не pgTAP до правки.

### Слоговая структура — третий раздел речевой карты (0066)

`syllable_assessments` — в отличие от анамнеза (0063) и артикуляционного
аппарата (0065), ИСТОРИЯ, не профиль (решение владельца 24.09.2026): новая
строка на каждое обследование, `deleted_at`/архивация, не правка на месте
— слоговую структуру пересдают, чтобы отследить прогресс. Смоделирована на
`diagnostics` (0059): та же связка `record_/update_/archive_`, а не
`set_*`-патч профилей. Таблица без префикса `student_` — история в проекте
всегда носит голое имя (`diagnostics`, `goals`, `homework`, `lessons`,
`attendance`); обратное правило («`student_*` всегда 1:1 профиль») не
универсально — `student_payers` тем же префиксом называет связку M:N.

`affected_classes` (коды `'1'..'14'`, 14 классов слоговой структуры по
А.К. Марковой) и `error_types` (`omission`/`permutation`/…) — ДВА
НЕЗАВИСИМЫХ `text[]`, не связка «какая ошибка на каком классе» через
junction-таблицу: решение владельца, проще и быстрее для первой версии,
соответствует тому, как это обычно фиксируют в бумажной речевой карте
(«нарушены классы 5, 7, 9; преобладающие ошибки: пропуск слога, упрощение
стечений»), без привязки ошибки к конкретному классу. `<@` держит
принадлежность набору, отдельный `cardinality(...) <= N` — верхнюю
границу (тот же образец `notification_event_types.channels`, 0051, но `<@`
не ловит дубли и не задаёт порядок сам по себе): `record_`/`update_`
дедуплицируют и сортируют массивы перед записью — числовой порядок для
классов (`order by length(x), x`, НЕ `::int`: каст на произвольном мусоре
падал бы 22P02 раньше, чем insert дойдёт до настоящего 23514 — поймано
только реальным CI, не ревью; лексикографический дал бы `'10'` раньше
`'2'`), алфавитный для типов ошибок. `record_` также требует хотя бы одно
содержательное поле (`affected_classes`/`error_types`/`conclusion`) —
иначе пустой вызов создавал бы запись, неотличимую на экране от
«обследован, нарушений нет». `conclusion` — тот же сентинел, что
`conclusion_code` в 0059: `''` снимает, `null` не трогает.

Restrictive-политика — точная копия образца 0063/0065:
`student_alive(uuid)` держит ВСЕХ, включая owner/admin, без исключений.
Первая версия плана исключала owner/admin, рассуждая, что архивация
ребёнка иначе стёрла бы историю с экрана владельца — рассуждение отклонено
на ревью написанного SQL: `students.deleted_at` нигде в приложении не
выставляется (`archive_student` пишет `status`, не `deleted_at`), сценарий
не наступает уже сегодня, а исключение снимало реальный слой защиты без
всякой компенсации — тот же класс дыры, что 0059 Р14 (permissive без
restrictive-backstop). Круг доступа на запись симметричен чтению и двум
другим разделам речевой карты на той же карточке (Р3): `clinical_teacher_sees`
ИЛИ `student_primary_teacher` ИЛИ авторство, не только «первое заполнение»
— иначе один экран вёл бы себя по-разному в трёх соседних разделах.
Ветка `teacher` в `update_syllable_assessment` держит `student_alive`
явно: `update_diagnostic` этого не делает (дыра, унаследованная не сюда),
автор проходил бы правку даже когда занятие отменили и ребёнок
архивирован.

Гранты — только `select` (запись строго через RPC), не `select+insert+update`,
как у `diagnostics` (0036): сознательное отличие, не недосмотр — у
`diagnostics` нет собственных инвариантов на insert мимо функции только
потому, что так сложилось исторически.

Дубль обследования за один день (двойной клик на «Сохранить» без
оптимистичного UI) сознательно не ограничен `UNIQUE(student_id, date)` —
клинически возможны два обследования в один день (утро/вечер, до и после
занятия), а форма и так не даёт повторно нажать раньше ответа сервера.
Родителю не видна ни в каком виде (ADR-005) — тот же класс данных, что
анамнез и артикуляция.

### Просодика — четвёртый раздел речевой карты (0067)

`prosody_assessments` — ИСТОРИЯ, как слоговая структура (0066), не профиль:
новая строка на каждое обследование. Форма колонок — как
`student_articulation` (0065), не как 0066: шесть отдельных категориальных
`text`-полей с `CHECK` на закрытый список кодов (`tempo`, `rhythm`,
`intonation`, `breathing`, `voice`, `logical_stress`), не массивы — находки
не комбинируются друг с другом внутри одного обследования (темп один, а не
несколько сразу). Код нормы — ОДИН И ТОТ ЖЕ `'normal'` во всех шести полях
(не `'expressive'` у интонации, не `'correct'` у ударения): вопрос «раздел
в норме?» из TS не должен собирать карту из шести разных литералов. `NULL`
— «не оценивалось», `'normal'` — «оценили, нарушений нет»: `NULL` как норма
отвергнут на плане ревью — строка, где дыхание не оценили, не должна
ЛОЖНО утверждать «дыхание в норме» (та же цена ошибки, что
`student_balance.lessons_left`, только здесь неоднозначность была бы у всех
шести полей сразу). `'monotone'` встречается и в `intonation`, и в `voice`
— подписи в UI обязаны быть per-field картой, не плоским `Record<code,
label>`.

Инвариант «хотя бы одно содержательное поле» — ИМЕНОВАННЫЙ CHECK на
таблице (`num_nonnulls(...) >= 1`, `prosody_assessments_not_empty`), не
только проверка в `record_`: в 0066 массивы (`not null default '{}'`)
сделали табличный CHECK неудобным, и guard остался только в RPC — но
полный-снимок форма правки даёт прямой путь стереть все поля через
`update_` в обход `record_` целиком. Здесь все поля скалярные — констрейнт
пишется в одну строку и держит дыру закрытой на уровне схемы. Сентинел
`''`/пробел → `null` — на ОБЕИХ функциях (`record_`/`update_`), для всех
семи текстовых полей: голый `select` «не выбрано» шлёт `''` и при создании
тоже, не только при правке; `nullif(trim(...), '')` ловит и пробел, не
только пустую строку — иначе случайный пробел в `conclusion` тихо обходил
бы `prosody_assessments_not_empty` (найдено вторым проходом ревью).

`student_alive(student_id)` в `update_prosody_assessment` — общее
предусловие для ВСЕХ ролей, включая owner/admin, не только ветки teacher
(найдено вторым проходом ревью: restrictive-политика уже держит эту
границу на чтение для всех без исключения, `update_` без такой же проверки
для owner/admin был бы ýже на чтение, чем на запись). `archive_` этой
проверки не получает сознательно — архивировать старую запись удалённого
ребёнка не запрещено.

Специалист в `p_teacher_id`/`my_teacher_id()` — не архивный
(`teachers.deleted_at is null`): проверка ОДНА, после ветвления
teacher/owner-admin, а не внутри одной из веток — `archive_teacher` (0017)
ставит только `teachers.deleted_at`, не трогая `membership` (отзыв доступа
— отдельное действие, `revoke_membership`, 0050), и путь `my_teacher_id()`
архивного специалиста иначе проходил бы молча, если владелец забыл отозвать
доступ отдельно (найдено вторым проходом ревью — первая редакция проверяла
только путь owner/admin).

Составной FK на `teachers` — `on delete set null (teacher_id)`, СО СПИСКОМ
колонок (0022), не голый `on delete set null` (без списка Postgres
зануляет ВСЮ составную пару, включая `center_id not null`, и любое
физическое удаление `teachers` падает загадочным not-null violation
вместо тихого каскада) — у 0036/0066 был тем же долгом, закрыт 0069.

Индекс `(student_id, date desc, created_at desc)` — два обследования в
один день (0066 разрешил это сознательно) не должны сортироваться
недетерминированно. Индекс САМ ПО СЕБЕ порядок не гарантирует — гарантия
приходит из запроса/RPC, который читает историю: `.order('date',
{ascending:false}).order('created_at', {ascending:false})` в `page.tsx`
(тот же пробел был в UI 0066 сразу после мержа — тай-брейк на `created_at`
добавлен туда же при добавлении UI 0067, PR с UI просодики). Для UI этого
раздела — та же дисциплина с самого начала, не постфактум.

Родителю не видна ни в каком виде (ADR-005) — тот же класс данных, что
анамнез и артикуляция.

### Чтение-письмо — пятый, последний раздел речевой карты (0068)

`reading_writing_assessments` — ИСТОРИЯ, как слоговая структура и
просодика, но сочетает ОБЕ формы данных, которые в 0066/0067 были
разделены: скалярные категориальные поля (как 0067) И два независимых
`text[]` (как 0066) — чтение и письмо оцениваются вместе на одном
обследовании, но имеют разную структуру находок. `reading_method`
(способ чтения: по буквам/по слогам/слого-словами/целыми словами) —
ОПИСАТЕЛЬНАЯ шкала прогрессии, у неё сознательно НЕТ кода `'normal'`, в
отличие от `reading_pace`/`reading_comprehension`/`writing_quality`:
способ чтения ожидаемо разный по возрасту, это не ось «норма/нарушение».
Вывод одной колонки из контракта 0067 «единый `normal` во всех
категориальных полях» держится не только на комментарии, но и на pgTAP-
заборе, который сверяет присутствие/отсутствие `'normal'` прямо в текстах
CHECK — иначе будущая функция «раздел в норме?», перебирающая текстовые
поля, пометила бы ребёнка, освоившего чтение целыми словами, как
нарушение.

`num_nonnulls()` объявлена `VARIADIC "any"` и МОЛЧА принимает массивы,
считая `'{}'` за non-null — сунуть `reading_errors`/`writing_errors`
внутрь `num_nonnulls` дало бы инвариант «хотя бы одно поле», который
ВСЕГДА истинен (не падает — врёт, что хуже отсутствия проверки). Формула
раздельная: `num_nonnulls(<пять скаляров>) >= 1 or
coalesce(cardinality(reading_errors),0) > 0 or
coalesce(cardinality(writing_errors),0) > 0` — `coalesce` держит инвариант
живым, даже если `not null` у массивов снимут следующей миграцией
(`false or NULL or false` = `NULL`, CHECK иначе пропускает такую строку
молча).

`writing_quality` (`normal`/`impaired`) — поле, которого не было в
исходном плане: без него `'{}'` в `writing_errors` означал бы ОДНОВРЕМЕННО
«не оценивалось» и «оценено, ошибок нет» (та же цена ошибки, что
`student_balance.lessons_left`) — у чтения такая ось есть
(`reading_comprehension`), у письма не было никакой. Отдельный именованный
CHECK (`reading_writing_assessments_writing_consistency`) запрещает
`writing_quality = 'normal'` одновременно с непустым `writing_errors` —
нашёл второй проход ревью: без него полный-снимок форма правки могла
сохранить «в норме» и список нарушений разом, если специалист забыл
переключить одно после правки другого.

Проверка архивного специалиста — ОДНА, после ветвления teacher/owner-
admin (урок 0067: первая редакция 0067 проверяла только путь owner/admin,
путь `my_teacher_id()` уволенного специалиста с живым `membership`
проходил молча). `student_alive` в `update_` — общее предусловие для ВСЕХ
ролей, включая owner/admin (урок 0067): restrictive-политика уже держит
эту границу на чтение для всех без исключения, запись не должна быть шире.
`archive_` этой проверки не получает — архивировать старую запись
удалённого ребёнка не запрещено.

`reading_errors` и `writing_errors` — РАЗНЫЕ множества кодов, хотя
некоторые текстовые коды совпадают (`'omission'`, `'permutation'`) и
пересекаются с `syllable_assessments.error_types` (`'substitution'`) —
каждый CHECK проверяет только свою колонку, это безопасно на уровне
схемы; риск — в будущем UI (общая TS-константа кодов, общий
`Record<code,label>`, общий префикс имени поля формы) — решать в задаче
на UI, не здесь. Верхние границы `cardinality` (6 и 8) равны числу кодов
в своих же `<@`-списках и после дедупа в RPC сегодня недостижимы — pgTAP
держит их самосогласованными явным забором, а не «на глаз».

Родителю не видна ни в каком виде (ADR-005).

**Исключение из «нет физически» — `student_goals_brief.trend` (0046).**
Тренд по цели за 3 последних занятия (`regress`/`stagnant`/`growth`/
`stable`, `null` только при <3 записей) закрыт от родителя не отсутствием
колонки, а веткой внутри функции (`coalesce(my_role(),'')='parent'` →
`null`): в отличие от `last_score`, который родитель видит и так, `trend`
раскрывает отношение между тремя оценками — решили, что это больше
истории, чем одно число, плюс родителю отдельно уже показывается своя
динамика за период в `student_goal_dynamics_brief` (0043, месячный
отчёт) — два разных окна на одном экране путали бы. `last_score` и
`trend` считаются одним `lateral`-подзапросом, чтобы не разъехаться
между собой при разной сортировке.

**Запись — только RPC (0037).** У `teacher` и `parent` здесь лишь
`select`. Политика на запись стала бы обходом функции: «утвердить
заметку» превратилось бы в прямой `update status`.

**Три инварианта держат констрейнты и триггеры, а не функции:**

- статус и его метка времени — одно целое. `lesson_notes.approved_at` и
  `goals.achieved_at` выставляет триггер, `check` держит согласованность.
  Обратный переход `approved → draft` запрещён: резюме уже ушло родителю.
  Цель, наоборот, можно открыть заново — звук откатывается;
- заметка, прогресс и ДЗ проверяют **состав занятия**
  (`clinical_check_lesson_participant`): на групповом занятии иначе
  запишется SOAP не того ребёнка. FK на `lesson_participants` невозможен
  — `rebuild_lesson_participants` перекладывает строки;
- упражнение чужого центра в ДЗ отбивает триггер, а не составной FK: у
  библиотеки платформы `center_id` пуст, и FK с NULL не проверяется.

`goals_touched jsonb` из промта не заведён: какие цели затронуло занятие,
уже записано в `goal_progress` парой `(goal_id, lesson_id)` — с FK и
проверкой центра.

## Голосовое резюме занятия (0041, 0042)

Контур, который пишет клинические данные **без сессии специалиста**: n8n
действует от роли `bot_worker`, у которой нет ни одной таблицы — только
несколько узких функций. Каждая из них начинается с обратной проверки
«если сессия есть — отказ», как `confirm_lesson_by_event` (0035).

**Токен диктовки.** `lesson_voice_requests` — одноразовая запись «жду
голосовое по этому ребёнку», живёт минуты. Политик и грантов нет вовсе,
токен возвращается один раз из `request_voice_note` и уходит в ссылку на
бота (приём `telegram_link_codes`, 0033). Аудита на таблице **нет
сознательно**: он унёс бы токен и личный чат специалиста в `audit_log`,
который читают владелец и администратор центра.

Три состояния вместо двух: погашен голосовым (`consumed_at`), отменён
выдачей нового (`cancelled_at`), живой. Разделены, чтобы `armed_at` не
приходилось подделывать у записей, которых бот не видел, — иначе вопрос
«сколько диктовок доходит до бота» получал бы завышенный ответ.

**Гашение и событие — одна транзакция** (`report_voice_note`). Две
функции дали бы окно: бот погасил токен, упал, событие не создал — и
голосовое исчезло, а на экране вечное ожидание.

**Очередь работ.** `ai_jobs` + `ai_job_begin/finish/fail` — тот же приём,
что `notification_begin` (0034): дорогое необратимое действие прикрыто
отметкой **до** него. Очередь доставляет at-least-once, поэтому без этого
рестарт n8n или отказ записи означали бы повторную оплату расшифровки и
модели. `ai_job_begin` отвечает «не работай», если событие чужое,
устаревшее, уже сделанное, терминальное — **или если запись всё равно
упадёт**: утверждённая заметка, архивный ребёнок, отменённое занятие,
готовый черновик проверяются здесь, до траты. Сюда же встанет лимит по
тарифу в этапе 8.

**Оценки целей ждут человека.** Модель пишет не в `goal_progress`, а в
`lesson_note_goal_scores`; в витрину прогресса они переезжают только из
`approve_lesson_note`. Причина: `student_goals_brief` (0036) отдаёт
родителю последнюю оценку без всякой проверки на утверждение — запись
напрямую означала бы, что родитель видит оценку, которую поставила модель
и не смотрел ни один человек. Отдельной таблицей, а не полем-массивом: от
`goals_touched jsonb` уже отказались в 0036 ровно потому, что массив
идентификаторов ничем не проверяется и однажды покажет цель другого
ребёнка. Здесь связь держат составные внешние ключи и триггер «цель того
же ребёнка, что и заметка».

**Перенос идёт без `conduct_key`** и пропускает цели, по которым за
занятие оценка уже есть. Занять этот ключ нельзя: им гасит повторы
`complete_lesson` (0039), и ручная оценка, поставленная после диктовки,
молча не записалась бы — при том что экран показал бы успех.

**Кривой ответ модели — пропущенная цель, а не потерянная заметка.**
Дробная оценка или выдуманный идентификатор не роняют уже оплаченную
расшифровку; вызывающий получает список пропущенного, чтобы сказать
специалисту. Отказом остаётся только цель чужого ребёнка: там речь о
смешении карт детей.

**Реестр расхода** `ai_usage` — источник истины по деньгам, по строке на
каждый вызов внешнего сервиса. Пишется отдельной функцией сразу после
вызова, независимо от исхода записи заметки: иначе при отказе деньги
потрачены, а учёта нет — ровно там, где расход аномальный. Хранит токены,
модель и курс, потому что курс живёт в переменных n8n и устаревает:
пересчитать историю можно только по токенам. Закрыт на запись, читают
владелец и администратор через политику и `ai_usage_summary` (границы
периода — в поясе центра, не сервера).

`check_ai_quota` **не заведена** и не должна появиться до тарифов этапа
8: функция с таким именем, которая всегда пропускает, — ловушка.

## Посещения: закрыт свободный текст от родителя (0044)

`attendance.comment` — та же пометка стойки/специалиста, что
`students.notes`/`payers.notes`/`lessons.notes` для бухгалтера (0031):
внутренний текст, не для семьи. Была случайным исключением — политика
`attendance_parent_read` (0009) отдавала родителю всю строку, включая
`comment`, `price_tiyin`, `subscription_id`.

`0044` снимает политику целиком тем же приёмом, что снятие
`tenant_finance_select`: роли доступна не колонка, а узкая функция.
Родителю остаётся `student_attendance_brief` (0043) — дата, статус,
признак пропуска, без остальных колонок физически. Отклонённая
альтернатива — вынести `comment` в отдельную таблицу (уровень 1 из
ADR-005): не выбрана, потому что переписывает `mark_attendance`,
`mark_attendance_bulk` и `complete_lesson` ради одной колонки, тогда как
узкая функция уже написана и покрывает единственный существующий
сценарий (месячный отчёт).

## Тарифы, роль платформы и только чтение (0049, 0050)

`plans` — справочник платформы: `code`, `price_tiyin`, `limits` jsonb
(`teachers`, `students`, `ai_notes_month`; `-1` — без ограничения),
seed строками миграции. `centers.plan` — FK на `plans.code`, литерального
списка больше нет. Отсутствие тарифа или ключа лимита — отказ, не
безлимит.

Тариф, сроки и `settings->'features'` центр не пишет: триггер
`centers_protect_plan` пропускает только `is_platform_admin()`.
Администратор платформы — по email в `platform_admins`, предикат идёт
через `auth.users` текущего `uid` и требует подтверждённый email; роль вне
`memberships`, поэтому `/admin`-RPC начинаются с этого предиката, а не с
`current_center()`.

Лимиты держат AFTER-триггеры `teachers_check_limit` и
`students_check_limit` (BEFORE не видит строк своего оператора — пакетная
вставка обходила бы лимит), с `pg_advisory_xact_lock` по
`center_limit:<center_id>` до счёта. Лицензия специалиста — живая
карточка `teachers`; место ученика — карточка не в архиве. Проверка
только на входе в считаемое состояние: превысивший центр правит и
архивирует, но не растёт. Фикстуры с >5 специалистов или >200 учеников в
одном центре — `plan = 'center'` и `subscription_until`.

Только чтение при просрочке — `a00_readonly_guard`, BEFORE-триггер на
каждой базовой таблице `public`, навешен циклом по каталогу через
`apply_readonly_guard(tbl, insert_only)`; исключения — в
`readonly_guard_exempt_tables()` с причиной, забор pgTAP 0050 сверяет
каталог с ними с обеих сторон (таблицы без `center_id` — тоже в списке).
Срабатывает только при `auth.uid() is not null`; порядок —
`center_writable` (PK), потом `is_platform_admin()`; `memberships`/
`invitations` — только insert; карточку `teachers` гасит
`revoke_membership` под транзакционным флагом `logocrm.revoke_membership`.
`center_writable(center)` — живой trial или подписка до конца дня
истечения в поясе центра, пустая дата — нет; `center_limits()` отдаёт
`writable` из неё же. Код отказа `PT402` (PostgREST → HTTP 402), ветка в
`errors.ts`. Механизм и границы — [ADR-011](Decisions/ADR-011-center-readonly.md).

Новая таблица центра в миграции — три вызова подряд:

```sql
call public.apply_tenant_rls('tbl');
call public.apply_audit('tbl');
call public.apply_readonly_guard('tbl');
```

Два правила, без которых guard обходится: `center_id` заполняется только
`default public.current_center()` — ни один BEFORE-триггер его не
присваивает (guard увидел бы `null`, а следующий триггер подставил бы
центр); таблица с nullable `center_id` (строки платформы) обязана иметь
собственный рубеж записи, работающий и внутри definer — триггер по роли
(0040) или `if` в единственной пишущей RPC (0037): строку с пустым
`center_id` guard не судит, забор 0050 лишь напоминает о решении.
`center_writable(uuid)` без гранта `authenticated`: экрану хватает
`center_limits().writable`, а прямой RPC был бы оракулом по чужим центрам.

### Заявки на оплату и продление (0051)

`platform_payments` — заявка центра и решение платформы в одной строке,
но разными колонками: центр пишет `claimed_plan`, `claimed_months`,
`claimed_amount_tiyin` (= `plans.price_tiyin × months` со скидкой за
предоплату — от 6 месяцев 10 %, от 12 — 20 %, `platform_payment_amount`,
0084; посчитано в SQL, TS-зеркало `platformPaymentAmountTiyin` только для
подсказки),
`source`, `note` через `submit_platform_payment(plan, months, source,
note)` (owner/admin, работает и в read-only — таблица в списке
исключений guard); платформа — `confirmed_*`/`plan`/`months`/`amount_tiyin`
через `extend_subscription(payment_id, plan, months, amount_tiyin,
receipt_received)` или `rejected_*` через `reject_platform_payment`;
центр отзывает свою открытую заявку `withdraw_platform_payment`. Одна
открытая заявка на центр — частичный unique
`platform_payments_one_open_per_center` по трём исходам. Инварианты
подтверждения — констрейнты на колонках (`num_nonnulls(...) in (0, 4)`,
`months 1..24`, `amount > 0`, `plan <> 'trial'`), функция повторяет их
ради русского текста. Политика — только `select` (owner/admin своего
центра, `is_platform_admin()` последним); `apply_tenant_rls` намеренно
не применена — её `with check` дал бы центру дописать подтверждение.
Чек не хранится: фото уходит платформе в Telegram с номером заявки.

Список открытых заявок — `platform_open_payments()` для `/admin`;
Telegram-уведомление платформе (`platform.payment_submitted` →
`notification_platform_targets`, только telegram, только дефолтный
шаблон) — дополнение. Условие выката: аккаунт владельца платформы
зарегистрирован, email подтверждён, Telegram привязан.

`notification_event_types` получил `audience` (`center`/`platform`) и
`subject_required`: триггер `notification_log_subject_required` читает
признак из справочника (тип вне справочника защищён по умолчанию), а
триггер `message_templates_platform_audience` не даёт центру завести
строку для платформенного типа. Событие `subscription.extended` идёт
owner/admin центра с `{until}` в поясе центра;
`subscription.voice_blocked` — заказчику диктовки, один раз на диктовку
(дедупликация по `events` в `ai_job_begin`).

### Напоминания о сроке и пульт платформы (0052)

`subscription_reminders()` — четвёртый шаг сценария `schedule` n8n
(`bot_worker`): центрам с местным часом ≥ 8 за 0–3 дня до срока —
`subscription.ending` тремя ступенями (`ending_3` за 2–3 дня, `ending_1`,
`ending_0`), после — `subscription.expired`; отметка
`subscription_reminders_sent (center_id, until, kind)` — по самому сроку
из `centers`, не по дате в поясе (пояс правит владелец). Пока у центра
открыта заявка — «заканчивается» молчит без отметки, «истёк» идёт всегда.
Тело одного центра в блоке исключений, число пропусков — `skipped_count`
в ответе (нода n8n роняет прогон при > 0). `center_timezone()` с 0052
отдаёт `Asia/Bishkek` для имени вне `pg_timezone_names`: поле правит
владелец, один мусорный пояс не должен ронять читателей всех центров.
`{when}` собирает SQL («сегодня»/«завтра»/«через N дн.»), только для
«заканчивается». `notification_event_types.mandatory` + триггер
`message_templates_mandatory_active`: центр правит текст, но не выключает
рассылку (soft-delete строки — возврат к дефолту, проходит).

Один trial-центр на владельца — `assert_one_trial_center(user, self)` из
триггера на `memberships` (insert или смена роли на owner); trial-центры,
закрытые меньше 90 дней назад, считаются; без сессии и для платформы
триггер молчит; текст отказа различает «у вас» и «у этого участника».
Возврат в trial и снятие архива достижимы только платформе — триггера на
`centers` нет намеренно. Правило для фикстур: два центра — два разных
владельца либо второму `plan <> 'trial'`. Второй центр владельцу —
`platform_create_center(name, owner_email)` из платформенной сессии.

`platform_centers()` (живые центры, срок и дни в поясе центра, `no_date`
первыми), `platform_summary()` (счётчики, `mrr_tiyin` = прайс живых платных
центров, выручка по месяцам подтверждения за 12 месяцев в поясе
платформы) — деньги для `/admin` считает SQL, экран рисует.
`platform_open_payments` фильтрует закрытые центры так же, как
`platform_centers`.

### Квота голосовых резюме (0053)

Квота — гейт в горловине, не инвариант на реестре: единственный путь к
платному вызову — `ai_job_begin` (`bot_worker`), единственный писатель
`ai_usage` — `ai_usage_record`; триггер на `ai_usage` отбивал бы уже
потраченные деньги. Счёт: `center_ai_notes_used(center)` — оплаченные
`summary` за месяц от `center_month_start(center)` (timestamptz в поясе
центра, ложится на индекс) — его видят экран (`center_limits`) и текст
отказа; в `ai_job_begin` к нему добавляется резерв `ai_notes_reserved` —
работы `running` не старше 8 минут без строки `summary`, своя работа при
перезахвате исключается — под `pg_advisory_xact_lock('center_limit:…')`
до `insert ai_jobs`. В `ai_job_begin` квота — булев исход (`null` +
`ai.quota_exceeded` один раз на диктовку, unique `events_quota_exceeded_once`;
тарифа нет — `null` без события), исключение живёт только в
`assert_ai_quota` для `request_voice_note` — до гашения прежнего токена,
текст по роли, имя тарифа через `center_plan_name`. Событие идёт заказчику
диктовки (`{child}` только telegram, с предлогом) и owner/admin центра
(`subject_required = false`); тип обязательный (`mandatory`) — единственный
сигнал о пропавшей диктовке, дефолтный текст не называет `{used}/{limit}`,
потому что решение о блокировке видит ещё и резерв, которого экран не
показывает.


### Модули по тарифу (0117)

Модули двух родов (`app_modules.sellable`). Модули типа центра (`clinic`,
`academic`) — строка `center_modules` и тумблер владельца, тариф их не
смотрит. Продаваемые (`booking`, `ai`) — строк `center_modules` нет,
доступность — `plan_modules` по `centers.plan` и решение платформы в
`center_module_overrides` (`grant`/`block`, `until` включительно в поясе
центра). Итог — одна функция `center_has_module`; веб читает его через
`module_state()`.

**Новый тариф без строк `plan_modules` молча теряет онлайн-запись и ИИ** —
засевать вместе с тарифом и менять зеркало `packages/contracts`
(`PLAN_MODULES`). Решения платформы не правятся и не удаляются (триггер),
причина — только в `platform_center_actions`.

## Воронка учеников (0055)

`funnel_stage` — отдельная колонка на `students` (не `status`): семь
шагов (`funnel_stages`, глобальный справочник без `center_id`, как
`plans`) — `lead → contacted → consultation → assessment → trial →
active → completed`. `status` (`active/paused/archived`) остался про
состояние ученика, `funnel_stage` — про этап продажи; `'lead'` снят из
`students.status` тем же 0055 — он был мёртвым значением (ни одной строки
на проде, `create_student_with_payer` его никогда не ставил).

Путь записи — три контура, различаемых транзакционными GUC-флагами
(`logocrm.funnel_write`/`logocrm.funnel_auto`, ставит и снимает сам
вызывающий — приём `logocrm.revoke_membership` из 0050):

- **ручной** — только через `set_funnel_stage(student, to_stage, cause,
  is_service)`; прямой `PATCH students.funnel_stage` (доступен
  owner/admin через `apply_tenant_rls` и registrar через `apply_role_rls`)
  отбивает `42501` — «переходы в функции» не защищают, пока есть прямой
  путь;
- **автоматический** — продажа абонемента (`AFTER INSERT` на
  `subscriptions`) и первое присутствие (`AFTER INSERT OR UPDATE OF
  status_id` на `attendance`, по `attendance.is_present`, не по
  `deducted` — у статуса «Прогул» `deducts_lesson = true`) переводят в
  `active` из любого этапа до него или из `completed` (реактивация
  вернувшегося клиента), если `status` не `paused`/`archived`;
- **без сессии** — миграции, backfill, RI-каскады (`auth.uid() is
  null`), проходят целиком.

Граф переходов — `BEFORE UPDATE OF funnel_stage` на `students`
(`students_funnel_stage_guard`), инвариант, а не проверка в RPC: ручной
путь — вперёд на один шаг или назад на любой более ранний; автопуть —
прямой скачок в `active`; `INSERT` с `funnel_stage = 'completed'`
запрещён всегда. `AFTER`-триггер `students_funnel_events` пишет историю в
`funnel_events` (id, student_id, center_id, from_stage, to_stage, at, by,
cause, is_service) — только чтение для `owner`/`admin`/`registrar`
(`can_front_desk()`, без `apply_tenant_rls`); `teacher`/`parent`/`finance`
не видят ни строки — коммерческая история. `is_service = true` — правка
ошибки оператора, не реальное движение: `funnel_summary` её не считает.

`archive_student`/`restore_student` **не трогают** `funnel_stage` и не
пишут `funnel_events` — цикл архив→восстановление возвращает этап туда,
где он был.

`funnel_summary(from, to)` — owner/admin, `jsonb`: срез «сейчас» по
`students` (не по `funnel_events` — архивные и удалённые не искажают),
переходы и конверсия за период по `funnel_events` (`is_service = false`);
конверсия считается **по ученикам** (вошёл в период → достиг `active`
когда-либо после), не по рёбрам графа — ребра `lead → active` в графе
физически не существует, счёт по рёбрам всегда дал бы 0. Среднее время
на этапе — открытые интервалы (`coalesce(next.at, now())`), иначе
застрявшие незаметно улучшают метрику. `funnel_stuck(days)` —
`can_front_desk()`, список без движения дольше `days` для кнопки
WhatsApp.

`attendance_statuses.is_present`/`attendance.is_present` — новый явный
признак присутствия, заморожен на строку в `attendance_fill_and_check`
при каждой смене статуса (как `pays_teacher`, не как `subscription_id`):
не обратен `counts_absence` и не то же самое, что `deducted`.


## Экспорт данных центра и заявка на удаление (0056)

Экспорт — **явный allow-list** (`export_center_tables()`), не «каталог
минус deny-list»: динамический список сделал бы забор pgTAP бессмысленным
— новая таблица с `center_id` попадала бы в выгрузку молча, тест был бы
зелёным тривиально. `export_center_excluded_tables()` — причины
исключения (секреты `invitations`/`lesson_voice_requests`, служебные
таблицы воркеров, `audit_log` — своя функция). Забор: `allow ∪ deny` =
все базовые таблицы `public` с `center_id`, без пересечения.

`export_center_table(p_table)` — по одной таблице за вызов, не
`jsonb_object_agg` по всему центру разом (упёрлось бы в
`statement_timeout` у центра с историей за пару лет); веб собирает файл,
обходя `export_center_tables()`. Какие строки — `export_center_predicate(p_table)`
(0080, без грантов): для `exercise_library` это ещё платформенные упражнения
(`center_id is null`), на которые ссылаются `homework_exercises` центра, включая
удалённые, — иначе в архиве ДЗ висели бы ссылки без названий. Тем же предикатом
`record_center_export` считает строки в `center.exported`, так что счётчик
совпадает с файлом. При будущем импорте архива такие строки нужно пропускать.
`export_center_audit(from, to)` —
`audit_log` отдельно, за диапазон дат, с вычеркнутыми строками по
`invitations`/`lesson_voice_requests` (их `old_data`/`new_data` несут те
же секреты, что и сами таблицы). Ни у одной функции нет параметра
`p_center_id` — всегда `current_center()`; проверка роли по `my_role()`
при свободном центре открыла бы межцентровую выгрузку одним вызовом из
консоли браузера. `record_center_export()` — одна строка события
`center.exported` на весь экспорт, зовёт веб после сборки файла.

Заявка на удаление (`request_center_deletion(p_confirm_name)`) — owner
(не admin: admin в проекте нанимаемая роль), имя центра аргументом как
подтверждение, идемпотентна (`where deleted_at is null`). До этой
миграции у `centers_update_owner` (0001) не было ограничения по
колонкам, а `centers_protect_plan` (0049) не знает про `deleted_at` —
owner мог выставить `deleted_at` прямым `PATCH` в обход RPC; политика
переиздана с `deleted_at is null` в `with check` (RLS не судит
`security definer`-функции, владеющие таблицей, — флаг не нужен).
`cancel_center_deletion()` возвращает `deleted_at` в `null`.
`center_deletion_state()` — глазок в обход RLS: после удаления обычный
`select .from('centers')` не отдаёт строку даже owner/admin, а окно
отсрочки нечем нарисовать без отдельной функции. Физическая очистка
через 30 дней — вне этого этапа, ADR-012 ещё не написан.

`center_write_state(uuid)` — `'ok'|'expired'|'deleted'|'missing'`,
единственный источник причины read-only; `center_writable()` — тонкая
обёртка (`state = 'ok'`), чтобы не переписывать вызывающих 0050/0053.
`center_readonly_guard()` и `center_limits().state` берут текст/значение
из неё же: «удалён» — не то же самое, что «истекла подписка», и
требование «оплатите» сразу после «Удалить центр» читалось бы как
издёвка.

Написанный SQL ловит ещё три взаимодействия с уже существующим кодом,
которые до 0056 были невозможны, потому что `deleted_at` было некому
выставлять: `submit_platform_payment` (0051) отказывает `PT402`, если
центр удалён — иначе платёж уходит в никуда (заявка выпадает из очереди
платформы, `platform_open_payments`/`platform_centers` фильтруют
`deleted_at is null`, 0052). `my_memberships()` — список центров
пользователя в обход RLS, `/select-center` строится отсюда: обычный
`join` на `memberships → centers` прятал бы удалённый центр от его же
владельца, и вернуться отменить удаление было бы неоткуда.
`notification_event_types.center.deletion_requested` — `mandatory = true`
(0052 Р1): второй владелец не может выключить это уведомление тем же
путём, каким выключил бы напоминание о сроке. `record_center_export()`
пересчитывает число строк по каждой таблице сама, не принимает от
вызывающего — иначе браузер мог бы записать в постоянный журнал
произвольные числа.


## Выгрузка отчётов в CSV (0058)

Пять функций `returns table`, не `jsonb`: набор колонок — часть контракта,
и pgTAP проверяет его по `jsonb_object_keys(to_jsonb(row))` — новая
колонка с заметкой или телефоном не проскочит в файл молча.

| Функция | Кому | Что |
|---|---|---|
| `export_payments(p_from, p_to)` | `can_finance()` | платежи за период по `paid_at` в поясе центра; `left join` на плательщика/ученика/абонемент — архивная карточка не прячет платёж |
| `export_salary_summary(p_month)` | `can_finance()` | `salary_summary()` + имя специалиста, флаг `approved` |
| `export_salary_details(p_month)` | `can_finance()` | строки расчёта: утверждённый месяц — из снимка `salary_runs.lines`, иначе `calc_salary`; флаг `approved` в каждой строке |
| `export_attendance(p_from, p_to)` | только `owner`/`admin` | отметки за период: специалист занятия (`effective_teacher_id`) и кому оплачено (`paid_teacher_id`) — две колонки, без `attendance.comment` (0044) |
| `export_debts()` | `can_finance()` | срез на сегодня: `lessons_debt_tiyin` — долг за занятия с перерасходом (`remaining` счёта занятий, с 0100; до того `student_debts()` без перерасхода) и `subscriptions_unpaid_tiyin` = `price − paid` по живым абонементам, двумя колонками; контакт — текущий плательщик ребёнка |

`report_period_check(p_from, p_to)` — общий хелпер границ (`22023` на
`null`, `from > to`, больше года), исполнять могут только функции выше —
у `authenticated` гранта нет. Границы периода — полуоткрытые
`timestamptz`, посчитанные один раз от `center_timezone()`, не
`(paid_at at time zone tz)::date between …` в `where` — второе не
использует индекс и ошибается на границе суток. Отказ по роли — всегда
исключение `42501`: пустой файл при отказе читался бы как «данных нет».

Два долга не складываются: долг по занятиям — обязательство за уже
оказанную услугу без абонемента, недоплата по абонементу — за услугу,
которая ещё оказывается (и её можно отменить с возвратом, 0054). Сумма
двух чисел не соответствует ни одному действию в интерфейсе.

След: `emit_event('report.exported', {report, from, to, rows, by, role})`
из каждой функции после `return query` — `rows` считает сама функция через
`get diagnostics`, актор — `auth.uid()` (события в `events` без
`created_by`). Одна выгрузка — одно событие; отказ по роли или периоду
события не пишет.


## Глобальный поиск (0062)

`global_search(p_query, p_limit)` — единственная в проекте прикладная
функция с **`SECURITY INVOKER`**, и это её суть, а не упущение: она читает
`students`/`payers`/`lessons`/`lesson_participants`/`teachers` под
RLS вызывающего, поэтому «поиск не шире списка» держится политиками, а не
вторым набором предикатов, который разъехался бы через этап. pgTAP держит
`prosecdef = false`: одно слово `definer` в будущей миграции («чтобы не
тормозило») открыло бы всех детей всем ролям.

Что из этого следует и записано в шапке миграции:

- **finance** — пусто: у роли нет политик на `students`/`payers`/`lessons`
  (0031 сняла), её списки рисуют definer-RPC `students_brief`/`payers_brief`.
  Поле поиска бухгалтеру не показывается; чинить definer-ом нельзя.
- Имя плательщика в предикате — для ролей с `payers` (owner/admin/
  registrar; родитель — своя карточка) множество из `payers` под RLS, а
  `payer_display_name()` (0026) построчно — только специалисту, у которого
  `payers` не читаемы, а видимых учеников единицы: он находит ребёнка по
  имени мамы ровно там, где `students_teacher_view` показывает ему это
  имя, и не получает телефон. В выдаче имя считается `lateral` после
  `limit`, не для всех совпавших.
- Порядок задаёт база одним ключом `rank` (телефон 0 → префикс 1 →
  вхождение 2, архивные +3); клиент ничего не пересортировывает. Группы в
  выдаче нет — у `/app/groups` нет карточки по id.
- Порядок построения: сначала CTE найденных учеников с `limit`, потом
  занятия nested loop по `lesson_participants_student_idx` — иначе
  `parent_of_lesson()`/`teacher_teaches_student()` из RLS считались бы на
  каждой строке `lessons` центра на каждое нажатие клавиши. Занятие
  якорится на `lessons` (там `deleted_at`, `status`, время);
  `lesson_participants` — только связка с `deleted_at is null`, копия
  времени в ней не читается (ADR-006).
- Телефон: полный — `normalize_kg_phone` в любом формате; частичный (≥ 4
  цифр, без ведущих `996`/`0`) — вхождение в 9 местных цифр номера, и
  начало «07001234», и хвост «3456»; `phone_alt` тоже. Уникального
  индекса по `phone_alt` нет — поиск найдёт дубль, который база не
  запрещает (отдельный пункт).
- Край входа без исключений: `null`/пусто/1 символ → пусто; `p_limit`
  clamp 1..20 (`null` из PostgREST обходит default); `%`/`_`/`\`
  экранируются с явным `escape`, «ё»→«е» — после экранирования.
- Неделя для ссылки на расписание (`week_start`) считается здесь в поясе
  центра — браузер администратора из другого пояса открыл бы соседнюю.
- Клиентский фильтр в списке учеников — сужение уже загруженной страницы;
  глобальный поиск — SQL. Зеркала в TS нет: суффикс телефона в браузере —
  это расчёт видимости контактов в браузере.
- Событий нет: поиск — чтение экрана, не выгрузка.


## AI-ассистент администратора (0064)

Второй контур с провайдером после голосовых (0041): синхронный вызов из
веба по `OPENAI_API_KEY`, без n8n. Наружу — только текст вопроса и дата
(решение владельца, ADR-009 дополнен); модель выбирает намерение, данные
собирает база под сессией спросившего.

**Попытка и расход — разные сущности.** `assistant_requests` — попытка:
`created_by`, `intent`, `status running/done/failed`, `usage_id` → `ai_usage`
только у `done` (CHECK). Текст вопроса не хранится; select-гранта нет ни у
кого — журнал «кто что спрашивал» не заказан. `ai_usage` получает третий
`kind = 'question'` и пишется **после** ответа провайдера
(`assistant_finish`), как `ai_usage_record`; резерв в реестре денег с
`tokens = 0` дал бы колонке два смысла. Актор — на попытке, не в реестре.

**Горловина `assistant_begin()`** — гейт роли (owner/admin/registrar/
finance/teacher), `center_writable` → `PT402` (ai_usage в списке исключений
readonly-guard как «учёт уже потраченного», на него надежды нет), квота
под `pg_advisory_xact_lock('center_limit:…')`: `center_ai_questions_used`
(оплаченные `question` за месяц от `center_month_start`) +
`assistant_questions_reserved` (running-попытки ≤ 5 мин) против
`plan_limit(center, 'ai_questions_month')`. Ключ добавлен **всем** строкам
`plans` (дефолт 100 неизвестным кодам) — иначе пятый тариф получал бы «не
задан тариф». Возвращает `request_id`, `today`/`timezone` из базы
(`new Date()` на Vercel в 02:00 по Бишкеку — вчерашнее число) и список
намерений роли.

**Карта «намерение × роль»** — `assistant_intents_for(role)`: ровно те
намерения, чей источник данных роли читаем (`lessons` — не finance;
`student_debt_problems()` (0076; раньше `student_debts()`) — can_payments; `cash_by_source` — owner/admin;
`global_search` — не finance). Из неё собирается список инструментов для
модели И повторно проверяется намерение при закрытии — пустой ответ RLS
нельзя выдавать за «данных нет» (0058: исключение вместо пустого файла).

**Цену считает SQL, и ответ провайдера всегда закрывает попытку.**
`assistant_finish(request, status, intent, model, tokens_in, tokens_out,
error)` берёт ставку из `ai_model_rates()` (VALUES, тыйыны за 1M токенов —
смена курса следующей миграцией); параметр «стоимость» от сессии
пользователя в реестр не принимается. После ответа провайдера в функции
нет ни одного `raise` (ревью написанного SQL): деньги уже уплачены, а
исключение откатило бы строку расхода и оставило попытку `running`
навсегда — бесплатный и невидимый трафик. Поэтому: известная модель →
`done` + строка расхода (токены — clamp, не отказ); незнакомая модель →
`failed` с причиной («расход не учтён» — потеря признана явно); намерение
вне карты роли → `done`, расход записан, вердикт `allowed = false`
значением. Веб шлёт в `p_model` константу запроса, расхождение с ответом
провайдера — в текст ошибки. `failed` — без расхода, попытка не удаляется
(удаление резерва = бесплатный обход квоты «сорви вызов — лимит цел»).
Один вопрос — ровно один вызов провайдера (Vitest на
`buildClassifyRequest`).

`assistant_quota()` — `used/limit/intents` всем сотрудникам, имя тарифа —
только owner/admin (как `center_limits`, куда добавлен
`usage.ai_questions_month`).

## Сохранённые фильтры (0094)

`saved_filters` — личные наборы фильтров сотрудника для `/app/schedule` и
`/app/debts`. Строка принадлежит паре `(user_id, center_id)`: видит её только
автор, только в том центре, где сохранил, и только для страниц своей роли —
`saved_filter_pages()` (расписание — owner/admin/registrar/teacher, долги —
`can_payments()`). Отозванный участник со старым claim `center_id` и человек,
понижённый до parent, свои прежние наборы не видят: роль проверяет политика,
а не одно `current_center()`.

- **Значения держит CHECK**, не функция: `saved_filter_params_ok(page, params)`
  — ключи по странице, uuid по регулярке, перечни, `min` — целые сомы
  1…9 999 999. Зеркало — `packages/core/src/saved-filters.ts`, общий набор
  случаев в Vitest и pgTAP. Неделя расписания не хранится.
- **Запись только через RPC**: `save_filter(page, name, params)` (повтор имени
  без учёта регистра перезаписывает набор; новых — не больше 20 на страницу)
  и `archive_saved_filter(id)` (чужой, архивный, несуществующий — один и тот же
  42704). У `authenticated` только SELECT, у `service_role` ничего. Обе RPC
  берут один advisory-lock на (центр, пользователь, страница).
- **Без аудита и вне экспорта центра**: имя набора — свободный текст
  сотрудника, owner/admin его видеть незачем (как `bot_pending_actions`).
- Под readonly-guard: в просроченном центре сохранение и удаление — PT402.

## Ручные действия платформы над центрами (0099)

`/admin` умеет, кроме заявок на оплату: продлить или сменить тариф вручную
(`platform_grant_subscription`), продлить trial (`platform_extend_trial`),
удалить (`platform_delete_center`) и восстановить (`platform_restore_center`)
центр. Каждое действие — с причиной и строкой в `platform_center_actions`.

- **Журнал append-only**: пишут только RPC, update запрещён всегда, delete —
  только без сессии (каскад будущей очистки, ADR-012). Читает только
  администратор платформы (`platform_center_actions_recent` — с названием
  центра и автором). Без аудита и вне экспорта центра; причины нет и в
  `events` — их читает owner/admin центра.
- **Кто удалил — `centers.deletion_source`** (`owner` | `platform`, check:
  есть тогда и только тогда, когда есть `deleted_at`). Триггер
  `centers_deletion_source_guard`: платформенное удаление снимает только
  платформа (или контекст без сессии); удаление без источника — `owner`.
  `cancel_center_deletion` отменяет только `owner` (условие в самом update).
  Платформа перехватывает удаление владельцем, но не восстанавливает его —
  решение владельца 11.10.2026.
- **Срок — последний день в поясе центра** (`platform_day_end`: момент
  внутри дня, не начало следующего). Ручное продление сверяет срок, который
  видела форма (`p_expected_until`, иначе 40001), сокращение — только
  `p_allow_shorten`, потолок 24 месяца; trial — только вперёд, ≤ 60 дней.
- Ручное продление не создаёт `platform_payments` и в выручку не идёт;
  `platform_gifted_since_payment` — предупреждение при подтверждении оплаты:
  `platform_switch_calc` считает подаренные дни оплаченными.
- Удалить центр с открытой заявкой на оплату нельзя — заявка выпала бы из
  очереди платформы. Тексты для центра, удалённого платформой (guard, бот,
  заявка на оплату, настройки тарифа) — без «отмены в настройках», с
  телефоном 0707 001 107; `center_deletion_state().by_platform` прячет отмену.


## Аудит финансов (0100)

Исправления по аудиту 16.10.2026 и две обёртки поверх существующих
определений. Новых денег нет — только честные суммы и одна копия формулы.

- **Рассрочка: сумма на кнопке = сумма платежа.** `pay_installment`
  проводит накопительно — всё по эту строку включительно
  (`installments_view.due_through_tiyin`). Новая сигнатура
  `pay_installment(p_installment_id, p_expected_amount_tiyin, p_source_id,
  p_paid_on, p_comment)`: сумма к оплате и источник обязательны, дата —
  днём центра (проверка в `record_payment_core`); «уже оплачено» — 22023
  раньше сверки, расхождение — 23514 со свежей суммой.
- **Остаток строки.** `installments_view.row_remaining_tiyin` — то, что
  показывают «Рассрочки», карточки ученика и плательщика, кабинет родителя,
  текст WhatsApp и событие `installment.due/overdue` (`amount_tiyin` —
  остаток на момент уведомления).
- **Просрочка** — `subscription_overdue_unchecked(p_center)`: SECURITY
  INVOKER без грантов (только definer-обёртки), строка на абонемент, фильтр
  по плательщику — у вызывающего. Формула не требует монотонных дат строк,
  но оплата распределяется по `seq`; штатно даты монотонны
  (`create_installment_plan`, переноса дат нет — 0020 Р13). Недобор до
  графика (внесено меньше базы плана — например, после корректировки
  владельцем) срочен сразу.
- **`payer_money_summary(p_payer_id)`** — деньги семьи на карточке
  плательщика: строка на ребёнка с ненулевыми суммами и итог (`student_id
  IS NULL`, всегда, даже из нулей; «нельзя» — ноль строк). Атрибуция: долг
  за занятия и аванс — детей, чей **текущий** плательщик p; просрочка и
  недоплата — абонементов, **купленных** p (как 0070). Ближайший платёж —
  минимальная дата неоплаченных строк живых планов и Σ их остатков.
  `can_payments` — любой живой плательщик центра, parent — только свой.
- **`payments_day_summary(p_day)`** — «Поступления за день» в вебе, то же
  число, что `/cash` в боте (`center_payments_day`): `can_payments` — и стойке
  (решение владельца 16.10.2026: сдать кассу вечером; платежи она и так читает
  по RLS, 0028), день не позже `center_today`, NULL — 22023. Бот `/cash`
  остаётся `can_finance` (0072 Р7) — известное расхождение.
- **`record_expense`** — дата не в будущем и не старше года (как у платежей).

## Деньги центра (0101)

Аванс без долга, выплата зарплаты из кассы, отмена расхода, переводы между
кассами, скидки с причиной. Решения владельца 16.10.2026, architect-ревью
плана — 11 находок (шапка миграции).

- **Аванс** — `accept_lesson_advance(p_student_id, p_amount_tiyin,
  p_source_id, p_paid_on, p_expected_credit_tiyin, p_comment)`:
  `can_payments`, `lesson_debt_lock`, сверка текущего аванса (второе нажатие —
  23514). Когда нельзя, решает одна функция `lesson_advance_block_unchecked`
  (код причины: `archived`, `no_payer`, `debt`, `writeoff`,
  `unpaid_subscription`); её же отдаёт `lesson_advance_preview` — кнопку на
  карточке прячет база. `writeoff`: долг закрыт списанием и `paid < accrued +
  overdrawn_gross` — аванс съелся бы (credit 0087 Р2 «сначала деньги, потом
  списание»), отказ постоянный, пока не изменятся начисления.
  `unpaid_subscription` — строго, и при рассрочке по графику: аванс легко
  принять за оплату абонемента. Аванс принадлежит **счёту ребёнка**: при смене
  плательщика остаётся у ребёнка, вернуть — текущему плательщику
  (`refund_lesson_debt_credit`). Ошибочный аванс отменяется только возвратом
  (оплату долга `void_payment` не трогает, 0093 Р2).
- **Выплата зарплаты** — `pay_salary(p_teacher_id, p_month, p_amount_tiyin,
  p_source_id, p_paid_on, p_expected_due_tiyin, p_comment)`: `can_finance`,
  строка `expenses` по статье «Зарплата» (`code = 'salary'`, код статьи
  неизменяем триггером) с `teacher_id` и `salary_month`; не больше «к выплате»,
  сверка под advisory-блокировкой специалиста-месяца. Месяц — не будущий, дата
  выплаты — не раньше месяца зарплаты. Область — живые карточки специалистов,
  как у `salary_summary`: архивному специалисту выплатить нельзя (сначала
  восстановить). CSV зарплаты (`export_salary_summary`) выплат не показывает —
  тип возврата не менялся.
- **Отмена расхода** — `void_expense(p_expense_id, p_reason)`: только owner,
  зеркальная корректировка той же датой (`voids_expense_id`, одна отмена на
  расход), причина — в `comment` строки отмены. Границы — триггер
  `expenses_links_guard`: отмена зеркалит исходную (nullable через `is
  distinct from`), пара и отмена неизменяемы, специалист/месяц/ссылка — тоже,
  выплата — только по статье `salary`, и её деньги и статья не меняются и на
  UPDATE (у `service_role` полный DML на `expenses`). CHECK: корректировка со
  специалистом — только отмена.
- **Переводы между кассами** — `cash_transfers` (откуда, куда, сумма > 0, день
  по поясу центра), пишет только `record_cash_transfer(..., p_transfer_key,
  ...)` с ключом идемпотентности (unique по центру). Неизменяем триггером,
  чтение — `can_finance`, у `service_role` прав нет, под замком месяца и
  readonly-guard. Ошибочный перевод исправляется обратным. «Поступления за
  день» (`payments_day_summary`) переводов не видят — это только платежи.
  Остатки касс и сверка — 0102.
- **Скидки** — `subscriptions.list_price_tiyin` (цена типа на момент продажи,
  пишет `sell_subscription`) и `discount_reason_id` → справочник
  `discount_reasons` (как статьи расходов: сид пяти причин при создании
  центра, пишут owner/admin/finance, стойка читает, родителю справочник
  закрыт — текст причины не уходит в `subscriptions_parent_read`). CHECK:
  скидка требует причину, причина — только при скидке; принимается только
  живая и не скрытая (`is_active`) причина своего центра. `sell_subscription` —
  пятый аргумент `p_discount_reason_id`, `sell_subscription_paid` — тринадцатый.
  Отчёт — `subscription_discounts` (строки: причина, автор — имя карточки и
  роль, без email; имена удалённых не показываются) и
  `subscription_discount_totals` (итоги по причинам, строка итога `is_total`),
  оба `can_finance`. Принятое ограничение: бухгалтер двух регистраторов в
  отчёте не различит (роль одна, карточки нет) — владелец и админ видят email
  через `staff_view`.

## Остатки касс и сверка кассы (0102)

- **Сверка** — `cash_counts` (посчитано на момент `counted_at` дня `counted_on`):
  пишет `record_cash_count` (can_finance; касса своя, архивная — можно; день не в
  будущем и не раньше последней сверки; ключ идемпотентности раньше сверки
  суммы; остаток по учёту пересчитывается под блокировкой кассы — 23514 при
  расхождении с формой). `counted_at = clock_timestamp()` после блокировки.
  Неизменяема, кроме отмены владельцем (`cancel_cash_count`, причина,
  однократный переход). Под замком месяца и readonly-guard; чтение —
  `can_finance`, у `service_role` прав нет.
- **Остаток** — `cash_balances_unchecked(center, day)`: якорь + движения после
  него (правило `cash_after_count`, одна копия). Внесённое задним числом датой
  ≤ дня сверки остаток не меняет — пересчитанные деньги правда; меняет
  расхождение той сверки.
- **Расхождение** — при чтении (`cash_count_diffs_unchecked`); `expected_tiyin`
  в строке — что видел кассир. Первая неотменённая сверка — «начальный
  остаток» (выводится, не хранится).
- **Отчёт** — `cash_report(month)`: на кассу — остаток на начало и конец,
  обороты (как `cash_by_source`, pgTAP сверяет построчно), поправка
  начального остатка, расхождения сверок месяца; строка без кассы — только
  обороты. Тождество: конец = начало + обороты + поправка + расхождения.
  Переоткрытие месяца меняет остатки более поздних месяцев — остаток
  переносится.
- **Деньги без кассы** в остатки не входят. В вебе касса обязательна для
  платежа, возврата и расхода (без кассы — только корректировка); в базе
  ограничения нет (корректировки 0091, старые строки).
- Движения — `cash_movements_unchecked` (платежи, расходы, обе ноги
  переводов), суммы — `bigint`.

## Метка панели отметки по услуге занятия (0103)

- **Выбор абонемента при отметке — одна копия**:
  `attendance_subscription_candidates_unchecked` (кандидаты: живой, начался,
  есть остаток / безлимит / `allow_negative`, тип без услуги или с услугой
  занятия) и `attendance_pick_subscription_unchecked` (порядок: незамороженные,
  раньше кончается, раньше создан). Ими пользуются `attendance_fill_and_check`
  и метка панели. Правило услуги ещё повторено в `lesson_debt_cover_plan` и
  `lesson_debt_covers_guard` (0088) — меняешь правило, меняешь и их.
- **`lesson_attendance_balances(lesson)`** — по ребёнку занятия (участники плюс
  все отмеченные): `kind` — `subscription` / `subscription_low` /
  `subscription_empty` / `charged` / `frozen` / `no_subscription` /
  `no_service` / `free` / `debt` / `covered`; числа (`lessons_left`,
  `price_tiyin`) — только `can_front_desk`, признак — колонка `numbers`. Гейт как у `mark_attendance`: стойка или специалист
  этого занятия. Отметка с абонементом показывает его, а не прогноз: смена
  статуса абонемент в отметке не меняет (0055).
- Абонемент с типом услуги А на занятие услуги Б не списывается: без своего
  абонемента занятие уходит в долг по цене услуги. Так задумано (решение
  владельца 18.10.2026: «СМК — отдельный абонемент»).
- Известный пробел: специалист читает `attendance.price_tiyin` своих занятий
  прямым select (`attendance_teacher_read`, 0009).

## Тип центра и модули (0104, ADR-013)

- **Тип центра** — `centers.kind` → lookup `center_kinds` (`speech`,
  `education`): стартовые модули (`center_kind_modules`) и словарь интерфейса
  (`centerTerms` в `@logocrm/core`). Меняет владелец (`set_center_kind`),
  прямой PATCH закрыт триггером `centers_kind_guard` (owner этого центра,
  readonly — PT402), событие `center.kind_changed`.
- **Модули** — `center_modules`: живая строка (`disabled_at is null`) =
  включён; выключение — `disabled_at`, не DELETE. Пишут только
  `set_center_module` (owner) и триггер `centers_seed_modules` (по `kind`).
  `has_module(code)` — для веба; `center_has_module(center, code)` — без
  грантов, для триггеров и definer-функций; `module_visible(code)` — owner/
  admin всегда, остальные при включённом модуле.
- **Гард записи** — `a01_module_guard` на таблицах из `module_guarded_tables()`
  (PT403, действует и без сессии). Новая таблица модуля добавляется в этот
  список — забор pgTAP 0104 проверяет триггер и restrictive-политику
  `<tbl>_module_visible`. Новая definer-функция, отдающая данные модуля
  специалисту или родителю, начинается с `module_visible(...)`.
- **Ядро не знает о модулях**: ветвлений по `kind` в абонементах, деньгах,
  расписании нет. Исключения 0104 — `approve_lesson_note` (не переносит оценки
  без «Клиники») и голосовой контур.

## Отработки пропусков (0105, этап 14)

- **Отработка — за оплаченный пропуск** (решение владельца 19.10.2026): право
  дают только статусы с `grants_makeup` (check: списывает и без присутствия);
  засеян `absent_makeup` «Пропуск с отработкой».
- **Политика** — `makeup_policies` (живая строка = включено): срок в днях,
  лимит на абонемент. Пишет `set_makeup_policy` (owner/admin).
- **Право** — `makeup_credits`: выдаёт и отменяет AFTER-триггер на
  `attendance` (`attendance_makeup_sync`) под блокировкой права и абонемента;
  цена — снимок цены пропуска; сгорание — при чтении. Пропуск без
  абонемента (в долг) права не даёт. Любая отметка на отработке её
  расходует (не пришёл — сгорела). Отмена права — одно место,
  `makeup_credits_cancel`: закрывает записи, со ссылающейся отметкой — отказ.
- **Статус `absent_makeup`** засеян в архив; `set_makeup_policy` достаёт его
  при включении, при выключенной политике отметку статусом с правом
  отклоняет `attendance_fill_and_check`.
- **Запись** — `makeup_bookings`: совместимость держит `makeup_bookings_guard`
  (срок, услуга, будущее занятие, состав, места по `max_students`); пишут
  `book_makeup` / `cancel_makeup_booking` (стойка). Изменение занятия-цели
  (`lessons_makeup_sync`) закрывает запись, отмена цели возвращает право,
  отмена исходного занятия отменяет неиспользованное право (с пройденной
  отработкой — отказ), архив ученика отменяет его права, вступление в группу
  закрывает записи на её занятия.
- **Состав и отметка**: `rebuild_lesson_participants` включает живые записи
  (`via_makeup`); `clinical_teacher_taught` их не считает. Отметка с
  `makeup_credit_id` — `deducted = false`, без абонемента, цена права.
  Выручка, долг и остатки смотрят только списанные отметки.
- Видимость: owner/admin/registrar; специалист — метка панели; родитель и
  бухгалтер — нет. Писать в три таблицы — только функции.

## Абонемент на несколько услуг (0106, этап 15)

- **Модель:** основная `subscription_types.service_id` + живые строки
  `subscription_type_extra_services`. Тип без основной — любая услуга.
- **Одна копия правила** — `subscription_type_covers(type, service)`: всегда
  true/false. Ей пользуются выбор абонемента при отметке, план и guard
  покрытия долга. Новое место, где сверяется тип с услугой, зовёт её же.
- **Порядок выбора** (`attendance_pick_subscription_unchecked`): незамороженный,
  раньше сгорает, затем самый узкий (`subscription_type_breadth`: своя услуга →
  мульти → любая), затем раньше продан.
- **Набор пишет** `set_subscription_type_services` (owner/admin) под FOR UPDATE
  строки типа; продажа берёт FOR SHARE (`subscriptions_lock_type`). У проданного
  типа набор не меняется; основная не входит в дополнительные и не снимается
  при живых дополнительных — триггеры.

## Штраф за пропуск (0107, этап 16)

- `attendance_statuses.fee_percent` — штраф, % цены занятия; только у статуса
  без списания, присутствия, права на отработку и не по умолчанию (check).
- `attendance.fee_tiyin` считает `attendance_fill_and_check`: (снимок цены ×
  % + 50) / 100; у штрафной отметки `deducted = false`, абонемент не
  трогается. Отмена — `fee_cancelled_*`: `cancel_attendance_fee` и возврат
  `restore_attendance_fee`, только владелец. Держит триггер заполнения, а не
  только грант: остальные пути отмену не меняют, при смене статуса она держится.
  Принято: в закрытом месяце не отменить; отмена после «Списать долг» оставляет
  списание висеть (как отмена занятия).
- Специалист прямым select видит `fee_tiyin` и причину отмены своих занятий —
  тот же известный пробел, что `price_tiyin` (политика `attendance_teacher_read`).
- Долг семьи: `lesson_debt_accounts_unchecked` = долговые отметки + живые
  штрафы у живых занятий. Выручка (`revenue_facts`), посещаемость, покрытие
  долга абонементом смотрят `deducted` и штраф не видят.
- Снимок цены несписывающей отметки на INSERT — цена занятия абонемента по
  pick (без блокировки; у безлимита 0 — штрафа нет, как при исправлении
  «Пришёл → штраф»), а без абонемента — цена услуги. Старые «Болел» до 0107
  несут цену услуги, пересчёта нет.

## Онлайн-запись по окнам и лист ожидания (0109, этап 19)

- **Режим специалиста** — `teachers.booking_mode` → `booking_modes` (`any` —
  форма 0057, `hours` — свободные окна, `closed` — на витрине нет). Режим
  явный: очистка часов не возвращает «любое время». Меняет только
  `set_teacher_booking(teacher, mode, intervals jsonb)` (owner/admin; часы —
  полная неделя, `null` — не трогать).
- **Часы** — `teacher_work_hours` (isodow 1..7, время центра), EXCLUDE
  пересечений по живым строкам. Видят стойка и сам специалист.
- **Настройки витрины** — `settings.booking_horizon_days` (7..31, 14) и
  `settings.booking_step_min` (15/30/60, 30). Пишет `set_booking_settings`,
  допустимые значения держит триггер `centers_validate_booking_settings` и при
  прямом PATCH; читает только `booking_settings_unchecked`.
- **Одна копия правила окна** — `booking_slots_unchecked` (invoker, без
  грантов, отказ при живой сессии): окно целиком в интервале, шаг от начала
  интервала, длительность услуги, только individual, [now+30 мин; сегодня +
  горизонт]; занятость — занятия в форме предиката EXCLUDE lessons и заявки,
  держащие окно (см. ниже). Витрина (`booking_free_slots`), подача заявки в режиме
  `hours` и дайджест зовут только его.
- **Заявка** держит окно 24 часа, но у специалиста держат окна только первые
  min(5, четверть свободных окон за горизонт) живых заявок, старые первыми
  (0115); заявка на прошедшее время или за горизонтом место не занимает.
  Заявки сверх лимита ждут стойку без удержания. Живая заявка — одна на
  (центр, телефон, ребёнок); повтор — тот же успешный ответ без строки. Замки подачи —
  `pg_advisory_xact_lock(1090001, телефон:центр)`, затем `(1090002,
  специалист)`; `set_teacher_booking` и `decline_booking_phone` берут те же.
- **Лист ожидания** — `waitlist_entries`, статусы `waitlist_statuses`
  (waiting → offered | withdrawn | enrolled, offered → withdrawn | enrolled;
  конечные неизменны — триггер, кроме каскада `decided_by → null`). Пишут
  только RPC, читает только стойка. Повтор живой записи — тот же ответ без
  строки (иначе ответ раскрыл бы факт обращения). Запись в ученики —
  `enroll_waitlist_entry(id, payer_id)`: захват `for update`, плательщик —
  явный выбор стойки (`waitlist_entry_payer_match`).
- **Уведомления стойке**: `waitlist.created`; дайджест `waitlist.digest`
  (`waitlist_digest_at`, раз в день с 10 до 20 по часам центра,
  `waitlist_digest_runs`) — в `notification_schedules()`.

## ИИ-администратор: «родитель ждёт ответа» и расход на экране тарифа (0122, этап 22)

- **Напоминание стойке** — событие `receptionist.unanswered` (получатели —
  `notification_front_desk_targets`, без текста переписки). Отбор —
  `receptionist_unanswered_at(p_now)` (внутренняя, без грантов), запуск —
  `receptionist_unanswered()` (только `bot_worker` без сессии), бот зовёт раз
  в минуту.
- **Ожидание** — сообщения родителя после последнего ответа в чате
  `handed_off`. Ответ — сообщение сотрудника или бота, если оно не было
  передачей: интенты `receptionist_handoff_intents()` и ответ бота перед
  передачей ботом (`handoff_reason <> 'staff'`, `handed_off_at` не раньше
  ответа) ответом не считаются. Отсчёт — 15 минут от
  `greatest(первое сообщение ожидания, handed_off_at)`; сообщения ожидания —
  не старше суток; местный час центра 8–20; только `center_writable`.
- **Отметка** `receptionist_unanswered_sent` — первичный ключ `message_id`
  (первое сообщение ожидания) = одно напоминание на ожидание. Составные FK
  на чат и на сообщение того же чата и центра (`receptionist_messages`
  получил unique `(id, receptionist_chat_id, center_id)`), `on delete
  cascade`. Грантов и политик нет; вне экспорта; в
  `readonly_guard_exempt_tables` (пишет воркер без сессии).
- **Доставка** (`event_messages`) перепроверяет: чат всё ещё `handed_off`,
  центр пишущий, сотрудник не ответил после сообщения из payload.
- **`center_limits()`** — `usage.ai_receptionist_month`
  (`center_ai_receptionist_used`: ходы `done` с `center_month_start`, тот же
  счётчик, что у шлюза `receptionist_begin`, без резерва) и действующие
  лимиты ИИ через `plan_limit` (подарок модуля поверх тарифа). Тариф без
  ключа лимита — `0`, не исключение.
