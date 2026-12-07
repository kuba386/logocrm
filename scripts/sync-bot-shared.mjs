// Копирует чистую логику ИИ-администратора в бота (этап 22): бот выкатывается
// `railway up` из apps/tg-bot и не видит packages/*. Источник — core и
// contracts (их держит Vitest); совпадение копий проверяет
// packages/core/src/bot-shared-sync.test.ts — забыл запустить этот скрипт,
// CI красный.  Запуск: node scripts/sync-bot-shared.mjs
import { copyFileSync } from 'node:fs'

const pairs = [
  ['packages/core/src/receptionist.ts', 'apps/tg-bot/src/shared/receptionist.ts'],
  ['packages/contracts/src/receptionist-request.ts', 'apps/tg-bot/src/shared/receptionist-request.ts'],
]
for (const [from, to] of pairs) {
  copyFileSync(from, to)
  console.log(`${from} → ${to}`)
}
