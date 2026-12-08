'use client'

import Link from 'next/link'
import { useEffect, useMemo, useState } from 'react'
import { onTablistKeyDown } from '@/lib/tablist-keys'
import { cn } from '@/lib/utils'
import { timeInZone } from '@/lib/timezone'
import {
  DAY_END_HOUR,
  DAY_START_HOUR,
  HOUR_HEIGHT,
  WEEK_CARD_MIN_WIDTH,
  blockGeometry,
  lessonStatusLabel,
  maxLanes,
  overlapLanes,
} from '@/lib/schedule'
import { EmptyState } from '@/components/ui/empty-state'
import { StatusBadge } from '@/components/ui/status-badge'
import { LessonPanel, type LessonView } from './lesson-panel'
import type { TeacherOption } from './create-dialog'

export type DayColumn = { day: string; label: string; weekdayLabel: string; isToday: boolean }
export type ScheduleView = 'day' | 'week'

const DESKTOP_QUERY = '(min-width: 640px)'

/**
 * Широкий экран: «Неделя» — сетка недели, «День» — колонки по специалистам
 * (вид выбирает страница: ?view= или «день», если неделя тесная). Телефон —
 * всегда список одного дня: семь колонок по 50px нечитаемы. Вид выбирается
 * после монтирования, а не CSS-ом: две разметки сразу дали бы в DOM каждое
 * занятие дважды.
 */
export function WeekGrid(props: {
  view: ScheduleView
  viewHrefs: Record<ScheduleView, string>
  days: DayColumn[]
  lessons: LessonView[]
  timeZone: string
  canManage: boolean
  teachers: TeacherOption[]
}) {
  const [selected, setSelected] = useState<LessonView | null>(null)
  const [desktop, setDesktop] = useState(true)

  useEffect(() => {
    const query = window.matchMedia(DESKTOP_QUERY)
    const update = () => setDesktop(query.matches)
    update()
    query.addEventListener('change', update)
    return () => query.removeEventListener('change', update)
  }, [])

  return (
    <>
      {desktop ? (
        <div className="space-y-4">
          <ViewSwitch view={props.view} hrefs={props.viewHrefs} />
          {props.view === 'day' ? (
            <DayColumns {...props} onSelect={setSelected} />
          ) : (
            <WeekColumns {...props} onSelect={setSelected} />
          )}
        </div>
      ) : (
        <DayList {...props} onSelect={setSelected} />
      )}

      <LessonPanel
        lesson={selected}
        timeZone={props.timeZone}
        canManage={props.canManage}
        teachers={props.teachers}
        onClose={() => setSelected(null)}
      />
    </>
  )
}

function lessonTone(status: string) {
  if (status === 'cancelled') return 'neutral' as const
  if (status === 'done') return 'success' as const
  return 'primary' as const
}

const HOURS: number[] = Array.from({ length: DAY_END_HOUR - DAY_START_HOUR }, (_, i) => DAY_START_HOUR + i)
const GRID_HEIGHT = (DAY_END_HOUR - DAY_START_HOUR) * HOUR_HEIGHT

function ViewSwitch({ view, hrefs }: { view: ScheduleView; hrefs: Record<ScheduleView, string> }) {
  const items: { key: ScheduleView; label: string }[] = [
    { key: 'day', label: 'День' },
    { key: 'week', label: 'Неделя' },
  ]
  return (
    <nav aria-label="Вид расписания" className="inline-flex rounded-md border border-border p-0.5">
      {items.map((item) => (
        <Link
          key={item.key}
          href={hrefs[item.key]}
          scroll={false}
          aria-current={view === item.key ? 'page' : undefined}
          className={cn(
            'rounded px-3 py-1.5 text-sm transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
            view === item.key ? 'bg-primary text-primary-foreground' : 'text-muted-foreground hover:bg-accent',
          )}
        >
          {item.label}
        </Link>
      ))}
    </nav>
  )
}

/** Шкала часов слева от сетки; отступ сверху — под шапку колонок. */
function HourAxis() {
  return (
    <div className="w-14 shrink-0 pt-8">
      {HOURS.map((hour) => (
        <div key={hour} className="relative text-xs text-muted-foreground" style={{ height: HOUR_HEIGHT }}>
          <span className="absolute -top-2 right-2 tabular-nums">{String(hour).padStart(2, '0')}:00</span>
        </div>
      ))}
    </div>
  )
}

/**
 * Колонка сетки: шапка и занятия по времени. Одновременные занятия делят
 * ширину дорожками (overlapLanes); minWidth не даёт им сжаться в «09:0…».
 */
