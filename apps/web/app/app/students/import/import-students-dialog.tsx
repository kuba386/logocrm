'use client'

import { useState } from 'react'
import { chunkRows, IMPORT_MAX_ROWS, tableToImportRows, toCsv, type StudentImportRow } from '@logocrm/core'
import { Button } from '@/components/ui/button'
import { Dialog } from '@/components/ui/dialog'
import { Label } from '@/components/ui/label'
import { Select } from '@/components/ui/select'
import { FormError, FormNotice } from '@/components/ui/alert'
import { readImportTable } from '@/lib/import-file'
import { importStudents, type ImportRowResult, type ImportRowStatus } from './actions'

/**
 * Импорт учеников из Excel/CSV (этап 21, 0118). Поток — как в DataImport
 * Atomic CRM (MIT, см. THIRD_PARTY_NOTICES.md): файл → предпросмотр → загрузка
 * с прогрессом → отчёт. Чтение файла — здесь; права, дубли, родители, лимит
 * тарифа — только в SQL. Предпросмотр — весь файл одним вызовом, загрузка —
 * пачками по 50; отчёт — по ответам загрузки, не по предпросмотру.
 */

const STAGES = [
  { code: 'active', name: 'Занимается' },
  { code: 'trial', name: 'Пробное занятие' },
  { code: 'lead', name: 'Лид' },
] as const

const STATUS_TEXT: Record<ImportRowStatus, string> = {
  created: 'будет добавлен',
  duplicate: 'уже есть',
  archived_duplicate: 'в архиве',
  payer_conflict: 'номер у другого родителя',
  error: 'ошибка',
}

type Phase =
  | { kind: 'pick' }
  | { kind: 'preview'; rows: StudentImportRow[]; results: ImportRowResult[] }
  | { kind: 'loading'; done: number; total: number }
  | { kind: 'report'; results: ImportRowResult[]; failedBatch: string | null }

function countBy(results: ImportRowResult[], status: ImportRowStatus) {
  return results.filter((r) => r.status === status).length
}

