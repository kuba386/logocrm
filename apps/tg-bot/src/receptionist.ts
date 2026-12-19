import { env } from './env.ts'
import { rpc, RpcError } from './supabase.ts'
import { sendMessage, type Button } from './telegram.ts'
import {
  INTENT_CONFIDENCE_THRESHOLD,
  classifyIntent,
  extractDatePreference,
  extractTimePreference,
  filterSlotsByTime,
} from './shared/receptionist.ts'
import {
  buildReceptionistRequest,
  parseReceptionistReply,
  type ReceptionistContext,
} from './shared/receptionist-request.ts'

/**
 * ИИ-администратор центра (этап 22, 0119). Разговор ведёт база
 * (receptionist_*): лимит, резерв, состояния, запись. Здесь — разбор
 * сообщения (правила, при неуверенности — один вызов OpenAI), кнопки и
 * сбор полей заявки. Порядок: сначала запись в базу, потом отправка —
 * receptionist_finish вернёт false, если разговор уже взял сотрудник.
 *
 * Логика разбора — копия packages/core и packages/contracts
 * (`node scripts/sync-bot-shared.mjs`), перенесённая из WhatsApp Receptionist
 * (MIT, см. THIRD_PARTY_NOTICES.md).
 */

export const ASK_PREFIX = 'ask_'

const CONSENT =
  'Здравствуйте! Я ИИ-помощник центра «{center}». Отвечаю на вопросы и помогаю записаться.\n\n' +
  'Ваши сообщения обрабатывает ИИ (OpenAI), переписку видит администратор центра, текст хранится 90 дней. ' +
  'Имя ребёнка и телефон я попрошу отдельными кнопками. Отключиться — команда /stop.\n\nПродолжить?'

const WELCOME =
  'Спасибо! Спросите про услуги или стоимость, или напишите, когда вам удобно прийти, — я подберу время. ' +
  'Позвать администратора — напишите «администратор».'

const HANDOFF_TEXT = 'Передал ваш вопрос администратору центра — он ответит здесь.'
const COMPLAINT_TEXT = 'Понимаю вас и сожалею, что так вышло. Передал ваше сообщение администратору центра — он свяжется с вами здесь.'

/**
 * Жалоба в разговоре, который уже у человека (лимит, недоступность, «Взять»):
 * только правило, без модели. База повышает причину до complaint одним
 * событием стойке (0121 Р5).
 */
async function escalateComplaint(chatId: number, text: string): Promise<void> {
  if (classifyIntent(text).intent === 'complaint') {
    await rpc('receptionist_handoff', { p_chat: chatId, p_reason: 'complaint' })
  }
}

/** Причина передачи для уведомления стойке (event_messages, 0121). */
function handoffReason(intent: string): string {
  switch (intent) {
    case 'complaint':
      return 'complaint'
    case 'human_handoff':
      return 'asked'
    case 'reschedule_request':
      return 'reschedule'
    case 'cancellation_request':
      return 'cancel'
    default:
      return 'unsure'
  }
}

type BeginResult =
  | { status: 'no_chat' | 'pending_note' | 'duplicate' | 'empty' | 'handed_off' | 'unavailable' | 'limit' }
  | ({ status: 'ok'; turn_id: string } & ReceptionistContext)

type Slot = { teacher_id: string; starts_at: string; ends_at: string }

/**
 * Состояние сбора заявки — в памяти процесса: окна и шаг «имя/телефон».
 * Перезапуск бота сбрасывает его — родитель выберет время заново; данные не
 * теряются, заявки ещё нет. Имена и телефон в модель не идут (ADR-009, 7.12).
 */
type Draft = {
  timezone: string
  serviceId: string
  slots: Slot[]
  chosen?: Slot
  child?: string
  parent?: string
  step?: 'child' | 'parent' | 'phone'
}
const drafts = new Map<number, Draft>()

