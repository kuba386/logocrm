'use client'

import Link from 'next/link'
import { useState } from 'react'
import s from './landing.module.css'

export type Period = 1 | 6 | 12

export type LandingPlan = {
  code: string
  name: string
  tagline: string
  popular?: boolean
  /** Цена в месяц и итог за срок — уже посчитаны на сервере зеркалом скидки (packages/core). */
  prices: Record<Period, { perMonth: string; total: string; discount: number }>
  bonus: Record<Period, string>
  limits: string[]
  items: string[]
}

const PERIODS: { months: Period; label: string; badge?: string }[] = [
  { months: 1, label: 'На месяц' },
  { months: 6, label: 'На 6 месяцев', badge: '−10%' },
  { months: 12, label: 'На 1 год', badge: '−25%' },
]

export function LandingPlans({ plans, contactHref }: { plans: LandingPlan[]; contactHref: string }) {
  const [period, setPeriod] = useState<Period>(12)

  return (
    <>
      <div className={s.periods} role="radiogroup" aria-label="Срок оплаты">
        {PERIODS.map((p) => (
          <button
            key={p.months}
            type="button"
            role="radio"
            aria-checked={period === p.months}
            className={period === p.months ? s.periodActive : s.period}
            onClick={() => setPeriod(p.months)}
          >
            {p.label}
            {p.badge ? <span className={s.periodBadge}>{p.badge}</span> : null}
          </button>
        ))}
      </div>

      <div className={s.plans}>
        {plans.map((plan) => {
          const price = plan.prices[period]
          return (
            <div key={plan.code} className={plan.popular ? s.planPopular : s.plan}>
              {plan.popular ? <span className={s.planFlag}>Популярно</span> : null}
              <h3 className={s.planName}>{plan.name}</h3>
              <p className={s.planTagline}>{plan.tagline}</p>
              <p className={s.planPrice}>
                {price.perMonth}
                <span className={s.planCurrency}> сом в месяц</span>
              </p>
              <p className={s.planNote}>
                {period === 1 ? 'Оплата помесячно' : `${price.total} сом за ${period === 6 ? '6 месяцев' : 'год'}`}
                {price.discount > 0 ? <span className={s.planSave}> −{price.discount}%</span> : null}
              </p>
              <p className={s.planBonus}>{plan.bonus[period]}</p>
              <ul className={s.planLimits}>
                {plan.limits.map((limit) => (
                  <li key={limit}>{limit}</li>
                ))}
              </ul>
              <ul className={s.ruledList}>
                {plan.items.map((item) => (
                  <li key={item}>{item}</li>
                ))}
              </ul>
              <Link href="/login?mode=signup" className={plan.popular ? s.planButton : s.planButtonGhost}>
                Попробовать бесплатно
              </Link>
            </div>
          )
        })}

        <div className={s.plan}>
          <h3 className={s.planName}>Сеть</h3>
          <p className={s.planTagline}>Для сетей и больших центров</p>
          <p className={s.planPriceText}>По запросу</p>
          <p className={s.planNote}>Считаем под размер сети</p>
          <p className={s.planBonus}>Переезд всей сети — вместе с нами</p>
          <ul className={s.planLimits}>
            <li>Больше 300 учеников</li>
          </ul>
          <ul className={s.ruledList}>
            <li>Всё из тарифа AI</li>
            <li>Свои лимиты на учеников и ИИ</li>
            <li>Все филиалы в одном аккаунте</li>
            <li>Отдельные условия оплаты</li>
          </ul>
          <a href={contactHref} className={s.planButtonGhost} target="_blank" rel="noopener noreferrer">
            Обсудить в WhatsApp
          </a>
        </div>
      </div>
    </>
  )
}
