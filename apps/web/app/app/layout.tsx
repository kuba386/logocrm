import Link from 'next/link'
import { redirect } from 'next/navigation'
import { createClient } from '@/lib/supabase/server'
import { getSessionUser, getMyRole } from '@/lib/session'
import { getCurrentCenter } from '@/lib/current-center'
import { signOut } from '@/app/login/actions'
import { Button, buttonVariants } from '@/components/ui/button'
import { canPayments, isFinance, isFrontDesk, roleLabel } from '@/lib/roles'
import { noCenterRedirectPath } from '@/lib/access'
import { cn } from '@/lib/utils'
import { MobileNav } from '@/app/app/mobile-nav'
import { InstallApp } from '@/components/pwa/install-app'
import { SidebarNav, type NavGroup } from '@/app/app/sidebar-nav'
import { BottomTabs } from '@/app/app/bottom-tabs'
import { PlanBanner } from '@/app/app/plan-banner'
import { GlobalSearch } from '@/app/app/global-search'
import { parseCenterLimits } from '@/lib/plan'
import { centerTimeZone } from '@/lib/timezone'
import { getCenterProfile } from '@/lib/center-profile'
import { CenterTermsProvider } from '@/components/center/terms-provider'

/**
 * Оболочка приложения. Server component: здесь и только здесь решается,
 * есть ли у пользователя активный центр и какая у него роль.
 */
