import { redirect } from 'next/navigation'
import { createClient } from '@/lib/supabase/server'
import { getMyRole } from '@/lib/session'
import { getCurrentCenter } from '@/lib/current-center'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { Input } from '@/components/ui/input'
import { Label } from '@/components/ui/label'
import { Select } from '@/components/ui/select'
import { CatalogForm } from '@/components/ui/catalog-form'
import { CatalogRow } from '@/components/ui/catalog-row'
import { EmptyState } from '@/components/ui/empty-state'
import { StatusBadge } from '@/components/ui/status-badge'
import { CatalogAction } from '@/components/ui/catalog-action'
import { cn } from '@/lib/utils'
import { centerTimeZone, isoDayInZone } from '@/lib/timezone'
import { ATTENDANCE_COLORS, attendanceStatusClasses } from '@/lib/attendance'
import {
  saveAttendanceStatus,
  archiveAttendanceStatus,
  restoreAttendanceStatus,
  setDefaultAttendanceStatus,
} from './actions'
import { PayToMarksForm } from './pay-to-marks-form'

export const metadata = { title: 'Статусы посещения — LogoCRM' }

type StatusRow = {
  id: string
  code: string
  name: string
  color: string
  deducts_lesson: boolean
  pays_teacher: boolean
  counts_absence: boolean
  grants_makeup: boolean
  fee_percent: number | null
  notify_parent: boolean
  is_default: boolean
  sort: number
  deleted_at: string | null
}

const FLAGS: { name: string; key: keyof StatusRow; label: string; hint: string }[] = [
  { name: 'deductsLesson', key: 'deducts_lesson', label: 'Списывает занятие', hint: 'с абонемента уходит одно занятие' },
  { name: 'paysTeacher', key: 'pays_teacher', label: 'Оплачивается специалисту', hint: 'специалисту начисляется зарплата за такое занятие' },
  { name: 'countsAbsence', key: 'counts_absence', label: 'Считается пропуском', hint: 'два подряд — родителю уходит сообщение' },
  { name: 'notifyParent', key: 'notify_parent', label: 'Уведомлять родителя', hint: 'сообщение после отметки — текст в «Уведомлениях»' },
  {
    name: 'grantsMakeup',
    key: 'grants_makeup',
    label: 'Даёт право на отработку',
    hint: 'только вместе со списанием — срок задаётся в «Отработках»',
  },
]

function StatusFields({ status, idSuffix }: { status?: StatusRow; idSuffix: string }) {
  return (
    <div className="grid gap-3 sm:grid-cols-6">
      <div className="space-y-1 sm:col-span-2">
        <Label htmlFor={`name-${idSuffix}`}>Название</Label>
        <Input id={`name-${idSuffix}`} name="name" defaultValue={status?.name ?? ''} placeholder="Пришёл" required />
      </div>
      <div className="space-y-1">
        <Label htmlFor={`code-${idSuffix}`}>Код</Label>
        <Input
          id={`code-${idSuffix}`}
          name="code"
          defaultValue={status?.code ?? ''}
          placeholder="present"
          pattern="[a-z][a-z0-9_]{1,31}"
          title="Латиница, цифры и подчёркивание"
          required
        />
      </div>
      <div className="space-y-1 sm:col-span-2">
        <Label htmlFor={`color-${idSuffix}`}>Цвет</Label>
        <Select id={`color-${idSuffix}`} name="color" defaultValue={status?.color ?? 'slate'}>
          {ATTENDANCE_COLORS.map((c) => (
            <option key={c.value} value={c.value}>
              {c.label}
            </option>
          ))}
        </Select>
      </div>
      <div className="space-y-1">
        <Label htmlFor={`sort-${idSuffix}`}>Порядок</Label>
        <Input id={`sort-${idSuffix}`} name="sort" type="number" defaultValue={status?.sort ?? 100} />
      </div>
      <div className="space-y-1 sm:col-span-2">
        <Label htmlFor={`fee-${idSuffix}`}>Штраф, % цены занятия</Label>
        <Input
          id={`fee-${idSuffix}`}
          name="feePercent"
          type="number"
          min={1}
          max={100}
          defaultValue={status?.fee_percent ?? ''}
          placeholder="без штрафа"
          aria-describedby={`fee-hint-${idSuffix}`}
        />
        <p id={`fee-hint-${idSuffix}`} className="text-xs text-muted-foreground">
          Только у статуса без списания: абонемент не трогается, доля цены занятия — в долг семьи.
        </p>
      </div>

      <div className="grid gap-2 sm:col-span-6 sm:grid-cols-2">
        {FLAGS.map((f) => (
          <label key={f.name} className="flex items-start gap-2 text-sm">
            <input type="checkbox" name={f.name} defaultChecked={status ? Boolean(status[f.key]) : f.name === 'deductsLesson' || f.name === 'paysTeacher'} className="mt-0.5" />
            <span>
              {f.label}
              <span className="block text-xs text-muted-foreground">{f.hint}</span>
            </span>
          </label>
        ))}
        {status ? null : (
          <label className="flex items-start gap-2 text-sm font-medium sm:col-span-2">
            <input type="checkbox" name="isDefault" defaultChecked={false} className="mt-0.5" />
            <span>
              По умолчанию
              <span className="block text-xs font-normal text-muted-foreground">
                его ставит «Все пришли»; в центре ровно один такой
              </span>
            </span>
          </label>
        )}
      </div>
    </div>
  )
}

