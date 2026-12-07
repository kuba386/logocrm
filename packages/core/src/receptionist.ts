/**
 * ИИ-администратор (этап 22, 0119) — разбор сообщения родителя правилами.
 *
 * Перенесено из WhatsApp Receptionist (hiberius/whatsapp-receptionist,
 * src/server/ai/intent-router.ts и src/server/ai/booking-extractor.ts,
 * MIT License, © 2026 Christian Calabrò — полный текст в
 * THIRD_PARTY_NOTICES.md). Устройство то же: намерения правилами с
 * уверенностью, маркер части дня читается до часа («в 3 дня» → 15:00), без
 * маркера «в 4» значит 16:00, «послезавтра» проверяется до «завтра»,
 * несуществующая дата — «не понял», а не выдуманный день. Словари —
 * русские (и частые кыргызские слова); «сегодня» и пояс — из базы
 * (receptionist_begin), не из часов сервера бота.
 */

export const RECEPTIONIST_INTENTS = [
  'booking_request',
  'reschedule_request',
  'cancellation_request',
  'pricing_question',
  'opening_hours_question',
  'human_handoff',
  'complaint',
  'other',
] as const

export type ReceptionistIntent = (typeof RECEPTIONIST_INTENTS)[number]

export type IntentClassification = {
  intent: ReceptionistIntent
  confidence: number
  signals: string[]
}

/** Ниже порога уверенности — спрашиваем модель (их LlmIntentClassifier: 0,6). */
export const INTENT_CONFIDENCE_THRESHOLD = 0.6

type IntentRule = { intent: ReceptionistIntent; signals: RegExp[]; confidence: number; minMatches?: number }

// \b в JS не работает с кириллицей — границы слова через \p{L}.
const w = (body: string) => new RegExp(`(?<![\\p{L}\\d])(?:${body})(?![\\p{L}])`, 'u')

const RULES: IntentRule[] = [
  // Этап 24: жалоба проверяется первой — недовольного родителя сразу ведёт
  // человек (как Customer Agent у HubSpot), модель не вызывается.
  // «Жалобы» в логопедии — симптомы («жалобы: не выговаривает Р»), поэтому
  // только «жалоба/пожаловаться на вас, специалиста, центр…».
  {
    intent: 'complaint',
    confidence: 0.92,
    signals: [
      w(
        '(?:жалоб\\p{L}*|пожаловат\\p{L}*) на (?:вас|специалист\\p{L}*|логопед\\p{L}*|педагог\\p{L}*|администратор\\p{L}*|центр\\p{L}*|сотрудник\\p{L}*)|недоволен|недовольн\\p{L}*|возмущ\\p{L}*|безобрази\\p{L}*|хамств\\p{L}*|хамит\\p{L}*|нахамил\\p{L}*|обман\\p{L}*|разочаров\\p{L}*|верните деньги|вернуть деньги|возврат денег|нааразы\\p{L}*|даттан\\p{L}*',
      ),
    ],
  },
  {
    intent: 'reschedule_request',
    confidence: 0.89,
    minMatches: 2,
    signals: [w('перенест\\p{L}*|перенос\\p{L}*|поменять|сдвинуть'), w('заняти\\p{L}*|запис\\p{L}*|урок\\p{L}*|время')],
  },
  {
    intent: 'cancellation_request',
    confidence: 0.9,
    minMatches: 2,
    signals: [w('отмен\\p{L}*|не придём|не придем|не сможем'), w('заняти\\p{L}*|запис\\p{L}*|урок\\p{L}*')],
  },
  {
    intent: 'pricing_question',
    confidence: 0.82,
    signals: [w('сколько стоит|цен\\p{L}*|стоимост\\p{L}*|прайс|почём|почем|канча турат|баасы')],
  },
  {
    intent: 'opening_hours_question',
    confidence: 0.82,
    signals: [w('часы работы|график\\p{L}*|работаете|до скольки|во сколько открыва\\p{L}*|выходн\\p{L}*')],
  },
  {
    intent: 'human_handoff',
    confidence: 0.86,
    signals: [w('администратор\\p{L}*|оператор\\p{L}*|человек\\p{L}*|живой|позвоните|перезвоните|менеджер\\p{L}*')],
  },
  {
    intent: 'booking_request',
    confidence: 0.88,
    signals: [
      w('записать\\p{L}*|запис\\p{L}*|прийти|придти|приём|прием|консультаци\\p{L}*|диагностик\\p{L}*|свободн\\p{L}*|жазыл\\p{L}*'),
      w('сегодня|завтра|послезавтра|недел\\p{L}*|утр\\p{L}*|вечер\\p{L}*|когда|время|окно|окошк\\p{L}*'),
    ],
  },
]