export async function handleAskStart(chatId: number, slug: string): Promise<void> {
  const open = await rpc<{ available: boolean; center_name?: string }>('receptionist_open', { p_chat: chatId, p_slug: slug })
  if (!open.available || !open.center_name) {
    await sendMessage(chatId, 'ИИ-помощник этого центра сейчас недоступен. Запишитесь на сайте центра или позвоните администратору.')
    return
  }
  await sendMessage(chatId, CONSENT.replace('{center}', open.center_name), {
    buttons: [[{ text: 'Согласен, продолжить', callback_data: `ry:${slug}`.slice(0, 64) }]],
  })
}

/** Кнопки ИИ-администратора: ry — согласие, rs — окно, rv — услуга. */
export async function handleReceptionistCallback(chatId: number, data: string): Promise<string | null> {
  const [prefix, arg] = data.split(':', 2)
  if (prefix === 'ry' && arg) {
    await rpc('receptionist_consent', { p_chat: chatId, p_slug: arg })
    drafts.delete(chatId)
    await sendMessage(chatId, WELCOME)
    return 'Готово'
  }
  if (prefix === 'rs' && arg !== undefined) {
    const draft = drafts.get(chatId)
    const slot = draft?.slots[Number(arg)]
    if (!draft || !slot) return 'Окна устарели — напишите, когда вам удобно, я подберу заново'
    draft.chosen = slot
    draft.step = 'child'
    await sendMessage(chatId, `Записываю на ${formatSlot(slot, draft.timezone)}. Как зовут ребёнка?`, { forceReply: 'Имя ребёнка' })
    return 'Выбрано'
  }
  return null
}

/**
 * Текст в ИИ-чате. false — у чата нет ИИ-разговора или ждёт заметка
 * специалиста: дальше обычная обработка бота (заметка важнее, А-3).
 */
export async function handleReceptionistText(chatId: number, text: string, messageId: number | null): Promise<boolean> {
  const draft = drafts.get(chatId)
  if (draft?.step === 'child' || draft?.step === 'parent') {
    // Имена — в заявку, не в модель и не в переписку (ADR-009, 7.12).
    if (draft.step === 'child') {
      draft.child = text.trim().slice(0, 100)
      draft.step = 'parent'
      await sendMessage(chatId, 'Как вас зовут?', { forceReply: 'Ваше имя' })
    } else {
      draft.parent = text.trim().slice(0, 100)
      draft.step = 'phone'
      await sendMessage(chatId, 'Нажмите кнопку ниже, чтобы поделиться номером телефона.', { contact: 'Поделиться номером' })
    }
    return true
  }

  const begin = await rpc<BeginResult>('receptionist_begin', { p_chat: chatId, p_tg_message_id: messageId, p_text: text })
  if (begin.status === 'no_chat' || begin.status === 'pending_note') return false
  if (begin.status === 'unavailable' || begin.status === 'limit') {
    drafts.delete(chatId)
    await escalateComplaint(chatId, text)
    await sendMessage(chatId, HANDOFF_TEXT)
    return true
  }
  if (begin.status !== 'ok') {
    // Разговор уже ведёт сотрудник: модель не зовём, но жалобу видно (этап 24).
    if (begin.status === 'handed_off') await escalateComplaint(chatId, text)
    return true
  }

  const rule = classifyIntent(text)
  let intent: string = rule.intent
  let serviceId: string | null = begin.services.length === 1 ? (begin.services[0]?.id ?? null) : null
  let modelReply: string | null = null
  let negative = rule.intent === 'complaint'
  let usage: { model: string; in: number; out: number } | null = null

  if (rule.confidence < INTENT_CONFIDENCE_THRESHOLD && env.openaiKey) {
    const answer = await askModel(begin)
    if (answer) {
      usage = answer.usage
      const parsed = parseReceptionistReply(answer.content, begin.services.map((s) => s.id))
      intent = parsed.intent
      serviceId = parsed.service_id ?? serviceId
      modelReply = parsed.reply
      negative = negative || parsed.mood === 'negative' || parsed.intent === 'complaint'
    }
  }

  let reply: string
  let buttons: Button[][] | undefined
  let handoff = false

  // Этап 24: недовольного родителя ведёт человек — раньше любых других веток.
  if (negative) {
    intent = 'complaint'
    reply = COMPLAINT_TEXT
    handoff = true
  } else if (intent === 'human_handoff' || intent === 'reschedule_request' || intent === 'cancellation_request') {
    reply = HANDOFF_TEXT
    handoff = true
  } else if (intent === 'pricing_question') {
    const prices = await rpc<{ name: string; price: string }[]>('receptionist_prices', { p_chat: chatId })
    if (prices.length === 0) {
      reply = 'Стоимость подскажет администратор — передал ему ваш вопрос.'
      handoff = true
    } else {
      reply = 'Стоимость:\n' + prices.map((p) => `• ${p.name} — ${p.price}`).join('\n') + '\n\nХотите записаться? Напишите, когда удобно.'
    }
  } else if (intent === 'booking_request') {
    const offer = await offerSlots(chatId, begin, serviceId, text)
    reply = offer.text
    buttons = offer.buttons
    handoff = offer.handoff
  } else if (intent === 'opening_hours_question') {
    reply = 'Напишите, в какой день и время вам удобно, — я покажу свободные окна.'
  } else {
    reply = modelReply ?? 'Подскажите, вы хотите записаться или узнать стоимость? Если нужен человек — напишите «администратор».'
  }

  const delivered = await rpc<boolean>('receptionist_finish', {
    p_turn: begin.turn_id,
    p_reply: reply,
    p_intent: intent,
    p_used_model: usage !== null,
    p_model: usage?.model ?? null,
    p_tokens_in: usage?.in ?? 0,
    p_tokens_out: usage?.out ?? 0,
  })
  if (!delivered) {
    // Разговор взял сотрудник, пока шёл вызов модели — молчим, но жалобу не теряем.
    if (negative) await rpc('receptionist_handoff', { p_chat: chatId, p_reason: 'complaint' })
    return true
  }
  // Этап 24: передача — до ответа родителю. Упади бот между ними, стойка уже
  // знает о разговоре; наоборот родителю сказали бы «передал», а чат остался
  // бы у ИИ без события (ревью архитектора, п. 13).
  if (handoff) await rpc('receptionist_handoff', { p_chat: chatId, p_reason: handoffReason(intent) })
  await sendMessage(chatId, reply, buttons ? { buttons } : undefined)
  return true
}

