import { describe, expect, it } from 'vitest'
import {
  RECEPTIONIST_HISTORY_LIMIT,
  buildReceptionistRequest,
  maskPhones,
  parseReceptionistReply,
  type ReceptionistContext,
} from './receptionist-request'

const ctx: ReceptionistContext = {
  center_name: 'Центр',
  today: '2026-12-09',
  timezone: 'Asia/Bishkek',
  services: [{ id: 's1', name: 'Логопед', duration_min: 45 }],
  teachers: [{ id: 't1', name: 'Айгерим', booking_mode: 'hours' }],
  history: Array.from({ length: 10 }, (_, i) => ({ role: i % 2 ? ('bot' as const) : ('parent' as const), text: `сообщение ${i}` })),
}

describe('buildReceptionistRequest — граница ADR-009 (7.12)', () => {
  it('история — не больше лимита и только этого чата', () => {
    const body = buildReceptionistRequest(ctx)
    expect(body.messages).toHaveLength(1 + RECEPTIONIST_HISTORY_LIMIT)
    expect(body.messages.at(-1)?.content).toBe('сообщение 9')
  })

  it('в теле нет цен и длительностей: модель не получает цифр услуг', () => {
    const body = JSON.stringify(buildReceptionistRequest(ctx).messages[0])
    expect(body).not.toMatch(/45|сом|цен[аы]\s*\d/)
  })

  it('телефон в тексте родителя маскируется', () => {
    const body = buildReceptionistRequest({ ...ctx, history: [{ role: 'parent', text: 'Мой номер 0700 123 456, перезвоните' }] })
    expect(JSON.stringify(body)).not.toContain('123')
    expect(maskPhones('+996 (700) 12-34-56')).toBe('[телефон]')
  })

  it('один вызов: JSON-ответ, без инструментов', () => {
    const body = buildReceptionistRequest(ctx)
    expect(body.response_format).toEqual({ type: 'json_object' })
    expect(body).not.toHaveProperty('tools')
  })
})

describe('parseReceptionistReply', () => {
  it('ответ с цифрами отбрасывается — цены и время только из базы', () => {
    expect(parseReceptionistReply('{"intent":"pricing_question","service_id":"s1","reply":"Стоит 1500 сом"}', ['s1']).reply).toBeNull()
  })
  it('чужой service_id не принимается', () => {
    expect(parseReceptionistReply('{"intent":"booking_request","service_id":"x","reply":"Подберу время"}', ['s1']).service_id).toBeNull()
  })
  it('битый JSON — other без ответа', () => {
    expect(parseReceptionistReply('не json', ['s1'])).toEqual({ intent: 'other', service_id: null, mood: 'neutral', reply: null })
  })
  it('тон: только явное negative зовёт человека, прочее — neutral', () => {
    expect(parseReceptionistReply('{"intent":"other","mood":"negative","reply":"Понимаю"}', []).mood).toBe('negative')
    expect(parseReceptionistReply('{"intent":"other","mood":"angry","reply":"Понимаю"}', []).mood).toBe('neutral')
    expect(parseReceptionistReply('{"intent":"other","reply":"Понимаю"}', []).mood).toBe('neutral')
  })
  it('тон спрашивается в том же вызове: в инструкции есть поле mood', () => {
    const body = buildReceptionistRequest({ center_name: 'Ц', today: '2026-12-07', timezone: 'Asia/Bishkek', services: [], teachers: [], history: [] })
    expect(body.messages[0]?.content).toContain('"mood"')
  })
})
