import { createServer } from 'node:http'
import { env } from './env.ts'
import {
  HELP,
  handleArm,
  handleBalance,
  handleCash,
  handleConfirm,
  handleDebts,
  handlePick,
  handleStart,
  handleStop,
  handleStatus,
  handleText,
  handleToday,
  handleVoice,
} from './commands.ts'
import { answerCallback, sendMessage, setMyCommands, type Update } from './telegram.ts'
import { rpc, RpcError } from './supabase.ts'
import {
  ASK_PREFIX,
  deliverStaffReplies,
  remindUnanswered,
  handleAskStart,
  handleReceptionistCallback,
  handleReceptionistContact,
  handleReceptionistText,
} from './receptionist.ts'

/**
 * Вебхук Telegram. Никакой библиотеки: три команды, четыре вида кнопок и
 * текст заметки — лишняя зависимость в отдельно деплоимом сервисе — лишний
 * повод его чинить. Отступление от промта этапа, где предполагался grammY.
 */
async function handleUpdate(update: Update): Promise<void> {
  const message = update.message

  if (message?.voice) {
    try {
      await handleVoice(message.chat.id, message.voice.file_id, message.voice.duration)
    } catch (error) {
      // Текст из базы уже по-русски: «Активной записи нет — нажмите
      // «Записать резюме» на экране занятия».
      await sendMessage(
        message.chat.id,
        error instanceof RpcError ? error.message : 'Не получилось принять запись, попробуйте ещё раз',
      )
    }
    return
  }

  // Телефон по кнопке «Поделиться номером» — заявка ИИ-администратора (0119).
  if (message?.contact) {
    // Только свой номер кнопкой «Поделиться номером», не пересланная визитка.
    if (message.contact.user_id === undefined || message.contact.user_id !== message.from?.id) {
      await sendMessage(message.chat.id, 'Нужен ваш номер — нажмите кнопку «Поделиться номером» внизу экрана.')
      return
    }
    try {
      await handleReceptionistContact(message.chat.id, message.contact.phone_number)
    } catch (error) {
      await sendMessage(message.chat.id, error instanceof RpcError ? error.message : 'Не получилось, попробуйте позже')
    }
    return
  }

  // Кружок, аудиофайл или документ вместо голосового: ответить понятнее,
  // чем промолчать — специалист не поймёт, почему ничего не происходит.
  // Фото с подписью сюда же: подпись заметкой не становится (0071 Р14) —
  // и об этом сказано прямо, иначе в окне заметки ответ про микрофон
  // читается как поломка.
  if (
    message &&
    (message.audio ||
      message.video_note ||
      message.document ||
      message.video ||
      message.photo ||
      message.sticker)
  ) {
    await sendMessage(
      message.chat.id,
      'Нужно голосовое сообщение — то, что записывается кнопкой с микрофоном. ' +
        'Кружки и файлы я не расшифровываю.' +
        (message.caption ? ' Подпись к файлу заметкой не станет — пришлите её текстом.' : ''),
    )
    return
  }

  if (message?.text) {
    const chatId = message.chat.id
    const text = message.text.trim()

    try {
      if (!text.startsWith('/')) {
        // ИИ-администратор (0119) — только личный чат и если нет живой заметки
        // специалиста (это решает база); иначе заметка (0071) или подсказка.
        if (message.chat.type === undefined || message.chat.type === 'private') {
          if (await handleReceptionistText(chatId, text, message.message_id ?? null)) return
        }
        await handleText(chatId, text, message.reply_to_message?.message_id ?? null)
        return
      }
      const [command, argument] = text.split(/\s+/, 2)
      if (command === '/start' && argument?.startsWith(ASK_PREFIX)) {
        // Ссылка «Спросить в Telegram» с витрины центра (0119) — до привязки аккаунта.
        await handleAskStart(chatId, argument.slice(ASK_PREFIX.length))
      }
      else if (command === '/start') {
        const from = message.from
        const tgName =
          [from?.first_name, from?.last_name].filter(Boolean).join(' ') ||
          (from?.username ? `@${from.username}` : undefined)
        await handleStart(chatId, argument, tgName)
      }
      else if (command === '/stop') {
        // Сначала ИИ-разговор (0119, отзыв согласия), потом привязка аккаунта.
        const closed = await rpc<boolean>('receptionist_stop', { p_chat: chatId }).catch(() => false)
        if (closed) {
          // Одной командой — и ИИ-разговор, и привязка аккаунта, если она есть.
          await rpc('bot_unlink_telegram', { p_chat_id: chatId }).catch(() => null)
          await sendMessage(chatId, 'ИИ-помощник отключён, переписка закрыта. Сообщения бота в этом чате больше не придут.')
        } else await handleStop(chatId)
      }
      else if (command === '/today') await handleToday(chatId)
      else if (command === '/balance') await handleBalance(chatId)
      else if (command === '/debts' || command === '/cash') {
        // Личность в боте — это чат, а не автор сообщения: в группе список
        // должников увидели бы все её участники (0072 Р12). База отвергает
        // отрицательный chat_id сама; эта проверка — чтобы не дойти до неё.
        if (message.chat.type !== undefined && message.chat.type !== 'private') {
          await sendMessage(chatId, 'Долги и поступления показываются только в личной переписке с ботом.')
        } else if (command === '/debts') await handleDebts(chatId)
        else await handleCash(chatId)
      }
      else await sendMessage(chatId, HELP)
    } catch (error) {
      // Текст исключения из базы уже по-русски — показываем его, а не «500».
      await sendMessage(chatId, error instanceof RpcError ? error.message : 'Не получилось, попробуйте позже')
    }
    return
  }

  const callback = update.callback_query
  if (callback?.data && callback.message) {
    const { answer, failed } = await handleCallback(callback.message.chat.id, callback.data)
    // Telegram показывает не больше 200 знаков; отказ — модалкой, чтобы его
    // нельзя было не заметить и нажать ещё раз.
    await answerCallback(callback.id, answer.slice(0, 200), failed)
  }
}

