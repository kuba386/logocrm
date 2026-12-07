import { describe, expect, it } from 'vitest'
import { PLAN_MODULES, planHasModule } from './plan-modules'

// Те же входы, что pgTAP tests/0117_plan_modules.test.sql, блок 1.
const PLANS_WITH = (module: 'booking' | 'ai' | 'ai_admin') =>
  Object.entries(PLAN_MODULES)
    .filter(([, modules]) => modules.includes(module))
    .map(([plan]) => plan)
    .sort()

describe('PLAN_MODULES — зеркало plan_modules (0117)', () => {
  it('онлайн-запись — все тарифы, кроме «Базового»', () => {
    expect(PLANS_WITH('booking')).toEqual(['ai', 'center', 'pro', 'solo', 'studio', 'trial'])
  })

  it('ИИ — все тарифы, кроме «Базового»', () => {
    expect(PLANS_WITH('ai')).toEqual(['ai', 'center', 'pro', 'solo', 'studio', 'trial'])
  })

  it('ИИ-администратор — только AI и пробный (0119)', () => {
    expect(PLANS_WITH('ai_admin')).toEqual(['ai', 'trial'])
  })

  it('«Базовый» без продаваемых модулей, неизвестный тариф — тоже', () => {
    expect(planHasModule('base', 'booking')).toBe(false)
    expect(planHasModule('base', 'ai')).toBe(false)
    expect(planHasModule('nope', 'booking')).toBe(false)
  })
})
