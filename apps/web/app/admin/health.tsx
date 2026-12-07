import { formatSom } from '@logocrm/core'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { StatusBadge, type StatusTone } from '@/components/ui/status-badge'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import { t } from '@/lib/messages'
import { DEFAULT_TIME_ZONE, formatInTimeZone } from '@/lib/timezone'
import type { Database } from '@logocrm/db'

type HealthRow = Database['public']['Functions']['platform_center_health']['Returns'][number]

const RISKS = ['no_date', 'expired', 'expiring', 'trial_ending', 'quiet', 'unused'] as const
type Risk = (typeof RISKS)[number]

const TONE: Record<Risk, StatusTone> = {
  no_date: 'danger',
  expired: 'danger',
  expiring: 'warning',
  trial_ending: 'warning',
  quiet: 'warning',
  unused: 'info',
}

function isRisk(code: string): code is Risk {
  return (RISKS as readonly string[]).includes(code)
}

/**
 * Здоровье центров (этап 23, 0120): строки, причины риска, порядок
 * «под угрозой первыми» и все цифры — из platform_center_health().
 * Экран только рисует.
 */
export function HealthCard({ rows, failed }: { rows: HealthRow[]; failed: boolean }) {
  const counts = new Map<Risk, number>()
  for (const r of rows) {
    for (const code of r.risk_reasons ?? []) {
      if (isRisk(code)) counts.set(code, (counts.get(code) ?? 0) + 1)
    }
  }

  return (
    <Card>
      <CardHeader>
        <CardTitle>{t('admin', 'healthTitle')}</CardTitle>
        <CardDescription>{t('admin', 'healthSubtitle')}</CardDescription>
      </CardHeader>
      <CardContent className="space-y-4">
        {failed ? (
          <p role="alert" className="rounded-md bg-destructive/10 px-3 py-2 text-sm text-destructive">
            {t('admin', 'loadFailed')}
          </p>
        ) : rows.length === 0 ? (
          <p className="text-sm text-muted-foreground">{t('admin', 'healthEmpty')}</p>
        ) : (
          <>
            {counts.size === 0 ? (
              <p className="text-sm text-muted-foreground">{t('admin', 'healthAllOk')}</p>
            ) : (
              <ul className="flex flex-wrap gap-2" aria-label={t('admin', 'colRisk')}>
                {RISKS.filter((code) => counts.has(code)).map((code) => (
                  <li key={code}>
                    <StatusBadge tone={TONE[code]}>
                      {t('admin', `risk_${code}`)}: {counts.get(code)}
                    </StatusBadge>
                  </li>
                ))}
              </ul>
            )}

            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>{t('admin', 'colCenter')}</TableHead>
                  <TableHead>{t('admin', 'colRisk')}</TableHead>
                  <TableHead>{t('admin', 'colActivity')}</TableHead>
                  <TableHead>{t('admin', 'colStaff')}</TableHead>
                  <TableHead>{t('admin', 'colParents')}</TableHead>
                  <TableHead className="text-right">{t('admin', 'colAi')}</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {rows.map((r) => (
                  <TableRow key={r.center_id}>
                    <TableCell>
                      <span className="font-medium">{r.name}</span>
                      <span className="block text-xs text-muted-foreground">
                        {r.plan_name}
                        {r.gifted ? ` · ${t('admin', 'giftedBadge')}` : ''}
                      </span>
                    </TableCell>
                    <TableCell>
                      {(r.risk_reasons ?? []).filter(isRisk).length === 0 ? (
                        <StatusBadge tone="success">{t('admin', 'risk_ok')}</StatusBadge>
                      ) : (
                        <div className="flex flex-col items-start gap-1">
                          {(r.risk_reasons ?? []).filter(isRisk).map((code) => (
                            <span key={code}>
                              <StatusBadge tone={TONE[code]}>{t('admin', `risk_${code}`)}</StatusBadge>
                              <span className="block text-xs text-muted-foreground">{t('admin', `riskHint_${code}`)}</span>
                            </span>
                          ))}
                        </div>
                      )}
                    </TableCell>
                    <TableCell className="text-sm">
                      <span className="whitespace-nowrap tabular-nums">
                        {t('admin', 'activityValue', {
                          lessons: r.lessons_done_7d,
                          marks: r.attendance_7d,
                          payments: r.payments_7d,
                        })}
                      </span>
                      <span className="block text-xs text-muted-foreground">
                        {r.last_activity_at
                          ? t('admin', 'activityLast', {
                              date: formatInTimeZone(r.last_activity_at, DEFAULT_TIME_ZONE, { day: 'numeric', month: 'short' }),
                            })
                          : t('admin', 'activityNone')}
                      </span>
                    </TableCell>
                    <TableCell className="text-sm">
                      <span className="whitespace-nowrap tabular-nums">
                        {t('admin', 'staffValue', { active: r.staff_active_7d, total: r.staff_total })}
                      </span>
                      <span className="block text-xs text-muted-foreground">
                        {t('admin', 'staffTg', { count: r.staff_telegram })}
                      </span>
                    </TableCell>
                    <TableCell className="text-sm">
                      <span className="whitespace-nowrap tabular-nums">
                        {t('admin', 'parentsValue', { web: r.parents_web, tg: r.parents_tg })}
                      </span>
                      <span className="block text-xs text-muted-foreground">
                        {t('admin', 'parentsOf', { total: r.payers_total })}
                      </span>
                    </TableCell>
                    <TableCell className="text-right text-sm tabular-nums">
                      {formatSom(r.ai_cost_tiyin_month)}
                      {r.receptionist_turns_month > 0 ? (
                        <span className="block text-xs text-muted-foreground">
                          {t('admin', 'aiTurns', { count: r.receptionist_turns_month })}
                        </span>
                      ) : null}
                    </TableCell>
                  </TableRow>
                ))}
              </TableBody>
            </Table>
          </>
        )}
      </CardContent>
    </Card>
  )
}