function TimeColumn({
  header,
  highlight,
  lessons,
  timeZone,
  minWidth,
  showTeacher,
  onSelect,
}: {
  header: React.ReactNode
  highlight?: boolean
  lessons: LessonView[]
  timeZone: string
  minWidth: number
  showTeacher: boolean
  onSelect: (lesson: LessonView) => void
}) {
  const lanes = overlapLanes(lessons)
  return (
    <div className={cn('flex-1 border-l border-border', highlight && 'bg-secondary/25')} style={{ minWidth }}>
      <div
        className={cn(
          'h-8 truncate border-b border-border px-2 pt-1.5 text-xs',
          highlight ? 'font-semibold text-primary' : 'text-muted-foreground',
        )}
      >
        {header}
      </div>

      <div className="relative" style={{ height: GRID_HEIGHT }}>
        {HOURS.map((hour) => (
          <div key={hour}>
            <div className="absolute left-0 right-0 border-t border-border/70" style={{ top: (hour - DAY_START_HOUR) * HOUR_HEIGHT }} />
            <div
              className="absolute left-0 right-0 border-t border-dashed border-border/40"
              style={{ top: (hour - DAY_START_HOUR) * HOUR_HEIGHT + HOUR_HEIGHT / 2 }}
            />
          </div>
        ))}

        {lessons.map((lesson) => {
          const { top, height } = blockGeometry(lesson.startsAt, lesson.endsAt, timeZone)
          const { lane, lanes: laneCount } = lanes.get(lesson.id) ?? { lane: 0, lanes: 1 }
          const width = 100 / laneCount
          return (
            <button
              key={lesson.id}
              type="button"
              onClick={() => onSelect(lesson)}
              title={`${timeInZone(lesson.startsAt, timeZone)} ${lesson.title}, ${lesson.teacherName}`}
              className={cn(
                'absolute overflow-hidden rounded-md border-l-[3px] px-1.5 py-1 text-left text-xs shadow-sm transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring',
                lesson.status === 'cancelled'
                  ? 'border-l-status-neutral bg-muted text-muted-foreground line-through'
                  : lesson.status === 'done'
                    ? 'border-l-success bg-success-bg text-foreground'
                    : 'border-l-primary bg-card text-foreground hover:bg-accent',
              )}
              style={{
                top,
                height,
                left: `calc(${lane * width}% + 2px)`,
                width: `calc(${width}% - 4px)`,
              }}
            >
              <span className="block truncate font-medium">
                {timeInZone(lesson.startsAt, timeZone)} {lesson.title}
              </span>
              <span className="block truncate text-muted-foreground">
                {showTeacher ? lesson.teacherName : null}
                {showTeacher && lesson.roomName ? ', ' : null}
                {lesson.roomName}
              </span>
            </button>
          )
        })}
      </div>
    </div>
  )
}

/** Сетка шире экрана листается вбок; без tabIndex пустую не прокрутить с клавиатуры (axe). */
function ScrollRegion({ label, children }: { label: string; children: React.ReactNode }) {
  return (
    <div
      tabIndex={0}
      role="region"
      aria-label={label}
      className="overflow-x-auto rounded-sm focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring"
    >
      <div className="flex min-w-max">
        <HourAxis />
        {children}
      </div>
    </div>
  )
}

function WeekColumns({
  days,
  lessons,
  timeZone,
  onSelect,
}: {
  days: DayColumn[]
  lessons: LessonView[]
  timeZone: string
  onSelect: (lesson: LessonView) => void
}) {
  return (
    <ScrollRegion label="Сетка недели">
      {days.map((column) => {
        const dayLessons = lessons.filter((lesson) => lesson.day === column.day)
        // Тесный день шире: каждой дорожке — не меньше WEEK_CARD_MIN_WIDTH.
        const minWidth = Math.max(120, maxLanes(dayLessons) * WEEK_CARD_MIN_WIDTH)
        return (
          <TimeColumn
            key={column.day}
            header={`${column.weekdayLabel} ${column.label}`}
            highlight={column.isToday}
            lessons={dayLessons}
            timeZone={timeZone}
            minWidth={minWidth}
            showTeacher
            onSelect={onSelect}
          />
        )
      })}
    </ScrollRegion>
  )
}

/** День по умолчанию: сегодня, если оно в неделе, иначе первый день с занятиями. */
function useInitialDay(days: DayColumn[], lessons: LessonView[]) {
  return useMemo(
    () =>
      days.find((d) => d.isToday)?.day ??
      days.find((d) => lessons.some((l) => l.day === d.day))?.day ??
      days[0]?.day,
    [days, lessons],
  )
}

