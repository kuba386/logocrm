'use client'

import { usePathname } from 'next/navigation'
import { useEffect } from 'react'
import { DARK_QUERY, inDarkScope } from '@/lib/theme'

/**
 * Держит класс `dark` на <html> после первого кадра: переход между лендингом
 * и приложением без перезагрузки и смена темы системы на лету. Первый кадр
 * ставит THEME_INIT_SCRIPT в <head>.
 */
export function ThemeSync() {
  const pathname = usePathname()
  useEffect(() => {
    const media = window.matchMedia(DARK_QUERY)
    const apply = () => document.documentElement.classList.toggle('dark', inDarkScope(pathname) && media.matches)
    apply()
    media.addEventListener('change', apply)
    return () => media.removeEventListener('change', apply)
  }, [pathname])
  return null
}
