'use server'

import { revalidatePath } from 'next/cache'
import type { StudentImportRow } from '@logocrm/core'
import { createClient } from '@/lib/supabase/server'
import { toAppError } from '@/lib/errors'

export type ImportRowStatus = 'created' | 'duplicate' | 'archived_duplicate' | 'payer_conflict' | 'error'

export type ImportRowResult = {
  row_no: number
  status: ImportRowStatus
  payer: 'new' | 'existing' | null
  parent_cabinet: boolean
  existing_payer: string | null
  message: string | null
}

export type ImportResult = { ok: true; created: number; rows: ImportRowResult[] } | { ok: false; message: string }

/**
 * Предпросмотр (весь файл) и загрузка пачки — один RPC import_students (0118).
 * Строки файла не логируются: это персональные данные детей и родителей.
 */
export async function importStudents(rows: StudentImportRow[], dryRun: boolean, funnelStage: string): Promise<ImportResult> {
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('import_students', {
    p_rows: rows,
    p_dry_run: dryRun,
    p_funnel_stage: funnelStage,
  })
  if (error) return { ok: false, message: toAppError(error, 'Не удалось загрузить файл — повторите').message }
  const result = data as unknown as { created: number; rows: ImportRowResult[] }
  if (!dryRun && result.created > 0) revalidatePath('/app/students')
  return { ok: true, created: result.created, rows: result.rows }
}
