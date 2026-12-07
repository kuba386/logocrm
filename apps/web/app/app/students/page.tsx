import { ImportStudentsDialog } from './import/import-students-dialog'
import { redirect } from 'next/navigation'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser, getMyRole } from '@/lib/session'
import { toAppError } from '@/lib/errors'
import { Card, CardContent } from '@/components/ui/card'
import { PageHeader } from '@/components/ui/page-header'
import { getCurrentCenter } from '@/lib/current-center'
import { centerTimeZone, isoDayInZone } from '@/lib/timezone'
import { AddStudentDialog } from './add-student-dialog'
import { StudentsTable, type StudentRowView } from './students-table'
import { getCenterProfile, hasClinic } from '@/lib/center-profile'

export const metadata = { title: 'Ученики — LogoCRM' }

export default async function StudentsPage() {
  const supabase = await createClient()

  const {
    data: { user },
  } = await getSessionUser()

  if (!user) redirect('/login')

  const { data: role } = await getMyRole()
  if (!role) redirect('/select-center')

  const isAdmin = role === 'owner' || role === 'admin'
  const isRegistrar = role === 'registrar'
  const isFinance = role === 'finance'
  // Стойка ведёт учеников и семьи так же, как администратор (матрица прав:
  // «Ученики» — registrar В С П У, контакты плательщика — В; RLS students и
  // payers — registrar write, 0028; create_student_with_payer — can_front_desk).
  // Раньше она шла веткой специалиста: без телефонов, без «Добавить ученика»
  // и с подписью «дети, закреплённые за вами».
  const frontDesk = isAdmin || isRegistrar
  const canSeeContacts = frontDesk || isFinance
  // Деньги в списке — тем, кто принимает оплату (can_payments): остаток,
  // долг, просрочка и аванс из student_balance, одним запросом на всех.
  const canSeeMoney = frontDesk || isFinance

  const [{ data: teachers }, { data: center }] = await Promise.all([
    supabase.from('teachers').select('id, full_name').is('deleted_at', null).eq('is_active', true).order('full_name'),
    getCurrentCenter(),
  ])
  const today = isoDayInZone(new Date(), centerTimeZone(center?.settings))

  const teacherOptions = (teachers ?? []).map((teacher) => ({
    id: teacher.id,
    fullName: teacher.full_name,
  }))
  const teacherNames = new Map(teacherOptions.map((teacher) => [teacher.id, teacher.fullName]))

  let students: StudentRowView[] = []

  if (frontDesk) {
    // Владелец, администратор и стойка читают таблицу с контактами плательщика.
    const { data } = await supabase
      .from('students')
      .select('id, full_name, birth_date, status, primary_teacher_id, payers(full_name, phone)')
      .is('deleted_at', null)
      .order('full_name')

    students = (data ?? []).map((row) => {
      const payer = row.payers as unknown as { full_name: string; phone: string } | null
      return {
        id: row.id,
        fullName: row.full_name,
        birthDate: row.birth_date,
        status: row.status,
        teacherId: row.primary_teacher_id,
        teacherName: row.primary_teacher_id ? (teacherNames.get(row.primary_teacher_id) ?? null) : null,
        payerName: payer?.full_name ?? null,
        payerPhone: payer?.phone ?? null,
      }
    })
  } else if (isFinance) {
    // Бухгалтер — students_brief/payers_brief: колонок с заметками там нет
    // физически, таблицы ему закрыты (0031).
    const [{ data: rows }, { data: payers }] = await Promise.all([
      supabase.rpc('students_brief').order('full_name'),
      supabase.rpc('payers_brief'),
    ])
    const payerById = new Map((payers ?? []).map((p) => [p.id, p]))

    students = (rows ?? []).map((row) => {
      const payer = row.payer_id ? payerById.get(row.payer_id) : undefined
      return {
        id: row.id,
        fullName: row.full_name,
        birthDate: row.birth_date,
        status: row.status,
        teacherId: row.primary_teacher_id,
        teacherName: row.primary_teacher_id ? (teacherNames.get(row.primary_teacher_id) ?? null) : null,
        payerName: payer?.full_name ?? null,
        payerPhone: payer?.phone ?? null,
      }
    })
  } else {
    // Специалист и родитель — только через витрину: колонки с телефоном там нет.
    const { data } = await supabase
      .from('students_teacher_view')
      .select('id, full_name, birth_date, status, primary_teacher_id, payer_full_name')
      .order('full_name')

    students = (data ?? [])
      .filter((row) => row.id !== null)
      .map((row) => ({
        id: row.id as string,
        fullName: row.full_name ?? '—',
        birthDate: row.birth_date,
        status: row.status ?? 'active',
        teacherId: row.primary_teacher_id,
        teacherName: row.primary_teacher_id ? (teacherNames.get(row.primary_teacher_id) ?? null) : null,
        payerName: row.payer_full_name,
        payerPhone: null,
      }))
  }

  // 0059 Р10: последнее заключение — только через RPC с ролью внутри.
  // diagnostics закрыта бухгалтеру и стойке, а специалисту — только свои:
  // embed отдал бы им пустой массив без ошибки, и фильтр в браузере считал
  // бы по неполным данным. Бухгалтеру не запрашиваем вовсе (0031 Р2).
  const conclusionByStudent = new Map<string, { code: string; name: string }>()
  let conclusionsError: string | null = null
  // 0104: без «Клиники» колонки заключений нет — как и вкладки в карточке.
  if (!isFinance && hasClinic(await getCenterProfile())) {
    const { data: conclusionRows, error } = await supabase.rpc('student_conclusions')
    if (error) {
      // Отказ RPC — не «ни у кого нет диагнозов»: показываем, а не прочерки.
      conclusionsError = toAppError(error, 'Не удалось загрузить заключения').message
    }
    for (const row of conclusionRows ?? []) {
      conclusionByStudent.set(row.student_id, { code: row.conclusion_code, name: row.conclusion_name })
    }
  }
  // Деньги по ребёнку считает база (student_balance), здесь только раскладка по строкам.
  const { data: balanceRows } = canSeeMoney
    ? await supabase
        .from('student_balance')
        .select('student_id, active_subscription_id, lessons_left, debt_tiyin, overdrawn_tiyin, subscription_overdue_tiyin, lesson_credit_tiyin')
    : { data: null }
  const balanceByStudent = new Map((balanceRows ?? []).map((b) => [b.student_id, b]))

  const studentsWithConclusions = students.map((s) => {
    const b = balanceByStudent.get(s.id)
    return {
      ...s,
      conclusionCode: conclusionByStudent.get(s.id)?.code ?? null,
      conclusionName: conclusionByStudent.get(s.id)?.name ?? null,
      money: canSeeMoney
        ? {
            hasActive: Boolean(b?.active_subscription_id),
            lessonsLeft: b?.lessons_left ?? null,
            debtTiyin: (b?.debt_tiyin ?? 0) + (b?.overdrawn_tiyin ?? 0),
            overdueTiyin: b?.subscription_overdue_tiyin ?? 0,
            creditTiyin: b?.lesson_credit_tiyin ?? 0,
          }
        : undefined,
    }
  })

  return (
    <div className="space-y-6">
      <PageHeader
        title="Ученики"
        description={`Всего: ${students.length}. ${
          frontDesk
            ? 'Контакты родителей — на карточке плательщика.'
            : isFinance
              ? 'ФИО, статус, специалист и плательщик — без заметок.'
              : 'Здесь дети, закреплённые за вами.'
        }`}
        actions={
          frontDesk ? (
            <div className="flex flex-wrap gap-2">
              <ImportStudentsDialog />
              <AddStudentDialog teachers={teacherOptions} />
            </div>
          ) : null
        }
      />

      <Card>
        <CardContent className="pt-6">
          {conclusionsError ? (
            <p role="alert" className="mb-3 text-sm text-destructive">
              {conclusionsError}
            </p>
          ) : null}
          <StudentsTable
            students={studentsWithConclusions}
            teachers={teacherOptions}
            canSeeContacts={canSeeContacts}
            today={today}
          />
        </CardContent>
      </Card>
    </div>
  )
}
