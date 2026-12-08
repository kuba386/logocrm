import { redirect } from 'next/navigation'
import { pickSavedFilterParams } from '@logocrm/core'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser, getMyRole } from '@/lib/session'
import { getCurrentCenter } from '@/lib/current-center'
import { Card, CardContent, CardDescription, CardHeader } from '@/components/ui/card'
import { PageHeader } from '@/components/ui/page-header'
import { PeriodNav } from '@/components/ui/period-nav'
import { DEFAULT_TIME_ZONE, centerTimeZone, addDays, isoDayInZone, startOfWeek, formatInTimeZone } from '@/lib/timezone'
import { CROWDED_LANES, WEEKDAY_LABELS, maxLanes } from '@/lib/schedule'
import { CreateLessonDialog } from './create-dialog'
import { WeekGrid, type DayColumn, type ScheduleView } from './week-grid'
import type { LessonView } from './lesson-panel'
import { ScheduleFilters } from './filters'
import { SavedFilters } from '../saved-filters/saved-filters'
import { loadSavedFilters } from '../saved-filters/load'

export const metadata = { title: 'Расписание — LogoCRM' }

/**
 * Одна страница на все роли: ветвление внутри.
 *
 * Три отдельных страницы под admin/teacher/parent неизбежно разъедутся —
 * правку сетки придётся вносить трижды, и на третий раз о ней забудут.
 */
