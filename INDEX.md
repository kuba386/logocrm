# Индекс документов

Что где искать и кто/когда это читает — чтобы не открывать всё подряд.
Структура кода — [КАРТА_ПРОЕКТА.md](КАРТА_ПРОЕКТА.md).

## Обязательные к прочтению

| Документ | Когда читать |
|---|---|
| [CLAUDE.md](CLAUDE.md) | Всегда загружен автоматически — правила процесса, применимые к любому этапу |
| [docs/PRD.md](docs/PRD.md) | Одна страница: для кого продукт, какую боль закрывает, тарифы, чего не делаем. Читать перед новым этапом и любым «а давайте добавим» |
| [docs/Process.md](docs/Process.md) | Окружения (staging/prod, Railway, n8n), порядок выкатки, подводные камни CI, SQL, pgTAP, e2e — то, что стоило переделки. Читать перед выкаткой и при красном CI |
| [docs/Database.md](docs/Database.md) | Перед любой миграцией — конвенции таблиц, `apply_tenant_rls`, `apply_audit`, паттерны RLS |
| [docs/Roadmap/stages.md](docs/Roadmap/stages.md) | Источник истины по плану. Промт и чек-лист каждого этапа — здесь, не пересказывать по памяти. В шапке — «Перед этапом» (раздел Plan до кода), «Модель и effort», правила по контексту и Definition of Done |
| [docs/BUSINESS_RULES.md](docs/BUSINESS_RULES.md) | Что система не даёт сделать и чем это держится — констрейнт, политика или проверка в функции. Читать перед тем, как менять правило, и дополнять по Definition of Done |
| [docs/FEATURE_MATRIX.md](docs/FEATURE_MATRIX.md) | Кто что видит и может, по факту кода. Читать перед изменением прав; `registrar` и `finance` там пока план этапа 5 |

## Архитектура и решения

| Документ | Содержание |
|---|---|
| [docs/Architecture.md](docs/Architecture.md) | Мультитенантный SaaS, изоляция центров на уровне БД |
| [docs/Decisions/ADR-001](docs/Decisions/ADR-001-monorepo.md) | Почему монорепо на pnpm |
| [docs/Decisions/ADR-002](docs/Decisions/ADR-002-tenant-rls.md) | Изоляция тенантов через RLS + `center_id` в JWT |
| [docs/Decisions/ADR-003](docs/Decisions/ADR-003-events-outbox.md) | События — transactional outbox (таблица `events`) |
| [docs/Decisions/ADR-004](docs/Decisions/ADR-004-auth-environments.md) | Подтверждение email: выкл. на staging, обязательно на prod |
| [docs/Decisions/ADR-005](docs/Decisions/ADR-005-column-privacy.md) | Колоночная приватность (специалист видит ребёнка, не телефон матери) |
| [docs/Decisions/ADR-006](docs/Decisions/ADR-006-lesson-participants.md) | Состав занятия — отдельная таблица `lesson_participants` |
| [docs/Decisions/ADR-007](docs/Decisions/ADR-007-design-source.md) | Источник макетов — Stitch → структура/токены в shadcn, не копия HTML |
| [docs/Decisions/ADR-008](docs/Decisions/ADR-008-event-delivery.md) | Доставка событий: n8n забирает из очереди, Postgres не отправляет; роль `bot_worker` вместо `service_role` |
| [docs/Decisions/ADR-009](docs/Decisions/ADR-009-clinical-data-to-ai-provider.md) | Что из клиники ребёнка покидает периметр ради ИИ |
| [docs/Decisions/ADR-010](docs/Decisions/ADR-010-production-checklist.md) | Чек-лист prod-контура (этап 8b) |
| [docs/Decisions/ADR-011](docs/Decisions/ADR-011-center-readonly.md) | Только чтение при истёкшей подписке — триггер, не гейт в функциях |
| [docs/OBSERVABILITY_SETUP.md](docs/OBSERVABILITY_SETUP.md) | Чек-лист наблюдаемости и лимитов расходов: Sentry, `/api/health` + UptimeRobot, n8n `alerts` в Telegram, Spend Cap Supabase/Vercel. Сверен с репозиторием; эндпоинт уже в коде, остальное — тумблеры и ключи, руками владельца (стадия Prod этапа 8) |
| [docs/Runbooks/prod-frankfurt.md](docs/Runbooks/prod-frankfurt.md) | План переезда prod-базы и функций во Франкфурт вместе с Supabase Pro: подготовка, переключение ночью, откат |

