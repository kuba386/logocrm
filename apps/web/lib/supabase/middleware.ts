import { createServerClient } from '@supabase/ssr'
import { NextResponse, type NextRequest } from 'next/server'
import type { Database } from '@logocrm/db'
import { supabaseEnv } from '@/lib/env'

// /api/health — для внешнего монитора без сессии (docs/OBSERVABILITY_SETUP.md):
// без этого он получал бы 307 на /login, и keyword-проверка «"ok":true»
// никогда бы не проходила. /book — публичная витрина записи (0057).
// Манифест, service worker и офлайн-страница — без входа: браузер берёт их сам,
// в том числе на экране входа, и редирект на /login сломал бы установку (PWA).
const PUBLIC_PATHS = [
  '/login',
  '/auth',
  '/error',
  '/invite',
  '/book',
  '/api/health',
  '/robots.txt',
  '/sitemap.xml',
  '/manifest.webmanifest',
  '/sw.js',
  '/offline.html',
]


/**
 * Обновляет сессию на каждом запросе и уводит неавторизованных на /login.
 * Между createServerClient и getClaims() не должно быть никакой логики —
 * иначе пользователь может «залипнуть» с протухшим токеном.
 */
export async function updateSession(request: NextRequest) {
  let supabaseResponse = NextResponse.next({ request })
  const { url, anonKey } = supabaseEnv()

  const supabase = createServerClient<Database>(url, anonKey, {
    cookies: {
      getAll() {
        return request.cookies.getAll()
      },
      setAll(cookiesToSet) {
        for (const { name, value } of cookiesToSet) {
          request.cookies.set(name, value)
        }
        supabaseResponse = NextResponse.next({ request })
        for (const { name, value, options } of cookiesToSet) {
          supabaseResponse.cookies.set(name, value, options)
        }
      },
    },
  })

  // getClaims(): JWT проверяется локально по публичному ключу проекта (ES256),
  // без похода на сервер авторизации; просроченный токен он обновляет по
  // refresh-токену и пишет cookies через setAll — как раньше getUser().
  // Отозванная сессия живёт до истечения токена; права проверяет база.
  const { data } = await supabase.auth.getClaims()
  const user = data?.claims ?? null

  const { pathname } = request.nextUrl
  // '/' — лендинг для гостей; только точное совпадение, иначе публичным стал бы весь сайт.
  const isPublic =
    pathname === '/' || PUBLIC_PATHS.some((path) => pathname === path || pathname.startsWith(`${path}/`))

  if (!user && !isPublic) {
    const loginUrl = request.nextUrl.clone()
    loginUrl.pathname = '/login'
    // Путь вместе с параметрами (?tab=cash) — иначе после входа вкладка терялась,
    // а параметры страницы оседали в адресе входа отдельными ключами.
    loginUrl.search = ''
    loginUrl.searchParams.set('next', `${pathname}${request.nextUrl.search}`)
    return NextResponse.redirect(loginUrl)
  }

  if (user && pathname === '/login') {
    const appUrl = request.nextUrl.clone()
    appUrl.pathname = '/app'
    appUrl.search = ''
    return NextResponse.redirect(appUrl)
  }

  return supabaseResponse
}