export function ImportStudentsDialog() {
  const [open, setOpen] = useState(false)
  const [phase, setPhase] = useState<Phase>({ kind: 'pick' })
  const [stage, setStage] = useState<string>('active')
  const [error, setError] = useState<string | null>(null)
  const [pending, setPending] = useState(false)
  const [confirmed, setConfirmed] = useState<Record<number, true>>({})

  function reset() {
    setPhase({ kind: 'pick' })
    setError(null)
    setConfirmed({})
  }

  async function onFile(file: File | undefined) {
    if (!file) return
    setError(null)
    setPending(true)
    try {
      const { rows, missing } = tableToImportRows(await readImportTable(file))
      if (missing.length > 0) {
        setError('В файле нет обязательных колонок: «ФИО ребёнка», «Родитель», «Телефон родителя». Скачайте шаблон ниже.')
        return
      }
      if (rows.length === 0) {
        setError('В файле нет строк с учениками')
        return
      }
      if (rows.length > IMPORT_MAX_ROWS) {
        setError(`В файле ${rows.length} строк — за раз можно до ${IMPORT_MAX_ROWS}. Разделите файл на части.`)
        return
      }
      const res = await importStudents(rows, true, stage)
      if (!res.ok) {
        setError(res.message)
        return
      }
      setConfirmed({})
      setPhase({ kind: 'preview', rows, results: res.rows })
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Не удалось прочитать файл')
    } finally {
      setPending(false)
    }
  }

  async function onLoad(rows: StudentImportRow[], results: ImportRowResult[]) {
    const byRow = new Map(results.map((r) => [r.row_no, r]))
    // Загружаем то, что предпросмотр счёл новым, и подтверждённые конфликты.
    const toLoad = rows
      .filter((r) => {
        const st = byRow.get(r.row_no)?.status
        return st === 'created' || (st === 'payer_conflict' && confirmed[r.row_no])
      })
      .map((r) => (confirmed[r.row_no] ? { ...r, confirm_payer: true } : r))
    const skipped = results.filter((r) => !toLoad.some((t) => t.row_no === r.row_no))
    const batches = chunkRows(toLoad)
    const loaded: ImportRowResult[] = []
    setPhase({ kind: 'loading', done: 0, total: toLoad.length })
    for (const batch of batches) {
      const res = await importStudents(batch, false, stage)
      if (!res.ok) {
        setPhase({ kind: 'report', results: [...loaded, ...skipped], failedBatch: res.message })
        return
      }
      loaded.push(...res.rows)
      setPhase({ kind: 'loading', done: loaded.length, total: toLoad.length })
    }
    setPhase({ kind: 'report', results: [...loaded, ...skipped].sort((a, b) => a.row_no - b.row_no), failedBatch: null })
  }

  function downloadProblems(results: ImportRowResult[]) {
    const problems = results.filter((r) => r.status !== 'created')
    const csv = toCsv(
      ['Строка', 'Что не так'],
      problems.map((r) => [r.row_no, r.message ?? STATUS_TEXT[r.status]]),
    )
    const url = URL.createObjectURL(new Blob(['﻿' + csv], { type: 'text/csv;charset=utf-8' }))
    const a = document.createElement('a')
    a.href = url
    a.download = 'import-problems.csv'
    a.click()
    URL.revokeObjectURL(url)
  }

  return (
    <>
      <Button type="button" variant="outline" onClick={() => setOpen(true)}>
        Импорт
      </Button>
      <Dialog
        open={open}
        onClose={() => {
          if (phase.kind === 'loading') return
          setOpen(false)
          reset()
        }}
        title="Импорт учеников"
        description="Из Excel (.xlsx) или CSV. Сначала покажем, что получится, — потом загрузим."
      >
        {phase.kind === 'pick' ? (
          <div className="space-y-4">
            <div className="space-y-1">
              <Label htmlFor="import-stage">Этап воронки для загружаемых</Label>
              <Select id="import-stage" value={stage} onChange={(e) => setStage(e.target.value)}>
                {STAGES.map((s) => (
                  <option key={s.code} value={s.code}>
                    {s.name}
                  </option>
                ))}
              </Select>
              <p className="text-xs text-muted-foreground">Перенос базы не считается новыми заявками в воронке.</p>
            </div>
            <div className="space-y-1">
              <Label htmlFor="import-file">Файл</Label>
              <input
                id="import-file"
                type="file"
                accept=".xlsx,.csv"
                disabled={pending}
                onChange={(e) => onFile(e.target.files?.[0])}
                className="block w-full text-sm file:mr-3 file:rounded-md file:border file:border-border file:bg-background file:px-3 file:py-2"
              />
            </div>
            <p className="text-sm text-muted-foreground">
              Колонки: «ФИО ребёнка», «Родитель», «Телефон родителя» — обязательно; «Дата рождения», «Пол», «Кем
              приходится», «Заметка» — по желанию.{' '}
              <a href="/templates/students-import.csv" download className="font-medium text-primary underline-offset-4 hover:underline">
                Скачать шаблон
              </a>
            </p>
            {pending ? <FormNotice message="Читаем файл и проверяем строки…" /> : null}
            <FormError message={error ?? undefined} />
          </div>
        ) : null}

        {phase.kind === 'preview' ? (
          <div className="space-y-4">
            <ul className="space-y-1 text-sm">
              <li>Будут добавлены: {countBy(phase.results, 'created')}</li>
              <li>Уже есть или в архиве: {countBy(phase.results, 'duplicate') + countBy(phase.results, 'archived_duplicate')}</li>
              <li>Номер у другого родителя: {countBy(phase.results, 'payer_conflict')}</li>
              <li>С ошибками: {countBy(phase.results, 'error')}</li>
            </ul>
            {phase.results.some((r) => r.status !== 'created' || r.parent_cabinet) ? (
              <div className="max-h-72 space-y-2 overflow-y-auto rounded-md border border-border p-3 text-sm">
                {phase.results
                  .filter((r) => r.status !== 'created' || r.parent_cabinet)
                  .map((r) => (
                    <div key={r.row_no} className="space-y-1">
                      <p>
                        <span className="font-medium">Строка {r.row_no}:</span> {r.message ?? STATUS_TEXT[r.status]}
                        {r.parent_cabinet ? ' У родителя есть кабинет — ребёнок станет виден ему.' : ''}
                      </p>
                      {r.status === 'payer_conflict' ? (
                        <label className="flex items-center gap-2">
                          <input
                            type="checkbox"
                            className="size-4"
                            checked={Boolean(confirmed[r.row_no])}
                            onChange={(e) =>
                              setConfirmed((c) => {
                                const next = { ...c }
                                if (e.target.checked) next[r.row_no] = true
                                else delete next[r.row_no]
                                return next
                              })
                            }
                          />
                          Это тот же родитель — добавить ребёнка к «{r.existing_payer}»
                        </label>
                      ) : null}
                    </div>
                  ))}
              </div>
            ) : null}
            <div className="flex flex-wrap gap-2">
              <Button
                type="button"
                disabled={countBy(phase.results, 'created') + Object.keys(confirmed).length === 0}
                onClick={() => onLoad(phase.rows, phase.results)}
              >
                Загрузить: {countBy(phase.results, 'created') + Object.keys(confirmed).length}
              </Button>
              <Button type="button" variant="outline" onClick={reset}>
                Другой файл
              </Button>
            </div>
          </div>
        ) : null}

        {phase.kind === 'loading' ? (
          <p role="status" className="text-sm">
            Загружаем: {phase.done} из {phase.total}…
          </p>
        ) : null}

        {phase.kind === 'report' ? (
          <div className="space-y-3">
            <FormNotice message={`Добавлено учеников: ${countBy(phase.results, 'created')}.`} />
            {phase.failedBatch ? (
              <FormError message={`Часть файла не загружена: ${phase.failedBatch}. Загрузите файл ещё раз — уже добавленные строки покажутся как «уже есть».`} />
            ) : null}
            <div className="flex flex-wrap gap-2">
              {phase.results.some((r) => r.status !== 'created') ? (
                <Button type="button" variant="outline" onClick={() => downloadProblems(phase.results)}>
                  Скачать строки, которые не загрузились
                </Button>
              ) : null}
              <Button
                type="button"
                onClick={() => {
                  setOpen(false)
                  reset()
                }}
              >
                Готово
              </Button>
            </div>
          </div>
        ) : null}
      </Dialog>
    </>
  )
}