function DayTabs({
  days,
  lessons,
  day,
  onChange,
  className,
}: {
  days: DayColumn[]
  lessons: LessonView[]
  day: string | undefined
  onChange: (day: string) => void
  className?: string
}) {
  return (
    <div
      role="tablist"
      aria-label="День недели"
      className={cn('grid grid-cols-7 gap-1', className)}
      onKeyDown={(e) => onTablistKeyDown(e, days.map((c) => c.day), day ?? '', onChange)}
    >
      {days.map((column) => {
        const count = lessons.filter((l) => l.day === column.day && l.status !== 'cancelled').length
        const active = column.day === day
        return (
          <button
            key={column.day}
            type="button"
            role="tab"
            aria-selected={active}
            tabIndex={active ? 0 : -1}
            onClick={() => onChange(column.day)}
            className={cn(
              'flex flex-col items-center rounded-md py-1.5 text-xs transition-colors focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-1',
              active
                ? 'bg-primary text-primary-foreground'
                : column.isToday
                  ? 'bg-secondary text-secondary-foreground'
                  : 'text-muted-foreground hover:bg-accent',
            )}
          >
            <span>{column.weekdayLabel}</span>
            <span className="text-sm font-medium tabular-nums">{column.label.split(' ')[0]}</span>
            <span className={cn('mt-0.5 size-1.5 rounded-full', count > 0 ? (active ? 'bg-primary-foreground' : 'bg-primary') : 'bg-transparent')} />
          </button>
        )
      })}
    </div>
  )
}

/**
 * «День» на широком экране: специалисты по горизонтали, время по вертикали —
 * как журнал администратора. Колонки — только у тех, у кого в этот день есть
 * занятия; в карточке нет имени специалиста, оно в шапке колонки.
 */
function DayColumns({
  days,
  lessons,
  timeZone,
  onSelect,
}: {
  days: DayColumn[]
  lessons: LessonView[]
  timeZone: string
  onSelect: (lesson: LessonView) => void
}) {
  const initialDay = useInitialDay(days, lessons)
  const [day, setDay] = useState(initialDay)

  const dayLessons = lessons.filter((lesson) => lesson.day === day)
  const columns = new Map<string, { name: string; lessons: LessonView[] }>()
  for (const lesson of dayLessons) {
    const column = columns.get(lesson.teacherId) ?? { name: lesson.teacherName.replace(' (замена)', ''), lessons: [] }
    column.lessons.push(lesson)
    columns.set(lesson.teacherId, column)
  }
  const ordered = [...columns.entries()].sort((a, b) => a[1].name.localeCompare(b[1].name, 'ru'))

  return (
    <div className="space-y-4">
      <DayTabs days={days} lessons={lessons} day={day} onChange={setDay} className="max-w-xl" />
      {ordered.length === 0 ? (
        <EmptyState title="В этот день занятий нет" />
      ) : (
        <ScrollRegion label="Сетка дня по специалистам">
          {ordered.map(([teacherId, column]) => (
            <TimeColumn
              key={teacherId}
              header={<span title={column.name}>{column.name}</span>}
              lessons={column.lessons}
              timeZone={timeZone}
              minWidth={Math.max(170, maxLanes(column.lessons) * 150)}
              showTeacher={false}
              onSelect={onSelect}
            />
          ))}
        </ScrollRegion>
      )}
    </div>
  )
}

function DayList({
  days,
  lessons,
  timeZone,
  onSelect,
}: {
  days: DayColumn[]
  lessons: LessonView[]
  timeZone: string
  onSelect: (lesson: LessonView) => void
}) {
  const initialDay = useInitialDay(days, lessons)
  const [day, setDay] = useState(initialDay)

  const dayLessons = lessons
    .filter((lesson) => lesson.day === day)
    .sort((a, b) => a.startsAt.localeCompare(b.startsAt))

  return (
    <div className="space-y-4">
      <DayTabs days={days} lessons={lessons} day={day} onChange={setDay} />

      {dayLessons.length === 0 ? (
        <EmptyState title="В этот день занятий нет" />
      ) : (
        <ul className="divide-y divide-border rounded-lg border border-border bg-card">
          {dayLessons.map((lesson) => (
            <li key={lesson.id}>
              <button
                type="button"
                onClick={() => onSelect(lesson)}
                className="flex w-full items-start gap-3 px-4 py-3 text-left hover:bg-accent focus-visible:bg-accent focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-ring"
              >
                <span className="w-12 shrink-0 pt-0.5 text-sm font-medium tabular-nums">
                  {timeInZone(lesson.startsAt, timeZone)}
                </span>
                <span className="min-w-0 flex-1">
                  <span
                    className={cn(
                      'block truncate text-sm font-medium',
                      lesson.status === 'cancelled' && 'text-muted-foreground line-through',
                    )}
                  >
                    {lesson.title}
                  </span>
                  <span className="block truncate text-xs text-muted-foreground">
                    до {timeInZone(lesson.endsAt, timeZone)}, {lesson.teacherName}
                    {lesson.roomName ? `, ${lesson.roomName}` : ''}
                  </span>
                </span>
                <StatusBadge tone={lessonTone(lesson.status)}>{lessonStatusLabel(lesson.status)}</StatusBadge>
              </button>
            </li>
          ))}
        </ul>
      )}
    </div>
  )
}
