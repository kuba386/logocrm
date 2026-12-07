/**
 * Тёмная тема — по настройке системы, только внутри приложения (/app, /admin).
 * Лендинг и публичные страницы нарисованы фиксированными цветами и остаются
 * светлыми. Одно правило на два места: скрипт в <head> (первый кадр без
 * вспышки) и ThemeSync (переходы без перезагрузки и смена темы системы).
 */
export const DARK_SCOPES = ['/app', '/admin'] as const

export function inDarkScope(pathname: string): boolean {
  return DARK_SCOPES.some((p) => pathname === p || pathname.startsWith(`${p}/`))
}

export const DARK_QUERY = '(prefers-color-scheme: dark)'

/** Тот же inDarkScope, строкой: исполняется до гидрации, импортов нет. */
export const THEME_INIT_SCRIPT = `(function(){try{var s=${JSON.stringify(DARK_SCOPES)};var p=location.pathname;var on=s.some(function(x){return p===x||p.indexOf(x+'/')===0});document.documentElement.classList.toggle('dark',on&&window.matchMedia(${JSON.stringify(DARK_QUERY)}).matches)}catch(e){}})()`
