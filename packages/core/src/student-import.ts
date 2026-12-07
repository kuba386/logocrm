/**
 * Разбор файла импорта учеников (этап 21, 0118) — чистая логика без DOM.
 *
 * toText и проверка ISO-даты перенесены из Atomic CRM
 * (marmelab/atomic-crm, src/components/atomic-crm/dataImport/parseCell.ts,
 * MIT License, © 2024-present Francois Zaninotto, Marmelab — полный текст в
 * THIRD_PARTY_NOTICES.md). Добавлены даты «ДД.ММ.ГГГГ» и серийные даты Excel.
 *
 * SQL (import_students) принимает только ISO-дату: Postgres с DateStyle MDY
 * прочитал бы «03.04.2019» как 4 марта. Поэтому всё, что не разобрано здесь,
 * уходит в базу заведомо битым значением и возвращается ошибкой строки.
 */

export type ImportCell = string | number | boolean | Date | null | undefined

export type StudentImportField =
  | 'full_name'
  | 'birth_date'
  | 'gender'
  | 'payer_name'
  | 'payer_phone'
  | 'relation'
  | 'notes'

export type StudentImportRow = {
  /** Номер строки в файле (заголовок — строка 1). */
  row_no: number
  full_name: string
  birth_date: string | null
  gender: string | null
  payer_name: string
  payer_phone: string
  relation: string | null
  notes: string | null
  /** Пользователь подтвердил «тот же родитель» при конфликте телефона (0118 Р3). */
  confirm_payer?: boolean
}

/** Значение, которое Postgres гарантированно не прочитает как дату. */
export const INVALID_DATE = 'invalid-date'

/** Обрезанный текст ячейки или undefined для пустой (Atomic CRM, MIT). */
export const toText = (cell: ImportCell): string | undefined => {
  if (cell == null) return undefined
  // Неразрывный пробел и пробел нулевой ширины из Excel — обычный пробел.
  const text = (cell instanceof Date ? cell.toISOString().slice(0, 10) : String(cell))
    .replace(/[\u00a0\u200b]/g, ' ')
    .trim()
  return text === '' ? undefined : text
}

const pad = (n: number) => String(n).padStart(2, '0')

function isoIfReal(y: number, m: number, d: number): string | undefined {
  if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return undefined
  const date = new Date(Date.UTC(y, m - 1, d))
  // Несуществующий день «переезжает» (31.02 → 03.03) — сверяем обратно (Atomic CRM).
  if (date.getUTCFullYear() !== y || date.getUTCMonth() !== m - 1 || date.getUTCDate() !== d) return undefined
  return `${y}-${pad(m)}-${pad(d)}`
}

/** Серийная дата Excel (1900-система): 1 = 01.01.1900, с поправкой на 29.02.1900. */
export function excelSerialToIso(serial: number): string | undefined {
  if (!Number.isFinite(serial) || serial < 1 || serial > 80000) return undefined
  const whole = Math.floor(serial)
  const days = whole > 59 ? whole - 1 : whole
  const date = new Date(Date.UTC(1899, 11, 31) + days * 86400000)
  return isoIfReal(date.getUTCFullYear(), date.getUTCMonth() + 1, date.getUTCDate())
}

/**
 * Дата рождения ячейки → «ГГГГ-ММ-ДД». Пусто — null; не разобрано —
 * INVALID_DATE (строка вернётся из базы ошибкой, а не молча без даты).
 */
export function toBirthDate(cell: ImportCell): string | null {
  if (typeof cell === 'number') return excelSerialToIso(cell) ?? INVALID_DATE
  const text = toText(cell)
  if (text === undefined) return null
  let m = /^(\d{4})-(\d{1,2})-(\d{1,2})$/.exec(text)
  if (m) return isoIfReal(Number(m[1]), Number(m[2]), Number(m[3])) ?? INVALID_DATE
  m = /^(\d{1,2})[./](\d{1,2})[./](\d{4})$/.exec(text)
  if (m) return isoIfReal(Number(m[3]), Number(m[2]), Number(m[1])) ?? INVALID_DATE
  if (/^\d{4,5}(\.\d+)?$/.test(text)) return excelSerialToIso(Number(text)) ?? INVALID_DATE
  return INVALID_DATE
}