export function normalizeForMatching(text: string): string {
  return text.toLowerCase().replace(/ё/g, 'е').replace(/[ \s]+/g, ' ').trim()
}

const round = (v: number) => Math.round(Math.min(v, 0.99) * 100) / 100

export function classifyIntent(text: string): IntentClassification {
  const t = normalizeForMatching(text)
  if (!t) return { intent: 'other', confidence: 0.2, signals: [] }
  for (const rule of RULES) {
    const matched = rule.signals.filter((r) => r.test(t)).map((r) => r.source)
    if (matched.length >= (rule.minMatches ?? 1)) {
      return { intent: rule.intent, confidence: round(rule.confidence + Math.min(0.08, matched.length * 0.03)), signals: matched }
    }
  }
  return { intent: 'other', confidence: 0.45, signals: [] }
}

// ---- Время -----------------------------------------------------------------------------------------

export type DayPart = 'any' | 'morning' | 'afternoon' | 'evening' | 'after_hour' | 'before_hour' | 'exact_hour'
export type TimePreference = { dayPart: DayPart; startHour: number | null; endHour: number | null }
type Marker = 'morning' | 'afternoon' | 'evening'

const MORNING = w('утр\\p{L}*|с утра|до обеда')
const AFTERNOON = w('дн[её]м|дня|после обеда|обед\\p{L}*')
const EVENING = w('вечер\\p{L}*')
const HOUR = '(?<hour>\\d{1,2})(?:[:.](?<minutes>\\d{2}))?'
const AFTER = new RegExp(`(?:после|позже|не раньше)\\s+${HOUR}`, 'u')
const BEFORE = new RegExp(`(?:до|раньше|не позже)\\s+${HOUR}`, 'u')
const EXACT = new RegExp(`(?:^|\\s)(?:в|на|к)\\s+${HOUR}(?![\\d./-])`, 'u')

function marker(t: string): Marker | null {
  if (MORNING.test(t)) return 'morning'
  if (EVENING.test(t)) return 'evening'
  if (AFTERNOON.test(t)) return 'afternoon'
  return null
}

function hour24(h: number, m: Marker | null): number {
  if (m === 'morning') return h
  if (m === 'afternoon' || m === 'evening') return h < 12 ? h + 12 : h
  // Без маркера «в 4» — это 16:00: ночью логопеды не принимают (как у источника).
  return h >= 1 && h <= 7 ? h + 12 : h
}

function clock(re: RegExp, t: string, m: Marker | null): number | null {
  const match = re.exec(t)
  if (!match?.groups?.hour) return null
  const h = Number(match.groups.hour)
  const min = match.groups.minutes ? Number(match.groups.minutes) : 0
  if (h > 23 || min > 59) return null
  return hour24(h, m) + min / 60
}

export function extractTimePreference(text: string): TimePreference {
  const t = normalizeForMatching(text)
  const m = marker(t)
  const after = clock(AFTER, t, m)
  if (after !== null) return { dayPart: 'after_hour', startHour: after, endHour: Math.max(after + 1, 21) }
  const before = clock(BEFORE, t, m)
  if (before !== null) return { dayPart: 'before_hour', startHour: before > 8 ? 8 : 0, endHour: before }
  const exact = clock(EXACT, t, m)
  if (exact !== null) return { dayPart: 'exact_hour', startHour: exact, endHour: Math.min(exact + 1, 24) }
  if (m === 'morning') return { dayPart: 'morning', startHour: 8, endHour: 13 }
  if (m === 'afternoon') return { dayPart: 'afternoon', startHour: 13, endHour: 18 }
  if (m === 'evening') return { dayPart: 'evening', startHour: 18, endHour: 21 }
  return { dayPart: 'any', startHour: null, endHour: null }
}

// ---- Дата ------------------------------------------------------------------------------------------

/** Окно дат «с from, days дней» в календаре центра (ISO, без часов). */
export type DatePreference = { from: string; days: number; label: string }

const WEEKDAYS: [RegExp, number, string][] = [
  [w('понедельник\\p{L}*|пн'), 1, 'понедельник'],
  [w('вторник\\p{L}*|вт'), 2, 'вторник'],
  [w('сред\\p{L}*|ср'), 3, 'среда'],
  [w('четверг\\p{L}*|чт'), 4, 'четверг'],
  [w('пятниц\\p{L}*|пт'), 5, 'пятница'],
  [w('суббот\\p{L}*|сб'), 6, 'суббота'],
  [w('воскресень\\p{L}*|вс'), 0, 'воскресенье'],
]
const MONTHS = ['январ', 'феврал', 'март', 'апрел', 'ма[йя]', 'июн', 'июл', 'август', 'сентябр', 'октябр', 'ноябр', 'декабр']