export default async function AttendanceStatusesPage() {
  const supabase = await createClient()

  const { data: role } = await getMyRole()
  if (role !== 'owner' && role !== 'admin') redirect('/app')

  const [{ data: statuses }, { data: center }] = await Promise.all([
    supabase
      .from('attendance_statuses')
      .select('id, code, name, color, deducts_lesson, pays_teacher, counts_absence, notify_parent, grants_makeup, fee_percent, is_default, sort, deleted_at')
      .order('sort'),
    getCurrentCenter(),
  ])

  // Пересчёт прошлых отметок — по умолчанию с первого числа прошлого месяца:
  // зарплату за него ещё могут не утвердить, а дальше назад — уже вряд ли.
  const today = isoDayInZone(new Date(), centerTimeZone(center?.settings))
  const prevMonth = new Date(`${today.slice(0, 7)}-01T00:00:00Z`)
  prevMonth.setUTCMonth(prevMonth.getUTCMonth() - 1)
  const defaultFrom = prevMonth.toISOString().slice(0, 10)

  const allRows = (statuses ?? []) as StatusRow[]
  const rows = allRows.filter((s) => !s.deleted_at)
  const archived = allRows.filter((s) => s.deleted_at)

  return (
    <div className="space-y-6">
      <div>
        <h1 className="page-title">Статусы посещения</h1>
        <p className="text-sm text-muted-foreground">
          Кнопки в панели отметки — отсюда. Галочки решают, что происходит с абонементом, зарплатой и
          уведомлениями; уже поставленные отметки они не пересчитывают. Оплату специалисту можно применить к
          прошлым отметкам — в карточке статуса.
        </p>
      </div>

      <Card>
        <CardHeader>
          <CardTitle>Добавить статус</CardTitle>
        </CardHeader>
        <CardContent>
          <CatalogForm action={saveAttendanceStatus} label="Добавить">
            <StatusFields idSuffix="new" />
          </CatalogForm>
        </CardContent>
      </Card>

      <Card>
        <CardHeader>
          <CardTitle>Список</CardTitle>
          <CardDescription>Всего: {rows.length}</CardDescription>
        </CardHeader>
        <CardContent>
          <ul className="divide-y divide-border">
            {rows.map((status) => (
              <CatalogRow
                key={status.id}
                title={
                  <span className={cn('rounded px-2 py-0.5 text-sm font-medium', attendanceStatusClasses(status.color).badge)}>
                    {status.name}
                  </span>
                }
                badge={status.is_default ? <StatusBadge tone="primary">По умолчанию</StatusBadge> : null}
              >
                <div className="space-y-3">
                  <CatalogForm action={saveAttendanceStatus}>
                    <input type="hidden" name="id" value={status.id} />
                    <StatusFields status={status} idSuffix={status.id} />
                  </CatalogForm>
                  <PayToMarksForm statusId={status.id} defaultFrom={defaultFrom} paysTeacher={status.pays_teacher} />
                  <div className="flex flex-wrap items-center justify-between gap-2 border-t border-border pt-3">
                    {status.is_default ? (
                      <span />
                    ) : (
                      <CatalogAction id={status.id} action={setDefaultAttendanceStatus} label="Сделать по умолчанию" />
                    )}
                    <CatalogAction id={status.id} action={archiveAttendanceStatus} label="В архив" />
                  </div>
                </div>
              </CatalogRow>
            ))}
          </ul>
          {rows.length === 0 ? <EmptyState title="Статусов пока нет" description="Добавьте первый — форма выше." /> : null}
        </CardContent>
      </Card>

      {archived.length > 0 ? (
        <Card>
          <CardHeader>
            <CardTitle>В архиве</CardTitle>
            <CardDescription>
              Скрыты из панели отметки. История посещений и продаж продолжает показывать их название и цвет.
            </CardDescription>
          </CardHeader>
          <CardContent className="space-y-2">
            {archived.map((status) => (
              <div
                key={status.id}
                className="flex flex-wrap items-center justify-between gap-3 rounded-md border border-border p-3"
              >
                <div className="flex flex-wrap items-center gap-2">
                  <span className={cn('rounded px-2 py-0.5 text-xs font-medium', attendanceStatusClasses(status.color).badge)}>
                    {status.name}
                  </span>
                  <span className="text-xs text-muted-foreground">{status.code}</span>
                </div>
                <CatalogAction id={status.id} action={restoreAttendanceStatus} label="Восстановить" />
              </div>
            ))}
          </CardContent>
        </Card>
      ) : null}
    </div>
  )
}