/** Телефон по кнопке → заявка через витрину (receptionist_book). */
export async function handleReceptionistContact(chatId: number, phone: string): Promise<boolean> {
  const draft = drafts.get(chatId)
  if (!draft || draft.step !== 'phone' || !draft.chosen || !draft.child || !draft.parent) return false
  try {
    await rpc('receptionist_book', {
      p_chat: chatId,
      p_service: draft.serviceId,
      p_teacher: draft.chosen.teacher_id,
      p_starts_at: draft.chosen.starts_at,
      p_child: draft.child,
      p_parent: draft.parent,
      p_phone: phone,
    })
    await sendMessage(
      chatId,
      `Заявка отправлена: ${formatSlot(draft.chosen, draft.timezone)}. Администратор подтвердит запись и напишет вам.`,
      { removeKeyboard: true },
    )
  } catch (error) {
    // «Время уже заняли» и прочие отказы витрины — текст базы; без автоповтора.
    await sendMessage(
      chatId,
      (error instanceof RpcError ? error.message : 'Не получилось оформить заявку') + ' Напишите, когда вам удобно, — подберу другое время.',
      { removeKeyboard: true },
    )
  }
  drafts.delete(chatId)
  return true
}

async function offerSlots(
  chatId: number,
  ctx: ReceptionistContext,
  serviceId: string | null,
  text: string,
): Promise<{ text: string; buttons?: Button[][]; handoff: boolean }> {
  if (!serviceId) {
    const names = ctx.services.map((s) => s.name).join(', ')
    return { text: `На какую услугу записать? ${names ? `Есть: ${names}.` : ''}`, handoff: false }
  }
  const date = extractDatePreference(text, ctx.today) ?? { from: ctx.today, days: 7, label: 'ближайшая неделя' }
  const time = extractTimePreference(text)
  const teachers = ctx.teachers.filter((t) => t.booking_mode === 'hours')
  if (teachers.length === 0) {
    return { text: 'Подходящее время подберёт администратор — передал ему ваш запрос.', handoff: true }
  }
  const found: Slot[] = []
  for (const t of teachers) {
    try {
      const slots = await rpc<Slot[]>('receptionist_slots', {
        p_chat: chatId, p_service: serviceId, p_teacher: t.id, p_from: date.from, p_days: date.days,
      })
      found.push(...slots)
    } catch {
      // специалист не принимает эту услугу онлайн — пропускаем
    }
  }
  const fitting = filterSlotsByTime(found, time, ctx.timezone)
    .sort((a, b) => a.starts_at.localeCompare(b.starts_at))
    .slice(0, 6)
  if (fitting.length === 0) {
    return { text: `На ${date.label} свободного времени не нашёл — передал запрос администратору, он предложит варианты.`, handoff: true }
  }
  drafts.set(chatId, { timezone: ctx.timezone, serviceId, slots: fitting })
  const names = new Map(ctx.teachers.map((t) => [t.id, t.name]))
  return {
    text: 'Свободное время — выберите удобное:',
    buttons: fitting.map((s, i) => [
      { text: `${formatSlot(s, ctx.timezone)} — ${names.get(s.teacher_id) ?? 'специалист'}`.slice(0, 60), callback_data: `rs:${i}` },
    ]),
    handoff: false,
  }
}