## Дизайн

| Документ | Содержание |
|---|---|
| [docs/Design/README.md](docs/Design/README.md) | Как макеты Stitch переносятся в код — коротко: см. ADR-007 |
| [docs/Design/DESIGN.md](docs/Design/DESIGN.md) | Токены Material 3 → переменные shadcn, 4+1 статусных цвета |
| [docs/Design/stage-4-brief.md](docs/Design/stage-4-brief.md) | Бриф экранов этапа 4 (посещения/абонементы) |
| [docs/Design/screens/*.png](docs/Design/screens/) | Сокращённые копии макетов, не пиксель-в-пиксель |

## Планирование и обратная связь

| Документ | Кто пишет / когда читать |
|---|---|
| [docs/Research/exercise-library-analysis.md](docs/Research/exercise-library-analysis.md) | Откуда взят набор общей библиотеки упражнений (0074): что читалось, как считались частоты, что по доказательной базе подтверждено, какие пробелы и что должен проверить логопед |
| [docs/Research/umai-and-open-crm.md](docs/Research/umai-and-open-crm.md) | Тарифы и модули Umai CRM, открытые CRM и их лицензии: что брать кодом (только MIT/Apache), что — идеями; кандидаты в Backlog |
| [docs/Backlog.md](docs/Backlog.md) | Пожелания с живых показов логопедам. **Агент сам отсюда в работу ничего не берёт** — архитектор вплетает в этапы |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Keep a Changelog / SemVer |
| [reports/TEMPLATE.md](reports/TEMPLATE.md) | Шаблон отчёта по этапу — разделы «Что это даёт» и «Отступления от ТЗ» обязательны |
| [reports/stage-3.md](reports/stage-3.md), [reports/stage-4.md](reports/stage-4.md) | Отчёты по закрытым/частично закрытым этапам — писать/обновлять по ходу, не только в конце |
| [reports/speech-card.md](reports/speech-card.md) | Речевая карта (0063–0068, пять разделов) — не нумерованный этап, отдельный отчёт: что даёт, решения владельца, дефекты, что осталось |
| [reports/finance-audit.md](reports/finance-audit.md) | Аудит финансов и деньги центра (0100–0101, PR #236–#238) — не нумерованный этап: стойка, честные суммы, аванс, выплата зарплаты, переводы, скидки; дефекты и что осталось |

## Роли приложения (не документы — сквозной контекст)

Читается из БД при каждом заходе в `/app` (`apps/web/app/app/layout.tsx`), не из JWT — членство могли отозвать, пока токен жив.

| Роль | Видит |
|---|---|
| `owner` / `admin` | Всё в своём центре: деньги, справочники, все ученики. Разница между ними — управление персоналом (только owner) |
| `teacher` | Свои занятия и своих учеников; остаток абонемента — только словом (`есть`/`заканчивается`/`нет`), не числом; чужие центры/учеников не видит вовсе |
| `parent` | Своих детей на общей `/app` (ветвление по роли, не отдельный `/app/my` — CLAUDE.md, «одна страница на все роли»); остаток — числом (`student_balance` пускает по RLS) |

## Устаревшее — не использовать

- [AGENTS_1.md](AGENTS_1.md) — старая версия правил (Next.js 14, «один пользователь»); реальность и текущий источник истины — CLAUDE.md
- `logoped-crm/` (каталог в корне) — старый MVP, не переносится ни кодом, ни данными (решение 2026-09-09)
