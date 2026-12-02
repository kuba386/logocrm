import { cache } from 'react'
import { createClient } from '@/lib/supabase/server'

/**
 * Вход и роль — один запрос на рендер: cache() делит результат между
 * layout и страницей, как getCenterProfile. Без этого каждая страница
 * повторяла проверку входа и my_role после layout — лишние
 * последовательные походы в Supabase на каждую загрузку.
 *
 * Только для server components (layout/page). В server actions — прямые
 * вызовы: действие может сменить центр или роль, и рендер после него обязан
 * прочитать их заново.
 */
/** Пользователь сессии — то, что страницы берут из него: id и app_metadata. */
export type SessionUser = { id: string; app_metadata: Record<string, unknown> }

/**
 * getClaims(), а не getUser(): JWT проверяется локально по публичному ключу
 * проекта (ES256, JWKS кешируется), без похода на сервер авторизации на
 * каждую страницу. Цена: отозванная сессия (выход на другом устройстве,
 * удалённый аккаунт) живёт до истечения токена, по умолчанию до часа.
 * Доступ к данным это не открывает: роль и права проверяет база на каждом
 * запросе (getMyRole ниже, RLS), а center_id в токене — тот же, по которому
 * работает current_center() в базе. Форма ответа — как у getUser().
 */
export const getSessionUser = cache(async (): Promise<{ data: { user: SessionUser | null } }> => {
  const supabase = await createClient()
  const { data } = await supabase.auth.getClaims()
  const claims = data?.claims
  return {
    data: {
      user: claims?.sub ? { id: claims.sub, app_metadata: (claims.app_metadata ?? {}) as Record<string, unknown> } : null,
    },
  }
})

/** Роль из БД, а не из JWT: членство могли отозвать, пока токен жив. */
export const getMyRole = cache(async () => {
  const supabase = await createClient()
  return supabase.rpc('my_role')
})
