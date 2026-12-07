/**
 * Какие продаваемые модули даёт тариф — зеркало засева public.plan_modules
 * (0117, ai_admin — 0119). SQL — источник истины; это зеркало для лендинга и подсказок.
 * Меняешь засев миграцией — меняешь и здесь: тот же набор проверяют Vitest
 * (plan-modules.test.ts) и pgTAP (tests/0117_plan_modules.test.sql, блок 1).
 */
export const SELLABLE_MODULES = ['booking', 'ai', 'ai_admin'] as const
export type SellableModule = (typeof SELLABLE_MODULES)[number]

export const PLAN_MODULES: Readonly<Record<string, readonly SellableModule[]>> = {
  trial: ['booking', 'ai', 'ai_admin'],
  solo: ['booking', 'ai'],
  studio: ['booking', 'ai'],
  center: ['booking', 'ai'],
  base: [],
  pro: ['booking', 'ai'],
  ai: ['booking', 'ai', 'ai_admin'],
}

export function planHasModule(plan: string, module: SellableModule): boolean {
  return (PLAN_MODULES[plan] ?? []).includes(module)
}
