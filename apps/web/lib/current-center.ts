import { cache } from 'react'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser } from '@/lib/session'

/**
 * Строка текущего центра (имя, тариф, настройки) — один запрос на рендер:
 * layout и страница читали её каждая сама. Как getSessionUser — только для
 * server components; центр — из app_metadata сессии.
 */
export const getCurrentCenter = cache(async () => {
  const {
    data: { user },
  } = await getSessionUser()
  const centerId = (user?.app_metadata as { center_id?: string } | undefined)?.center_id ?? null
  if (!centerId) return { data: null }
  const supabase = await createClient()
  return supabase.from('centers').select('name, plan, settings').eq('id', centerId).maybeSingle()
})
