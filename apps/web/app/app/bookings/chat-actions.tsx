'use client'

import { useActionState } from 'react'
import { useFormStatus } from 'react-dom'
import { Button } from '@/components/ui/button'
import { Textarea } from '@/components/ui/textarea'
import { Label } from '@/components/ui/label'
import { FormError, FormNotice } from '@/components/ui/alert'
import { replyReceptionistChat, returnReceptionistChat, takeReceptionistChat, type QueueState } from './actions'

const initial: QueueState = {}

function Submit({ children, variant }: { children: React.ReactNode; variant?: 'default' | 'outline' }) {
  const { pending } = useFormStatus()
  return (
    <Button type="submit" size="sm" variant={variant} disabled={pending}>
      {children}
    </Button>
  )
}

/** «Взять разговор» / «Вернуть боту» и ответ сотрудника (0119). Ответ — только с сервера. */
export function ReceptionistChatActions({ chatId, state }: { chatId: string; state: 'active' | 'handed_off' }) {
  const [takeState, takeAction] = useActionState(takeReceptionistChat.bind(null, chatId), initial)
  const [returnState, returnAction] = useActionState(returnReceptionistChat.bind(null, chatId), initial)
  const [replyState, replyAction] = useActionState(replyReceptionistChat.bind(null, chatId), initial)
  return (
    <div className="space-y-3">
      <form action={replyAction} className="space-y-2">
        <Label htmlFor={`reply-${chatId}`}>Ответ родителю</Label>
        <Textarea id={`reply-${chatId}`} name="text" required maxLength={4000} rows={3} />
        <div className="flex flex-wrap items-center gap-2">
          <Submit>Отправить</Submit>
          <span className="text-xs text-muted-foreground">Ответ уйдёт от имени администратора, бот замолчит.</span>
        </div>
        <FormError message={replyState.message} />
        <FormNotice message={replyState.notice} />
      </form>
      <div className="flex flex-wrap gap-2">
        {state === 'active' ? (
          <form action={takeAction}>
            <Submit variant="outline">Взять разговор</Submit>
          </form>
        ) : (
          <form action={returnAction}>
            <Submit variant="outline">Вернуть ИИ-помощнику</Submit>
          </form>
        )}
      </div>
      <FormError message={takeState.message ?? returnState.message} />
      <FormNotice message={takeState.notice ?? returnState.notice} />
    </div>
  )
}
