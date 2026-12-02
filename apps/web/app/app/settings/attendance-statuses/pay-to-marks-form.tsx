'use client'

import { useActionState, useRef, useState } from 'react'
import { useFormStatus } from 'react-dom'
import { Button } from '@/components/ui/button'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { FormError, FormNotice } from '@/components/ui/alert'
import { applyStatusPayToMarks, type PayToMarksState } from './actions'

const initial: PayToMarksState = { message: '' }

function Submit({ label, variant, onPick }: { label: string; variant: 'default' | 'outline'; onPick: () => void }) {
  const { pending } = useFormStatus()
  return (
    <Button type="submit" size="sm" variant={variant} disabled={pending} onClick={onPick}>
      {pending ? 'Секунду…' : label}
    </Button>
  )
}

/**
 * 0112: перевести прошлые отметки статуса на текущую галочку «Оплачивается
 * специалисту». Сначала счёт без изменений, кнопка «Применить» — только
 * после него и только для той же даты.
 */
export function PayToMarksForm({ statusId, defaultFrom, paysTeacher }: { statusId: string; defaultFrom: string; paysTeacher: boolean }) {
  const [state, action] = useActionState(applyStatusPayToMarks, initial)
  const [from, setFrom] = useState(defaultFrom)
  const [previewedFrom, setPreviewedFrom] = useState<string | null>(null)
  // Режим — скрытым полем, а не name/value кнопки: submitter до server action
  // не доходил, и «Применить» молча считало ещё раз (прод, kadamlogo).
  const modeRef = useRef<HTMLInputElement>(null)
  const pick = (mode: 'preview' | 'apply') => () => {
    if (modeRef.current) modeRef.current.value = mode
    if (mode === 'preview') setPreviewedFrom(from)
  }
  const canApply = Boolean(state.preview) && previewedFrom === from

  return (
    <form
      action={action}
      className="space-y-2 rounded-md border border-border p-3"
    >
      <input type="hidden" name="id" value={statusId} />
      <input ref={modeRef} type="hidden" name="mode" defaultValue="preview" />
      <p className="text-sm font-medium">Прошлые отметки</p>
      <p className="text-xs text-muted-foreground">
        Сейчас у статуса {paysTeacher ? 'включена' : 'выключена'} оплата специалисту. Уже поставленные отметки
        помнят галочку на момент отметки — их можно привести к текущей с выбранной даты.
      </p>
      <div className="flex flex-wrap items-end gap-2">
        <div className="space-y-1">
          <Label htmlFor={`pay-from-${statusId}`}>С даты занятия</Label>
          <Input
            id={`pay-from-${statusId}`}
            name="from"
            type="date"
            value={from}
            onChange={(e) => setFrom(e.target.value)}
            required
            className="w-44"
          />
        </div>
        <Submit label="Посчитать" variant="outline" onPick={pick('preview')} />
        {canApply ? <Submit label="Применить" variant="default" onPick={pick('apply')} /> : null}
      </div>
      <FormError message={state.message || undefined} />
      <FormNotice message={state.notice} />
    </form>
  )
}