/**
 * Префиксы callback_data: c — подтверждение прихода родителем (0035),
 * m/n — «Отметить»/«Заметка» под занятием, p — ребёнок на групповом
 * занятии, a — статус посещения (0071). Строки собирает SQL, здесь разбор.
 */
async function handleCallback(chatId: number, data: string): Promise<{ answer: string; failed: boolean }> {
  const [prefix, id] = data.split(':', 2)
  if (prefix === 'c') return { answer: await handleConfirm(chatId, data), failed: false }
  if (prefix === 'ry' || prefix === 'rs') {
    try {
      return { answer: (await handleReceptionistCallback(chatId, data)) ?? 'Не удалось разобрать кнопку', failed: false }
    } catch (error) {
      return { answer: error instanceof RpcError ? error.message : 'Не получилось, попробуйте позже', failed: true }
    }
  }
  if (!id) return { answer: 'Не удалось разобрать кнопку', failed: true }

  try {
    if (prefix === 'm') return { answer: await handleArm(chatId, 'attendance', id), failed: false }
    if (prefix === 'n') return { answer: await handleArm(chatId, 'note', id), failed: false }
    if (prefix === 'p') return { answer: await handlePick(chatId, id), failed: false }
    if (prefix === 'a') return { answer: await handleStatus(chatId, id), failed: false }
    return { answer: 'Не удалось разобрать кнопку', failed: true }
  } catch (error) {
    return {
      answer: error instanceof RpcError ? error.message : 'Не получилось, попробуйте позже',
      failed: true,
    }
  }
}

const server = createServer((request, response) => {
  if (request.method !== 'POST') {
    response.writeHead(405).end()
    return
  }

  // Открытый URL вебхука без этой проверки — чтение чужой семьи подбором
  // chat_id: функции бота доверяют chat_id из апдейта.
  if (request.headers['x-telegram-bot-api-secret-token'] !== env.webhookSecret) {
    response.writeHead(401).end()
    return
  }

  const chunks: Buffer[] = []
  request.on('data', (chunk: Buffer) => chunks.push(chunk))
  request.on('end', () => {
    // Telegram повторяет апдейт, если не ответить за секунды: отвечаем
    // сразу, обработку доигрываем в фоне. Повторы безопасны — гашение кода
    // атомарно, подтверждение идемпотентно (0033), контекст действия
    // сериализован по чату advisory lock'ом (0071 Р5).
    response.writeHead(200).end()

    let update: Update
    try {
      update = JSON.parse(Buffer.concat(chunks).toString('utf8')) as Update
    } catch {
      return
    }

    void handleUpdate(update).catch((error: unknown) => {
      console.error('Апдейт не обработан', error)
    })
  })
})

server.listen(env.port, () => {
  console.log(`tg-bot слушает :${env.port}`)
})

// Ответы сотрудников из «Чатов ИИ» (0119 Р7): бот сам забирает очередь раз в
// 10 секунд — chat_id не попадает в events и n8n.
setInterval(() => {
  void deliverStaffReplies().catch((error: unknown) => {
    console.error('Ответы сотрудников не доставлены', error)
  })
}, 10_000)

// «Родитель ждёт ответа 15 минут» (0122): раз в минуту — точнее порога
// с запасом, а лишний прогон безвреден (одно событие на ожидание в базе).
setInterval(() => {
  void remindUnanswered().catch((error: unknown) => {
    console.error('Напоминания о чатах без ответа не отправлены', error)
  })
}, 60_000)

// Меню команд — вызов при каждом старте (перезапуски Railway обычны, вызов
// идемпотентен). Только то, что реально печатают текстом — /start сюда же:
// новый специалист жмёт его из меню, а не гадает, с чего начать. /debts и
// /cash видны всем: список команд общий на бота, отказ по роли даёт база.
void setMyCommands([
  { command: 'start', description: 'Подключиться к центру' },
  { command: 'today', description: 'Занятия на сегодня' },
  { command: 'balance', description: 'Остаток по детям' },
  { command: 'debts', description: 'Долги по центру' },
  { command: 'cash', description: 'Поступления за сегодня' },
  { command: 'stop', description: 'Отключить сообщения в этом чате' },
]).catch((error: unknown) => {
  console.error('Не удалось задать список команд', error)
})
