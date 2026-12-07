import Link from 'next/link'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { StatusBadge, type StatusTone } from '@/components/ui/status-badge'
import { t } from '@/lib/messages'
import { formatInTimeZone } from '@/lib/timezone'

const REASONS = ['absences', 'gone_quiet', 'not_renewed'] as const
type Reason = (typeof REASONS)[number]

const TONE: Record<Reason, StatusTone> = {
  absences: 'danger',
  gone_quiet: 'warning',
  not_renewed: 'warning',
}

type RiskRow = { studentId: string; name: string; reasons: Reason[]; lastVisitAt: string | null }

function isReason(v: unknown): v is Reason {
  return typeof v === 'string' && (REASONS as readonly string[]).includes(v)
}

/** Разбор ответа students_at_risk (0121): итоги и строки считает база. */
function parseRisk(json: unknown): { total: number; top: RiskRow[] } {
  const obj = (json ?? {}) as Record<string, unknown>
  const top = Array.isArray(obj.top) ? obj.top : []
  return {
    total: typeof obj.total === 'number' ? obj.total : 0,
    top: top.flatMap((raw) => {
      const r = (raw ?? {}) as Record<string, unknown>
      if (typeof r.student_id !== 'string' || typeof r.name !== 'string') return []
      return [
        {
          studentId: r.student_id,
          name: r.name,
          reasons: Array.isArray(r.reasons) ? r.reasons.filter(isReason) : [],
          lastVisitAt: typeof r.last_visit_at === 'string' ? r.last_visit_at : null,
        },
      ]
    }),
  }
}

/**
 * «Могут уйти» (этап 24, 0121) — сигнал как deal rotting у Pipedrive:
 * причина и следующий шаг. Правила и порядок — в SQL, экран только рисует.
 * Только стойке (owner/admin/registrar): finance дат занятий не видит.
 * Данные приходят из общей волны запросов дашборда.
 */
export function RiskCard({ data, failed, timeZone }: { data: unknown; failed: boolean; timeZone: string }) {
  const { total, top } = parseRisk(data)
  const error = failed

  return (
    <Card>
      <CardHeader>
        <CardTitle className="text-base">
          {t('dashboard', 'riskTitle')}
          {!error && total > 0 ? <span className="ml-2 text-muted-foreground tabular-nums">{total}</span> : null}
        </CardTitle>
        <CardDescription>{t('dashboard', 'riskHint')}</CardDescription>
      </CardHeader>
      <CardContent className="space-y-3 text-sm">
        {error ? (
          <p role="alert" className="text-destructive">
            {t('dashboard', 'riskFailed')}
          </p>
        ) : total === 0 ? (
          <p className="text-muted-foreground">{t('dashboard', 'riskNone')}</p>
        ) : (
          <ul className="space-y-3">
            {top.map((row) => (
              <li key={row.studentId} className="space-y-1">
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <Link href={`/app/students/${row.studentId}`} className="font-medium hover:underline">
                    {row.name}
                  </Link>
                  <span className="text-xs text-muted-foreground">
                    {row.lastVisitAt
                      ? t('dashboard', 'riskLastVisit', {
                          date: formatInTimeZone(row.lastVisitAt, timeZone, { day: 'numeric', month: 'short' }),
                        })
                      : t('dashboard', 'riskNoVisit')}
                  </span>
                </div>
                <div className="flex flex-wrap gap-1">
                  {row.reasons.map((code) => (
                    <StatusBadge key={code} tone={TONE[code]}>
                      {t('dashboard', `risk_${code}`)}
                    </StatusBadge>
                  ))}
                </div>
                {row.reasons[0] ? (
                  <p className="text-xs text-muted-foreground">{t('dashboard', `riskStep_${row.reasons[0]}`)}</p>
                ) : null}
              </li>
            ))}
          </ul>
        )}
        {!error && total > top.length ? (
          <p className="text-xs text-muted-foreground">{t('dashboard', 'riskMore', { count: total - top.length })}</p>
        ) : null}
      </CardContent>
    </Card>
  )
}
