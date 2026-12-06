import { cache } from 'react'
import { isCenterKind, type CenterKind } from '@logocrm/core'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser } from '@/lib/session'

export type ModuleSource = 'block' | 'grant' | 'plan' | 'none' | 'owner' | 'owner_off'

export type ModuleState = {
  code: string
  title: string
  /** Модуль даёт тариф (0117): booking, ai. Иначе — модуль типа центра. */
  sellable: boolean
  enabled: boolean
  source: ModuleSource
  /** Последний день действующего решения платформы (в поясе центра), из SQL. */
  until: string | null
  /** Самый дешёвый продаваемый тариф с этим модулем — для подсказки. */
  minPlanName: string | null
}

export type CenterProfile = {
  kind: CenterKind
  /**
   * Действующие модули центра: итог center_has_module из базы (0117) — с
   * тарифом и решениями платформы, а не строки center_modules.
   */
  modules: ReadonlySet<string>
  moduleStates: readonly ModuleState[]
}

/**
 * Тип и модули текущего центра (0104, ADR-013) — один запрос на рендер:
 * cache() делит результат между layout и страницами. Это косметика
 * видимости: запись в выключенный модуль запрещает база (a01_module_guard),
 * чтение специалистом и родителем — restrictive-политики.
 */
export const getCenterProfile = cache(async (): Promise<CenterProfile> => {
  const supabase = await createClient()
  const {
    data: { user },
  } = await getSessionUser()
  const centerId = (user?.app_metadata as { center_id?: string } | undefined)?.center_id ?? null
  if (!centerId) return { kind: 'speech', modules: new Set(), moduleStates: [] }

  const [{ data: center }, { data: states }] = await Promise.all([
    supabase.from('centers').select('kind').eq('id', centerId).maybeSingle(),
    // 0117 (А-3): модули — из SQL, тот же итог, что видят гарды базы: тариф,
    // тумблер владельца и решение платформы. Центр — current_center() из JWT.
    supabase.rpc('module_state'),
  ])

  const moduleStates: ModuleState[] = (states ?? []).map((row) => ({
    code: row.module_code,
    title: row.title,
    sellable: row.sellable,
    enabled: row.enabled,
    source: row.source as ModuleSource,
    until: row.until ?? null,
    minPlanName: row.min_plan_name ?? null,
  }))

  return {
    kind: isCenterKind(center?.kind) ? center.kind : 'speech',
    modules: new Set(moduleStates.filter((m) => m.enabled).map((m) => m.code)),
    moduleStates,
  }
})

export function hasClinic(profile: CenterProfile): boolean {
  return profile.modules.has('clinic')
}