const HEADER_ALIASES: Record<StudentImportField, readonly string[]> = {
  full_name: ['фио ребёнка', 'фио ребенка', 'ребёнок', 'ребенок', 'ученик', 'фио ученика', 'имя ребёнка', 'имя ребенка', 'фио'],
  birth_date: ['дата рождения', 'др', 'день рождения'],
  gender: ['пол'],
  payer_name: ['родитель', 'фио родителя', 'плательщик', 'фио плательщика', 'мама', 'контактное лицо'],
  payer_phone: ['телефон родителя', 'телефон', 'номер телефона', 'номер', 'тел'],
  relation: ['кем приходится', 'кто', 'родство'],
  notes: ['заметка', 'примечание', 'комментарий', 'заметки'],
}

export const REQUIRED_IMPORT_FIELDS: readonly StudentImportField[] = ['full_name', 'payer_name', 'payer_phone']

const headerKey = (h: ImportCell) => (toText(h) ?? '').toLowerCase().replace(/ё/g, 'е').replace(/[*:]/g, '').replace(/\s+/g, ' ').trim()

/** Колонка файла → поле импорта по заголовку; первое совпадение выигрывает. */
export function mapImportHeaders(headers: readonly ImportCell[]): Partial<Record<StudentImportField, number>> {
  const mapping: Partial<Record<StudentImportField, number>> = {}
  headers.forEach((h, index) => {
    const key = headerKey(h)
    if (!key) return
    for (const [field, aliases] of Object.entries(HEADER_ALIASES) as [StudentImportField, readonly string[]][]) {
      if (mapping[field] !== undefined) continue
      if (aliases.some((a) => a.replace(/ё/g, 'е') === key)) {
        mapping[field] = index
        return
      }
    }
  })
  return mapping
}

/**
 * Таблица файла (первая строка — заголовки) → строки импорта. Полностью
 * пустые строки пропускаются; missing — обязательные колонки, которых нет.
 */
export function tableToImportRows(table: readonly (readonly ImportCell[])[]): {
  rows: StudentImportRow[]
  missing: StudentImportField[]
} {
  const [header = [], ...body] = table
  const map = mapImportHeaders(header)
  const missing = REQUIRED_IMPORT_FIELDS.filter((f) => map[f] === undefined)
  const cell = (row: readonly ImportCell[], f: StudentImportField) => (map[f] === undefined ? undefined : row[map[f]!])
  const rows: StudentImportRow[] = []
  body.forEach((row, i) => {
    if (row.every((c) => toText(c) === undefined)) return
    rows.push({
      row_no: i + 2,
      full_name: toText(cell(row, 'full_name')) ?? '',
      birth_date: toBirthDate(cell(row, 'birth_date')),
      gender: toText(cell(row, 'gender')) ?? null,
      payer_name: toText(cell(row, 'payer_name')) ?? '',
      payer_phone: toText(cell(row, 'payer_phone')) ?? '',
      relation: toText(cell(row, 'relation')) ?? null,
      notes: toText(cell(row, 'notes')) ?? null,
    })
  })
  return { rows, missing }
}

/** Боевая загрузка — пачками (0118: не больше 50 строк за вызов). */
export const IMPORT_BATCH_SIZE = 50
export const IMPORT_MAX_ROWS = 500

export function chunkRows<T>(rows: readonly T[], size = IMPORT_BATCH_SIZE): T[][] {
  const out: T[][] = []
  for (let i = 0; i < rows.length; i += size) out.push(rows.slice(i, i + size))
  return out
}
