/**
 * Запрос к модели ИИ-администратора (этап 22, 0119) — чистые функции без сети.
 * Vitest держит границу ADR-009 (дополнение 7.12.2026):
 *   - в теле — инструкция, дата и пояс центра, названия услуг и имена
 *     специалистов, не больше HISTORY_LIMIT сообщений этого чата;
 *   - ни цен, ни телефонов: номера в тексте родителя маскируются до отправки;
 *   - один вызов на сообщение; модель выбирает намерение и пишет короткий
 *     ответ без цифр — цены, окна и часы подставляет бот из базы.
 */

export const RECEPTIONIST_MODEL = 'gpt-4o-mini'
export const RECEPTIONIST_HISTORY_LIMIT = 6

export type ReceptionistContext = {
  center_name: string
  today: string
  timezone: string
  services: { id: string; name: string; duration_min: number }[]
  teachers: { id: string; name: string; booking_mode: string | null }[]
  history: { role: 'parent' | 'bot' | 'staff'; text: string }[]
}

/** Телефон в свободном тексте — маска: контакты собирает кнопка «Поделиться номером». */
export function maskPhones(text: string): string {
  return text.replace(/(?:\+?\d[\d\s()-]{7,}\d)/g, '[телефон]')
}

export function receptionistSystemPrompt(ctx: ReceptionistContext): string {
  return [
    `Ты — вежливый администратор логопедического центра «${ctx.center_name}» в Telegram. Пишешь по-русски, коротко, на «вы».`,
    `Сегодня ${ctx.today}, пояс ${ctx.timezone}.`,
    `Услуги: ${ctx.services.map((s) => s.name).join('; ') || 'нет'}.`,
    `Специалисты: ${ctx.teachers.map((t) => t.name).join('; ') || 'нет'}.`,
    'Не называй цены, суммы, даты, время и свободные окна — их покажет система. Не обещай того, чего нет в списке услуг.',
    'Не ставь диагнозов и не давай медицинских советов: предложи консультацию специалиста.',
    'Не проси телефон и имена в тексте — система попросит их кнопками.',
    'Ответь строго JSON: {"intent": один из booking_request|pricing_question|opening_hours_question|reschedule_request|cancellation_request|human_handoff|other, "service_id": id услуги из списка или null, "reply": одно-два предложения без цифр}.',
    `Услуги с id: ${JSON.stringify(ctx.services.map((s) => ({ id: s.id, name: s.name })))}`,
  ].join('\n')
}

export type ReceptionistRequestBody = {
  model: string
  temperature: number
  max_tokens: number
  response_format: { type: 'json_object' }
  messages: { role: 'system' | 'user' | 'assistant'; content: string }[]
}

export function buildReceptionistRequest(ctx: ReceptionistContext): ReceptionistRequestBody {
  const history = ctx.history.slice(-RECEPTIONIST_HISTORY_LIMIT)
  return {
    model: RECEPTIONIST_MODEL,
    temperature: 0.2,
    max_tokens: 200,
    response_format: { type: 'json_object' },
    messages: [
      { role: 'system', content: receptionistSystemPrompt(ctx) },
      ...history.map((m) => ({
        role: m.role === 'parent' ? ('user' as const) : ('assistant' as const),
        content: m.role === 'parent' ? maskPhones(m.text) : m.text,
      })),
    ],
  }
}

export type ReceptionistReply = { intent: string; service_id: string | null; reply: string | null }

/**
 * Разбор ответа модели. Ответ с цифрами отбрасывается: модель не должна
 * называть цены и время — их подставляет бот из базы.
 */
export function parseReceptionistReply(content: string | null | undefined, serviceIds: string[]): ReceptionistReply {
  try {
    const raw = JSON.parse(content ?? '') as Record<string, unknown>
    const intent = typeof raw.intent === 'string' ? raw.intent : 'other'
    const serviceId = typeof raw.service_id === 'string' && serviceIds.includes(raw.service_id) ? raw.service_id : null
    const reply = typeof raw.reply === 'string' && raw.reply.trim() && !/\d/.test(raw.reply) ? raw.reply.trim().slice(0, 600) : null
    return { intent, service_id: serviceId, reply }
  } catch {
    return { intent: 'other', service_id: null, reply: null }
  }
}