export default async function SchedulePage({
  searchParams,
}: {
  searchParams: Promise<{ week?: string; teacher?: string; room?: string; view?: string }>
}) {
  const params = await searchParams
  const supabase = await createClient()

  const {
    data: { user },
  } = await getSessionUser()
  if (!user) redirect('/login')

  const { data: role } = await getMyRole()
  if (!role) redirect('/select-center')
  // Бухгалтеру lessons закрыты политикой (0031) — редирект вместо пустой сетки.
  if (role === 'finance') redirect('/app')

  const centerId = (user.app_metadata as { center_id?: string })?.center_id ?? null
  const canManage = role === 'owner' || role === 'admin'

  // Занятия недели — одним запросом на диапазон, с подтверждениями из бота
  // внутри (правило «список за период — один запрос»).
  const loadLessons = (from: string) =>
    supabase
      .from('lessons')
      .select(
        'id, starts_at, ends_at, status, notes, series_id, teacher_id, substitute_teacher_id, room_id, student_id, group_id, lesson_confirmations(lesson_id)',
      )
      .is('deleted_at', null)
      .gte('starts_at', `${from}T00:00:00Z`)
      .lt('starts_at', `${addDays(from, 7)}T00:00:00Z`)
      .order('starts_at')

  // Неделю без ?week= считаем по поясу по умолчанию, не дожидаясь центра:
  // все запросы страницы уходят одной волной, а не шестью по очереди.
  // Пояс центра отличается — перечитываем занятия (редко).
  const guessedWeek = startOfWeek(params.week ?? isoDayInZone(new Date(), DEFAULT_TIME_ZONE))

  const [
    { data: center },
    lessonsGuess,
    { data: teachers },
    { data: rooms },
    { data: services },
    { data: students },
    { data: groups },
    { data: myTeacherId },
    savedFilters,
  ] = await Promise.all([
    getCurrentCenter(),
    loadLessons(guessedWeek),
    supabase.from('teachers').select('id, full_name').is('deleted_at', null).eq('is_active', true).order('full_name'),
    supabase.from('rooms').select('id, name').is('deleted_at', null).eq('is_active', true).order('name'),
    supabase.from('services').select('id, name, duration_min, kind').is('deleted_at', null).eq('is_active', true).order('name'),
    // Ученики и группы нужны всем ролям — из них собирается заголовок
    // карточки. Раньше запрос шёл только для owner/admin, и специалист
    // видел «11:00 Занятие» без имени ребёнка. Границы держит RLS:
    // students_teacher_read_own отдаёт специалисту только его учеников,
    // students_parent_read_own — родителю только его детей.
    supabase.from('students').select('id, full_name').is('deleted_at', null).order('full_name'),
    supabase.from('groups').select('id, name').is('deleted_at', null).eq('is_active', true).order('name'),
    supabase.rpc('my_teacher_id'),
    loadSavedFilters(supabase, 'schedule'),
  ])

  const timeZone = centerTimeZone(center?.settings)
  const weekStart = startOfWeek(params.week ?? isoDayInZone(new Date(), timeZone))
  const { data: rows } = weekStart === guessedWeek ? lessonsGuess : await loadLessons(weekStart)

  const teacherNames = new Map((teachers ?? []).map((t) => [t.id, t.full_name]))
  const roomNames = new Map((rooms ?? []).map((r) => [r.id, r.name]))
  const studentNames = new Map((students ?? []).map((s) => [s.id, s.full_name]))
  const groupNames = new Map((groups ?? []).map((g) => [g.id, g.name]))

  const filtered = (rows ?? []).filter((row) => {
    if (params.teacher && row.teacher_id !== params.teacher && row.substitute_teacher_id !== params.teacher) {
      return false
    }
    // «Без кабинета» — отдельный пункт: такие занятия не должны исчезать.
    if (params.room === 'none') return row.room_id === null
    if (params.room && row.room_id !== params.room) return false
    return true
  })

  const lessons: LessonView[] = filtered.map((row) => {
    const effectiveTeacher = row.substitute_teacher_id ?? row.teacher_id
    const title = row.group_id
      ? (groupNames.get(row.group_id) ?? 'Группа')
      : (studentNames.get(row.student_id ?? '') ?? 'Занятие')

    return {
      id: row.id,
      day: isoDayInZone(row.starts_at, timeZone),
      startsAt: row.starts_at,
      endsAt: row.ends_at,
      status: row.status,
      title,
      teacherId: effectiveTeacher,
      teacherName:
        (teacherNames.get(effectiveTeacher) ?? '—') +
        (row.substitute_teacher_id ? ' (замена)' : ''),
      roomName: row.room_id ? (roomNames.get(row.room_id) ?? null) : null,
      seriesId: row.series_id,
      notes: row.notes,
      isMine: Boolean(myTeacherId) && effectiveTeacher === myTeacherId,
      confirmedCount: row.lesson_confirmations?.length ?? 0,
    }
  })

  const days: DayColumn[] = Array.from({ length: 7 }, (_, index) => {
    const day = addDays(weekStart, index)
    return {
      day,
      label: formatInTimeZone(`${day}T12:00:00Z`, timeZone, { day: 'numeric', month: 'short' }),
      weekdayLabel: WEEKDAY_LABELS[index]!,
      isToday: day === isoDayInZone(new Date(), timeZone),
    }
  })

  const teacherOptions = (teachers ?? []).map((t) => ({ id: t.id, fullName: t.full_name }))

  const todayIso = isoDayInZone(new Date(), timeZone)
  // Фильтр живёт в адресе и переживает смену недели: раньше стрелки сбрасывали
  // специалиста и кабинет. Неделя в сохранённый набор не входит (0094).
  const currentFilter = pickSavedFilterParams('schedule', params)
  // Вид на широком экране: явный ?view= или «день», если неделя тесная —
  // 4 и больше занятий разом делят колонку дня на нечитаемые полоски.
  const explicitView = params.view === 'day' || params.view === 'week' ? params.view : null
  const crowded = days.some((d) => maxLanes(lessons.filter((l) => l.day === d.day)) >= CROWDED_LANES)
  const view: ScheduleView = explicitView ?? (crowded ? 'day' : 'week')
  const scheduleHref = (week: string, v: ScheduleView | null = explicitView) =>
    `/app/schedule?${new URLSearchParams({ week, ...currentFilter, ...(v ? { view: v } : {}) }).toString()}`
  const weekHref = (week: string) => scheduleHref(week)
  const weekLabel =
    formatInTimeZone(`${weekStart}T12:00:00Z`, timeZone, { day: 'numeric', month: 'short' }) +
    ' – ' +
    formatInTimeZone(`${addDays(weekStart, 6)}T12:00:00Z`, timeZone, { day: 'numeric', month: 'short' })

  return (
    <div className="space-y-6">
      <PageHeader
        title="Расписание"
        description={
          canManage
            ? 'Накладки по специалисту и кабинету база не даст сохранить.'
            : 'Здесь только ваши занятия.'
        }
        actions={
          canManage ? (
            <CreateLessonDialog
              teachers={teacherOptions}
              rooms={(rooms ?? []).map((r) => ({ id: r.id, name: r.name }))}
              services={(services ?? []).map((s) => ({
                id: s.id,
                name: s.name,
                durationMin: s.duration_min,
                kind: s.kind,
              }))}
              students={(students ?? []).map((s) => ({ id: s.id, fullName: s.full_name }))}
              groups={(groups ?? []).map((g) => ({ id: g.id, name: g.name }))}
            />
          ) : null
        }
      />

      <div className="flex flex-wrap items-center justify-between gap-3">
        <PeriodNav
          label={weekLabel}
          prev={weekHref(addDays(weekStart, -7))}
          next={weekHref(addDays(weekStart, 7))}
          prevLabel="Предыдущая неделя"
          nextLabel="Следующая неделя"
          today={{
            href: weekHref(todayIso),
            label: 'Сегодня',
            current: todayIso >= weekStart && todayIso <= addDays(weekStart, 6),
          }}
        />

        <ScheduleFilters
          week={weekStart}
          teachers={teacherOptions}
          rooms={(rooms ?? []).map((r) => ({ id: r.id, name: r.name }))}
          selectedTeacher={params.teacher ?? ''}
          selectedRoom={params.room ?? ''}
          showTeacherFilter={canManage}
        />
      </div>

      <SavedFilters
        page="schedule"
        basePath="/app/schedule"
        current={currentFilter}
        keep={params.week ? { week: weekStart } : {}}
        data={savedFilters}
      />

      <Card>
        <CardHeader className="pb-3">
          <CardDescription>
            Занятий на неделе: {lessons.length}. Время — по часовому поясу центра.
          </CardDescription>
        </CardHeader>
        <CardContent className="px-3 sm:px-6">
          <WeekGrid
            view={view}
            viewHrefs={{ day: scheduleHref(weekStart, 'day'), week: scheduleHref(weekStart, 'week') }}
            days={days}
            lessons={lessons}
            timeZone={timeZone}
            canManage={canManage}
            teachers={teacherOptions}
          />
        </CardContent>
      </Card>
    </div>
  )
}
