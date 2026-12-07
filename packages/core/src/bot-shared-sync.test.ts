import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { describe, expect, it } from 'vitest'

// Бот (apps/tg-bot) выкатывается отдельно и держит копии чистой логики
// ИИ-администратора. Копия разошлась с источником — запустите
// `node scripts/sync-bot-shared.mjs` (этап 22).
const root = fileURLToPath(new URL('../../../', import.meta.url))
const pairs = [
  ['packages/core/src/receptionist.ts', 'apps/tg-bot/src/shared/receptionist.ts'],
  ['packages/contracts/src/receptionist-request.ts', 'apps/tg-bot/src/shared/receptionist-request.ts'],
]

describe('копии логики в боте совпадают с источником', () => {
  it.each(pairs)('%s = %s', (from, to) => {
    expect(readFileSync(root + to, 'utf8')).toBe(readFileSync(root + from, 'utf8'))
  })
})
