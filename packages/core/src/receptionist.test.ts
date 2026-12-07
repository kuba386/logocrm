import { describe, expect, it } from 'vitest'
import { classifyIntent, extractDatePreference, extractTimePreference, filterSlotsByTime } from './receptionist'

// «Сегодня» — среда 9.12.2026 (как отдаёт receptionist_begin в поясе центра).
const TODAY = '2026-12-09'

describe('classifyIntent (по образцу WhatsApp Receptionist)', () => {
  it.each([
    ['Сколько стоит занятие у логопеда?', 'pricing_question'],
    ['Хочу записать сына на консультацию завтра', 'booking_request'],
    ['Нужно перенести занятие на пятницу', 'reschedule_request'],
    ['Отмените, пожалуйста, запись — не придём', 'cancellation_request'],
    ['До скольки вы работаете?', 'opening_hours_question'],
    ['Позовите администратора', 'human_handoff'],
    ['Канча турат?', 'pricing_question'],
  ])('%s → %s', (text, intent) => {
    expect(classifyIntent(text).intent).toBe(intent)
  })

  it.each([
    'Я недовольна занятиями, ребёнок не продвинулся',
    'Хочу пожаловаться на специалиста',
    'Это безобразие, нас никто не встретил',
    'Верните деньги за абонемент',
    'Нам нахамили на ресепшене',
    'Биз нааразыбыз',
  ])('жалоба первой, раньше других намерений: %s', (text) => {
    const r = classifyIntent(text)
    expect(r.intent).toBe('complaint')
    expect(r.confidence).toBeGreaterThanOrEqual(0.6)
  })

  it('жалоба сильнее отмены: «отмените запись, мы недовольны»', () => {
    expect(classifyIntent('Отмените запись, мы недовольны занятием').intent).toBe('complaint')
  })

  it.each([
    'Хочу записать сына на консультацию завтра',
    'Довольны занятиями, спасибо!',
    'Сколько стоит диагностика?',
    'Жалобы: не выговаривает Р и Л, хотим консультацию',
    'Ребёнок жалуется, что трудно читать',
    'Ужасно хочу записаться к вам',
  ])(
    'обычное сообщение — не жалоба: %s',
    (text) => {
      expect(classifyIntent(text).intent).not.toBe('complaint')
    },
  )

  it('непонятное — other с низкой уверенностью (дальше — модель)', () => {
    const r = classifyIntent('у сына в садике сказали проверить речь')
    expect(r.intent).toBe('other')
    expect(r.confidence).toBeLessThan(0.6)
  })
})

describe('extractTimePreference', () => {
  it('маркер части дня читается до часа: «в 3 дня» — 15:00', () => {
    expect(extractTimePreference('в 3 дня')).toEqual({ dayPart: 'exact_hour', startHour: 15, endHour: 16 })
  })
  it('без маркера «после 5» — 17:00', () => {
    expect(extractTimePreference('завтра после 5')).toMatchObject({ dayPart: 'after_hour', startHour: 17 })
  })
  it('«до 12» и «утром»', () => {
    expect(extractTimePreference('до 12')).toMatchObject({ dayPart: 'before_hour', endHour: 12 })
    expect(extractTimePreference('лучше утром')).toEqual({ dayPart: 'morning', startHour: 8, endHour: 13 })
  })
  it('время не названо — any', () => {
    expect(extractTimePreference('запишите нас').dayPart).toBe('any')
  })
})

describe('extractDatePreference — «сегодня» из базы, не из часов сервера', () => {
  it('послезавтра проверяется до завтра', () => {
    expect(extractDatePreference('послезавтра', TODAY)?.from).toBe('2026-12-11')
    expect(extractDatePreference('завтра после 5', TODAY)?.from).toBe('2026-12-10')
  })
  it('день недели — ближайший будущий', () => {
    expect(extractDatePreference('в четверг утром', TODAY)?.from).toBe('2026-12-10')
    expect(extractDatePreference('в среду', TODAY)?.from).toBe('2026-12-16')
  })
  it('следующая неделя — с понедельника, 7 дней', () => {
    expect(extractDatePreference('на следующей неделе', TODAY)).toMatchObject({ from: '2026-12-14', days: 7 })
  })
  it('дата словами и цифрами, переход года', () => {
    expect(extractDatePreference('15 декабря', TODAY)?.from).toBe('2026-12-15')
    expect(extractDatePreference('5 января', TODAY)?.from).toBe('2027-01-05')
    expect(extractDatePreference('на 20.12', TODAY)?.from).toBe('2026-12-20')
  })
  it('несуществующая дата — null, а не выдуманный день', () => {
    expect(extractDatePreference('31 февраля', TODAY)).toBeNull()
  })
})

describe('filterSlotsByTime — только сужает список из базы', () => {
  const slots = [
    { starts_at: '2026-12-10T03:00:00Z' }, // 09:00 Бишкек
    { starts_at: '2026-12-10T08:00:00Z' }, // 14:00
    { starts_at: '2026-12-10T12:00:00Z' }, // 18:00
  ]
  it('после 17 в поясе центра', () => {
    expect(filterSlotsByTime(slots, extractTimePreference('после 5'), 'Asia/Bishkek')).toEqual([slots[2]])
  })
  it('без пожелания — все', () => {
    expect(filterSlotsByTime(slots, extractTimePreference('когда удобно'), 'Asia/Bishkek')).toHaveLength(3)
  })
})