function formatSlot(slot: Slot, timeZone: string): string {
  return new Intl.DateTimeFormat('ru-RU', {
    timeZone, weekday: 'short', day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit',
  }).format(new Date(slot.starts_at))
}

async function askModel(ctx: ReceptionistContext): Promise<{ content: string | null; usage: { model: string; in: number; out: number } } | null> {
  const body = buildReceptionistRequest(ctx)
  const controller = new AbortController()
  const timer = setTimeout(() => controller.abort(), 15_000)
  try {
    const response = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: { Authorization: `Bearer ${env.openaiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
      signal: controller.signal,
    })
    if (!response.ok) return null
    const json = (await response.json()) as {
      model?: string
      usage?: { prompt_tokens?: number; completion_tokens?: number }
      choices?: { message?: { content?: string | null } }[]
    }
    return {
      content: json.choices?.[0]?.message?.content ?? null,
      usage: { model: body.model, in: json.usage?.prompt_tokens ?? 0, out: json.usage?.completion_tokens ?? 0 },
    }
  } catch {
    return null
  } finally {
    clearTimeout(timer)
  }
}

let delivering = false
let lastRedact = 0

/**
 * Ответы сотрудников из «Чатов ИИ» — бот забирает их сам (0119 Р7). Прогоны
 * не накладываются; захват с арендой и счётчик попыток — в базе. Раз в сутки
 * — стирание текста старше 90 дней (обещано в согласии, Р8).
 */
export async function deliverStaffReplies(): Promise<void> {
  if (delivering) return
  delivering = true
  try {
    await deliverOnce()
    if (Date.now() - lastRedact > 24 * 3600 * 1000) {
      lastRedact = Date.now()
      await rpc<number>('receptionist_redact', {})
    }
  } finally {
    delivering = false
  }
}

let remindingUnanswered = false

/**
 * Напоминание стойке «родитель ждёт ответа 15 минут» (0122): отбор, одно
 * событие на ожидание и часы центра — в базе; доставка — общей очередью
 * событий через n8n. Свой таймер, не цикл доставки ответов сотрудников:
 * ошибка здесь не должна задерживать ответы родителям.
 */
export async function remindUnanswered(): Promise<void> {
  if (remindingUnanswered) return
  remindingUnanswered = true
  try {
    await rpc<number>('receptionist_unanswered', {})
  } finally {
    remindingUnanswered = false
  }
}

async function deliverOnce(): Promise<void> {
  const queue = await rpc<{ message_id: string; telegram_chat_id: number; text: string }[]>('receptionist_outbox_claim', {})
  for (const item of queue) {
    const sent = await sendMessage(item.telegram_chat_id, `Администратор: ${item.text}`)
    if (sent !== null) await rpc('receptionist_outbox_done', { p_message: item.message_id })
  }
}