export default async function AppLayout({ children }: { children: React.ReactNode }) {
  const supabase = await createClient()

  const {
    data: { user },
  } = await getSessionUser()

  if (!user) {
    redirect('/login')
  }

  const centerId = (user.app_metadata as { center_id?: string })?.center_id ?? null

  // Всё, что нужно каркасу, — одной волной, а не тремя по очереди. Запросы,
  // которые нужны не каждой роли (тариф, счётчики заявок), уходят сразу и
  // отбрасываются ниже по роли: ответ без прав — пустой, лишний запрос
  // дешевле лишнего последовательного круга. Без центра — только то, что
  // решает, куда уводить.
  // Администратор платформы — роль вне memberships (0049): у него может не
  // быть ни одного центра, тогда его место — /admin, а не «создайте центр».
  // Роль читаем из БД, а не из JWT: членство могли отозвать, пока токен жив.
  const none = Promise.resolve({ data: null, count: null })
  const [
    { data: isPlatformAdmin },
    { data: role },
    { data: center },
    { count: centersCount },
    { data: limitsJson },
    profile,
    { count: newRequests },
    { count: waiting },
  ] = await Promise.all([
    supabase.rpc('is_platform_admin'),
    centerId ? getMyRole() : Promise.resolve({ data: null }),
    getCurrentCenter(),
    // Только свои членства: владельцу по RLS видны и чужие строки его центра,
    // из-за чего счётчик показывал «Сменить центр» при единственном центре.
    centerId
      ? supabase.from('memberships').select('center_id', { count: 'exact', head: true }).eq('user_id', user.id)
      : none,
    // Баннер тарифа — только тем, кто может оплатить: center_limits() закрыт
    // для parent, а специалисту «оплатите» читать не нужно (0050 Р9).
    centerId ? supabase.rpc('center_limits') : none,
    // Тип центра и модули (0104) — слова интерфейса и видимость клиники.
    getCenterProfile(),
    // Счётчик «Заявки» (0109): новые заявки и ждущие в листе ожидания.
    centerId ? supabase.from('booking_requests').select('id', { count: 'exact', head: true }).eq('status', 'new') : none,
    centerId ? supabase.from('waitlist_entries').select('id', { count: 'exact', head: true }).eq('status', 'waiting') : none,
  ])

  if (!centerId) {
    const { data: memberships } = await supabase.from('memberships').select('center_id').limit(1)
    redirect(
      memberships && memberships.length > 0
        ? '/select-center'
        : isPlatformAdmin
          ? '/admin'
          : await noCenterRedirectPath(supabase),
    )
  }

  if (!role) {
    redirect('/select-center')
  }

  // Меню — по матрице прав (docs/FEATURE_MATRIX.md); это косметика, отказ
  // приходит из базы: registrar/finance режут политики 0028, не эти флаги.
  const isAdmin = role === 'owner' || role === 'admin'

  const frontDeskRole = isFrontDesk(role)
  const limits = isAdmin ? parseCenterLimits(limitsJson) : null
  const frontDesk = frontDeskRole
  const finance = isFinance(role)
  const payments = canPayments(role)
  // Поиск (0062): бухгалтеру не показывается — под RLS у роли нет строк
  // students/payers (0031), её списки рисуют definer-RPC; плейсхолдер про
  // телефон — только тем, кому payers читаемы (зеркало SQL, не гейт).
  const canSearch = role !== 'finance'
  const canSeeContacts = isAdmin || role === 'registrar'
  const timeZone = centerTimeZone(center?.settings)

  // Пункт показан только тем, кого страница пускает (редиректы в page.tsx):
  // мёртвый пункт хуже отсутствующего. Отказ всё равно приходит из базы.
  const settingsHref = isAdmin ? '/app/settings/staff' : finance ? '/app/settings/teacher-rates' : null
  const groups: NavGroup[] = [
    {
      links: [
        { href: '/app', label: 'Дашборд', show: true },
        { href: '/app/schedule', label: 'Расписание', show: role !== 'finance' },
        { href: '/app/students', label: 'Ученики', show: true },
        { href: '/app/groups', label: 'Группы', show: isAdmin },
        { href: '/app/bookings', label: 'Заявки', show: frontDesk, count: (newRequests ?? 0) + (waiting ?? 0) },
        { href: '/app/library', label: 'Библиотека', show: role === 'teacher' || isAdmin },
      ],
    },
    {
      label: 'Деньги',
      links: [
        { href: '/app/payers', label: 'Плательщики', show: canSeeContacts },
        { href: '/app/debts', label: 'Долги', show: payments },
        { href: '/app/finance', label: 'Финансы', show: payments },
        { href: '/app/salary', label: 'Зарплата', show: finance },
        { href: '/app/my-salary', label: 'Моя зарплата', show: role === 'teacher' },
        // Выгрузки — тем же, кому положены деньги (can_finance, 0058); регистратор
        // видит /app/finance, но файлы не выносит — решение владельца 24.09.2026.
        { href: '/app/reports', label: 'Отчёты', show: finance },
      ],
    },
    {
      label: 'Центр',
      links: [
        // Ассистент (0064) — всем сотрудникам (В3); гейт по роли — assistant_begin.
        { href: '/app/assistant', label: 'Ассистент', show: role !== 'parent' },
        { href: '/app/notifications', label: 'Журнал отправок', show: isAdmin },
        { href: '/app/funnel', label: 'Воронка', show: isAdmin },
        // Telegram привязывает каждый себе сам — в том числе родитель и
        // специалист, которым настройки центра не показываются.
        { href: '/app/telegram', label: 'Telegram', show: true },
        { href: settingsHref ?? '', label: 'Настройки', show: settingsHref !== null },
        { href: '/admin', label: 'Платформа', show: Boolean(isPlatformAdmin) },
      ],
    },
  ]
    .map((group) => ({ ...group, links: group.links.filter((link) => link.show) }))
    .filter((group) => group.links.length > 0)

  // Нижние вкладки (Stitch: specialist-day-mobile.png, parent-cabinet-mobile.png)
  // только там, где разделов мало; остальное — в меню.
  const bottomTabs =
    role === 'teacher'
      ? [
          { href: '/app', label: 'Дашборд' },
          { href: '/app/schedule', label: 'Расписание' },
          { href: '/app/students', label: 'Ученики' },
          { href: '/app/library', label: 'Библиотека' },
          { href: '/app/my-salary', label: 'Зарплата' },
        ]
      : role === 'parent'
        ? [
            { href: '/app', label: 'Дашборд' },
            { href: '/app/schedule', label: 'Расписание' },
            { href: '/app/students', label: 'Ученики' },
          ]
        : null

  const planLabel = limits ? limits.planName : center?.plan ? `тариф ${center.plan}` : null
  const centerHeader = (
    <Link href="/app" className="flex min-h-11 min-w-0 flex-col justify-center leading-tight">
      <span className="block truncate font-display text-sm font-medium">{center?.name ?? 'LogoCRM'}</span>
      <span className="block truncate text-xs text-muted-foreground">
        {roleLabel(role)}
        {planLabel ? `, ${planLabel}` : ''}
      </span>
    </Link>
  )
  const accountActions = (
    <>
      <InstallApp />
      {(centersCount ?? 0) > 1 ? (
        <Link href="/select-center" className={buttonVariants({ variant: 'ghost', size: 'sm' })}>
          Сменить центр
        </Link>
      ) : null}
      <form action={signOut}>
        <Button type="submit" variant="outline" size="sm" className="w-full">
          Выйти
        </Button>
      </form>
    </>
  )

  return (
    <div className="flex min-h-screen">
      {/* Первый элемент страницы: с клавиатуры не проходить поиск и до 17
          пунктов меню перед каждым экраном (UX-аудит, пакет 7, UX45). */}
      <a
        href="#main"
        className="sr-only z-50 rounded-md bg-primary px-4 py-2 text-sm font-medium text-primary-foreground focus:not-sr-only focus:fixed focus:left-4 focus:top-4 print:hidden"
      >
        Перейти к содержимому
      </a>
      {/* Десктоп: постоянный сайдбар, sidebar-width из DESIGN.md (240px = w-60). */}
      <aside className="sticky top-0 hidden h-screen w-60 shrink-0 flex-col border-r border-border bg-card sm:flex print:hidden">
        <div className="border-b border-border p-4">{centerHeader}</div>

        {canSearch ? <GlobalSearch canSeeContacts={canSeeContacts} timeZone={timeZone} /> : null}

        <SidebarNav groups={groups} />

        <div className="flex flex-col gap-2 border-t border-border p-3">{accountActions}</div>
      </aside>

      <div className="flex min-w-0 flex-1 flex-col">
        <header className="sticky top-0 z-30 border-b border-border bg-card sm:hidden print:hidden">
          <div className="container flex h-14 items-center gap-2">
            <MobileNav groups={groups} header={centerHeader} footer={accountActions} />
            {centerHeader}
          </div>
          {/* Поиск — второй строкой той же шапки: в первой места нет. */}
          {canSearch ? <GlobalSearch canSeeContacts={canSeeContacts} timeZone={timeZone} compact /> : null}
        </header>

        <div className="print:hidden">
          <PlanBanner limits={limits} />
        </div>

        <main
          id="main"
          tabIndex={-1}
          className={cn('container flex-1 py-6 outline-none sm:py-8 print:max-w-none print:p-0', bottomTabs ? 'pb-20 sm:pb-8' : '')}
        >
          <CenterTermsProvider kind={profile.kind}>{children}</CenterTermsProvider>
        </main>

        {bottomTabs ? (
          <div className="print:hidden">
            <BottomTabs links={bottomTabs} />
          </div>
        ) : null}
      </div>
    </div>
  )
}