function addDays(iso: string, n: number): string {
  const d = new Date(`${iso}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

function realDate(y: number, m: number, d: number): string | null {
  const date = new Date(Date.UTC(y, m - 1, d))
  if (date.getUTCFullYear() !== y || date.getUTCMonth() !== m - 1 || date.getUTCDate() !== d) return null
  return date.toISOString().slice(0, 10)
}

/** Ближайшая будущая дата с этим днём и месяцем (сегодня — тоже). */
function nextOccurrence(today: string, month: number, day: number): string | null {
  const y = Number(today.slice(0, 4))
  const thisYear = realDate(y, month, day)
  if (thisYear === null) return realDate(y + 1, month, day)
  return thisYear >= today ? thisYear : realDate(y + 1, month, day)
}

/**
 * Дата из сообщения. `today` — «сегодня» в поясе центра из базы. null —
 * дату не назвали или назвали несуществующую («31 февраля»): лучше
 * переспросить, чем выдумать день (как у источника).
 */
export function extractDatePreference(text: string, today: string): DatePreference | null {
  const t = normalizeForMatching(text)
  if (w('послезавтра').test(t)) return { from: addDays(today, 2), days: 1, label: 'послезавтра' }
  if (w('завтра|эртең|эртен').test(t)) return { from: addDays(today, 1), days: 1, label: 'завтра' }
  if (w('сегодня|бүгүн|бугун').test(t)) return { from: today, days: 1, label: 'сегодня' }
  const inDays = /через\s+(\d{1,2})\s+д/u.exec(t)
  if (inDays) return { from: addDays(today, Number(inDays[1])), days: 1, label: `через ${inDays[1]} дн.` }
  if (w('на следующей неделе|следующ\\p{L}* недел\\p{L}*').test(t)) {
    const dow = new Date(`${today}T00:00:00Z`).getUTCDay()
    return { from: addDays(today, ((8 - dow) % 7) || 7), days: 7, label: 'следующая неделя' }
  }
  if (w('на этой неделе|эт\\p{L}* недел\\p{L}*').test(t)) return { from: today, days: 7, label: 'эта неделя' }

  const named = new RegExp(`(?<![\\d])(\\d{1,2})\\s+(${MONTHS.join('|')})\\p{L}*`, 'u').exec(t)
  if (named) {
    const [, dayText = '', monthText = ''] = named
    const month = MONTHS.findIndex((m) => new RegExp(`^${m}`, 'u').test(monthText)) + 1
    const date = nextOccurrence(today, month, Number(dayText))
    return date ? { from: date, days: 1, label: `${dayText} ${monthText}` } : null
  }
  const numeric = /(?<![\d])(\d{1,2})[./](\d{1,2})(?:[./](\d{2,4}))?(?![\d])/u.exec(t)
  if (numeric) {
    const [, d = '', m = '', y] = numeric
    const year = y ? Number(y.length === 2 ? `20${y}` : y) : null
    const date = year ? realDate(year, Number(m), Number(d)) : nextOccurrence(today, Number(m), Number(d))
    return date ? { from: date, days: 1, label: `${d}.${m}` } : null
  }
  for (const [re, dow, label] of WEEKDAYS) {
    if (re.test(t)) {
      const todayDow = new Date(`${today}T00:00:00Z`).getUTCDay()
      return { from: addDays(today, (dow - todayDow + 7) % 7 || 7), days: 1, label }
    }
  }
  return null
}

// ---- Отбор окон ------------------------------------------------------------------------------------

/**
 * Сужение окон из базы по пожеланию времени (их filterSlotsByBookingRequest).
 * Только сужает: окончательно решает submit_booking_request.
 */
export function filterSlotsByTime<T extends { starts_at: string }>(slots: readonly T[], pref: TimePreference, timeZone: string): T[] {
  if (pref.dayPart === 'any' || pref.startHour === null || pref.endHour === null) return [...slots]
  const fmt = new Intl.DateTimeFormat('en-GB', { timeZone, hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
  return slots.filter((s) => {
    const [h, m] = fmt.format(new Date(s.starts_at)).split(':').map(Number)
    const hour = (h ?? 0) + (m ?? 0) / 60
    return hour >= (pref.startHour as number) && hour < (pref.endHour as number)
  })
}
