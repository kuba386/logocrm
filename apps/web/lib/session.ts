import { cache } from 'react'
import { createClient } from '@/lib/supabase/server'

/**
 * Вход и роль — один запрос на рендер: cache() делит результат между
 * layout и страницей, как getCenterProfile. Без этого каждая страница
 * повторяла getUser и my_role после layout — два лишних последовательных
 * похода в Supabase на каждую загрузку.
 *
 * Только для server components (layout/page). В server actions — прямые
 * вызовы: действие может сменить центр или роль, и рендер после него обязан
 * прочитать их заново.
 */
export const getSessionUser = cache(async () => {
  const supabase = await createClient()
  return supabase.auth.getUser()
})

/** Роль из БД, а не из JWT: членство могли отозвать, пока токен жив. */
export const getMyRole = cache(async () => {
  const supabase = await createClient()
  return supabase.rpc('my_role')
})
