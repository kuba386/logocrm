import Link from 'next/link'
import { redirect } from 'next/navigation'
import { formatKgPhone, whatsappNumber } from '@logocrm/core'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser, getMyRole } from '@/lib/session'
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card'
import { buttonVariants } from '@/components/ui/button'
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from '@/components/ui/table'
import { loadErrorMessage } from '@/lib/errors'
import { FormError } from '@/components/ui/alert'

export const metadata = { title: 'Плательщики — LogoCRM' }

export default async function PayersPage() {
  const supabase = await createClient()

  const {
    data: { user },
  } = await getSessionUser()
  if (!user) redirect('/login')

  // Стойка ведёт карточки семей (матрица прав: /app/payers — registrar В;
  // RLS payers — registrar write, 0028). Бухгалтеру payers закрыты целиком
  // (0031 Р7): payers_with_stats у него пуст — не пускаем, а не рисуем пустоту.
  const { data: role } = await getMyRole()
  if (role !== 'owner' && role !== 'admin' && role !== 'registrar') redirect('/app')

  const { data: payers, error: loadError } = await supabase
    .from('payers_with_stats')
    .select('*')
    .order('full_name')

  const rows = (payers ?? []).filter((row) => row.id !== null)

  return (
    <div className="space-y-6">
      <div>
        <h1 className="page-title">Плательщики</h1>
        <p className="text-sm text-muted-foreground">
          Родители и опекуны. На плательщике живут контакты, оплаты и долги — не на ребёнке.
        </p>
      </div>

      <Card>
        <CardHeader>
          <CardTitle>Список</CardTitle>
          {loadError ? null : <CardDescription>Всего: {rows.length}</CardDescription>}
        </CardHeader>
        <CardContent>
          {/* Отказ базы — не «плательщики появятся, когда добавите ученика». */}
          {loadError ? (
            <FormError message={loadErrorMessage(loadError, 'Не удалось загрузить плательщиков. Обновите страницу.')} />
          ) : rows.length === 0 ? (
            <p className="text-sm text-muted-foreground">
              Плательщики появятся, когда добавите первого ученика.
            </p>
          ) : (
            <Table>
              <TableHeader>
                <TableRow>
                  <TableHead>ФИО</TableHead>
                  <TableHead>Кем приходится</TableHead>
                  <TableHead>Телефон</TableHead>
                  <TableHead>Детей</TableHead>
                  <TableHead className="text-right">Связь</TableHead>
                </TableRow>
              </TableHeader>
              <TableBody>
                {rows.map((payer) => {
                  const wa = payer.phone ? whatsappNumber(payer.phone) : null
                  return (
                    <TableRow key={payer.id}>
                      <TableCell className="font-medium">
                        <Link href={`/app/payers/${payer.id}`} className="hover:underline">
                          {payer.full_name}
                        </Link>
                      </TableCell>
                      <TableCell className="text-muted-foreground">{payer.relation ?? '—'}</TableCell>
                      <TableCell>{formatKgPhone(payer.phone)}</TableCell>
                      <TableCell>{payer.children_count ?? 0}</TableCell>
                      <TableCell>
                        <div className="flex justify-end gap-2">
                          <a
                            href={`tel:${payer.phone}`}
                            className={buttonVariants({ variant: 'outline', size: 'sm' })}
                          >
                            Позвонить
                          </a>
                          {wa ? (
                            <a
                              href={`https://wa.me/${wa}`}
                              target="_blank"
                              rel="noreferrer"
                              className={buttonVariants({ variant: 'outline', size: 'sm' })}
                            >
                              WhatsApp
                            </a>
                          ) : null}
                        </div>
                      </TableCell>
                    </TableRow>
                  )
                })}
              </TableBody>
            </Table>
          )}
        </CardContent>
      </Card>
    </div>
  )
}
