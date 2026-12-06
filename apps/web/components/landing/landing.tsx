import Link from 'next/link'
import type { CSSProperties } from 'react'
import s from './landing.module.css'
import { platformPaymentAmountTiyin, prepayDiscountPercent } from '@logocrm/core'
import { LandingMotion } from './landing-motion'
import { LandingPlans, type LandingPlan } from './landing-plans'

// Этапы — сид goal_stages (0036): тот же порядок и те же названия, что видит логопед.
const STAGES = [
  'Постановка',
  'Изолированно',
  'В слогах',
  'В словах',
  'Во фразах',
  'В связной речи',
  'Дифференциация',
]

const GOALS = [
  { sound: 'Р', stage: 4 },
  { sound: 'Ш', stage: 5 },
  { sound: 'Л', stage: 1 },
]

const AUDIENCES = [
  {
    title: 'Руководителю',
    items: [
      'Расписание специалистов и кабинетов: два занятия в одно время база не запишет.',
      'Абонементы, заморозки и рассрочки. Кто сколько должен — на одной странице.',
      'Зарплата специалистов по ставкам, расходы и выручка за месяц.',
      'Отдельные права для администратора, регистратора и бухгалтера.',
    ],
  },
  {
    title: 'Логопеду',
    items: [
      'Обследование: звукопроизношение, слоговая структура, просодия, чтение и письмо.',
      'Цели по каждому звуку с этапом — от постановки до дифференциации.',
      'Голосовая заметка после занятия становится протоколом. Вы проверяете и отправляете.',
      'Домашние задания из библиотеки упражнений.',
    ],
  },
  {
    title: 'Родителю',
    items: [
      'Напоминание о занятии в Telegram и подтверждение одной кнопкой.',
      'Сколько занятий осталось по абонементу и что оплачено.',
      'Домашние задания и отчёт о прогрессе за месяц.',
      'Запись на первое занятие со страницы центра.',
    ],
  },
]

// Тарифы — зеркало справочника public.plans (0116): коды, цены и лимиты
// совпадают со строками миграции. Суммы за 6 и 12 месяцев считает то же
// зеркало скидки, что и страница тарифа (packages/core), — на сервере, при
// сборке страницы; источник истины для заявки — submit_platform_payment.
const PERIODS = [1, 6, 12] as const

const NO_BONUS = 'Обучение и внедрение — отдельно'
const EXPERT_BONUS = {
  1: NO_BONUS,
  6: '+5 часов эксперта: настройка и обучение команды',
  12: '+7 часов эксперта и внедрение под ключ',
} as const

const PLAN_DEFS: Array<Omit<LandingPlan, 'prices'> & { priceTiyin: number }> = [
  {
    code: 'base',
    name: 'Базовый',
    tagline: 'Учёт центра',
    priceTiyin: 150000,
    bonus: { 1: NO_BONUS, 6: NO_BONUS, 12: NO_BONUS },
    limits: ['Специалисты без ограничений', 'До 300 учеников'],
    items: [
      'Расписание специалистов и кабинетов без накладок',
      'Абонементы, заморозки, рассрочка и долги',
      'Зарплата специалистов, расходы и отчёты',
      'Речевая карта, цели по звукам, домашние задания',
      'Приложение на телефон для всей команды',
    ],
  },
  {
    code: 'pro',
    name: 'Расширенный',
    tagline: 'Учёт, заявки и родители',
    popular: true,
    priceTiyin: 390000,
    bonus: EXPERT_BONUS,
    limits: ['Специалисты без ограничений', 'До 300 учеников', '50 протоколов из голосовых в месяц'],
    items: [
      'Всё из Базового',
      'Воронка: от заявки до первого занятия',
      'Онлайн-запись со страницы центра и лист ожидания',
      'Telegram-бот для родителей: напоминания, подтверждение, долги',
      'Отчёт родителю о прогрессе за месяц',
      '200 вопросов ИИ-помощнику в месяц',
    ],
  },
  {
    code: 'ai',
    name: 'AI',
    tagline: 'Центр, который работает с ИИ',
    priceTiyin: 790000,
    bonus: EXPERT_BONUS,
    limits: ['Специалисты без ограничений', 'До 300 учеников', '1000 протоколов из голосовых в месяц'],
    items: [
      'Всё из Расширенного',
      'Голосовое после занятия становится протоколом для каждого логопеда',
      '2000 вопросов ИИ-помощнику: касса, должники, загрузка',
      'Подходит центру, где все специалисты пишут протоколы голосом',
    ],
  },
]

function formatSomInt(tiyin: number): string {
  return new Intl.NumberFormat('ru-RU', { maximumFractionDigits: 0 }).format(Math.round(tiyin / 100))
}

const PLANS: LandingPlan[] = PLAN_DEFS.map(({ priceTiyin, ...plan }) => ({
  ...plan,
  prices: Object.fromEntries(
    PERIODS.map((months) => {
      const total = platformPaymentAmountTiyin(priceTiyin, months)
      return [
        months,
        { perMonth: formatSomInt(total / months), total: formatSomInt(total), discount: prepayDiscountPercent(months) },
      ]
    }),
  ) as LandingPlan['prices'],
}))

// «Сколько это стоит» — цены отдельных сервисов по их публичным тарифам
// (ноябрь 2026, данные сравнения Umai CRM и прайса AlfaCRM). Перед правкой
// цифр — сверить с сайтами сервисов.
const STACK = [
  { name: 'CRM для учёта (AlfaCRM, Paraplan)', price: 4000 },
  { name: 'CRM для заявок (amoCRM, Битрикс24)', price: 6000 },
  { name: 'Оповещения родителям в мессенджере', price: 900 },
]
const STACK_SETUP = 30000
const STACK_MONTH = STACK.reduce((sum, item) => sum + item.price, 0)
const OURS_PLAN_TIYIN = 390000
const OURS_MONTH = OURS_PLAN_TIYIN / 100
// Внедрение бесплатно только при оплате за год — поэтому и сравнение за год.
const OURS_YEAR = platformPaymentAmountTiyin(OURS_PLAN_TIYIN, 12) / 100
const STACK_YEAR = STACK_MONTH * 12 + STACK_SETUP
const SAVING_YEAR = STACK_YEAR - OURS_YEAR

const CONTACT_HREF = 'https://wa.me/996707001107'

function som(n: number): string {
  return new Intl.NumberFormat('ru-RU').format(n)
}

export function Landing() {
  return (
    <div className={s.page}>
      <header className={s.header}>
        <Link href="/" className={s.wordmark}>
          LogoCRM
        </Link>
        <nav className={s.nav} aria-label="Вход">
          <Link href="/login" className={s.navLink}>
            Войти
          </Link>
          <Link href="/login?mode=signup" className={s.buttonSmall}>
            Попробовать бесплатно
          </Link>
        </nav>
      </header>

      <main>
        <section className={s.hero}>
          <div className={s.heroText}>
            <h1 className={s.title}>Вся работа логопедического центра в одной программе</h1>
            <p className={s.lead}>
              Расписание без накладок, абонементы и долги, путь каждого звука и отчёты родителям в
              Telegram. Для логопедических центров и частных логопедов Кыргызстана.
            </p>
            <div className={s.actions}>
              <Link href="/login?mode=signup" className={s.button}>
                Попробовать бесплатно
              </Link>
              <span className={s.actionsNote}>14 дней без оплаты, тариф выбираете потом</span>
            </div>
          </div>

          <figure className={s.notebook} aria-labelledby="notebook-caption">
            <figcaption id="notebook-caption" className={s.notebookHead}>
              <span className={s.notebookName}>Айбек, 5 лет</span>
              <span className={s.notebookMeta}>цели на октябрь</span>
            </figcaption>
            <ul className={s.goals}>
              {GOALS.map((goal, row) => (
                <li key={goal.sound} className={s.goal}>
                  <span className={s.glyph} aria-hidden="true">
                    {goal.sound}
                  </span>
                  <div className={s.goalBody}>
                    <span className={s.goalStage}>
                      <span className={s.visuallyHidden}>Звук {goal.sound}: </span>
                      {STAGES[goal.stage - 1]}
                      <span className={s.goalStep}>
                        {' '}
                        {goal.stage} из {STAGES.length}
                      </span>
                    </span>
                    <span className={s.track} aria-hidden="true">
                      {STAGES.map((stage, i) => (
                        <span
                          key={stage}
                          className={i < goal.stage ? s.segmentDone : s.segment}
                          style={{ '--delay': `${row * 120 + i * 70}ms` } as CSSProperties}
                        />
                      ))}
                    </span>
                  </div>
                </li>
              ))}
            </ul>
            <ol className={s.stages}>
              {STAGES.map((stage) => (
                <li key={stage}>{stage}</li>
              ))}
            </ol>
          </figure>
        </section>

        <section className={s.section} aria-label="Как работает LogoCRM">
          <LandingMotion />
        </section>

        <section className={s.section} aria-labelledby="film-title">
          <h2 id="film-title" className={s.sectionTitle}>
            LogoCRM за минуту
          </h2>
          <p className={s.sectionLead}>
            Как выглядит обычный день центра: расписание, отчёт родителю из голосового, цели по звукам
            и абонементы.
          </p>
          <figure className={s.film}>
            {/* preload="none": минута видео не грузится, пока её не включили, — мобильный трафик. */}
            <div className={s.filmFrame}>
              <video
                className={s.filmVideo}
                src="/video/logocrm-60s.mp4"
                poster="/video/logocrm-60s.jpg"
                controls
                playsInline
                preload="none"
                width={1280}
                height={720}
                aria-describedby="film-caption"
              >
                <a href="/video/logocrm-60s.mp4">Открыть видео</a>
              </video>
            </div>
            <figcaption id="film-caption" className={s.filmCaption}>
              1 минута, со звуком. Расписание не даёт поставить два занятия в один кабинет · голосовое
              после занятия становится отчётом родителю · нарушенные звуки сразу становятся целями ·
              абонементы и долги считаются сами · LogoCRM ставится на телефон как приложение.
            </figcaption>
          </figure>
        </section>

        <section className={s.section} aria-labelledby="audiences-title">
          <h2 id="audiences-title" className={s.sectionTitle}>
            Каждый видит своё
          </h2>
          <p className={s.sectionLead}>
            Одна программа на весь центр. Логопед не видит зарплат, родитель — чужих детей: права
            проверяет база, а не интерфейс.
          </p>
          <div className={s.audiences}>
            {AUDIENCES.map((audience) => (
              <div key={audience.title} className={s.audience}>
                <h3 className={s.audienceTitle}>{audience.title}</h3>
                <ul className={s.ruledList}>
                  {audience.items.map((item) => (
                    <li key={item}>{item}</li>
                  ))}
                </ul>
              </div>
            ))}
          </div>
        </section>

        <section className={s.section} aria-labelledby="cost-title">
          <h2 id="cost-title" className={s.sectionTitle}>
            Сколько это стоит
          </h2>
          <p className={s.sectionLead}>
            Центры платят за несколько сервисов и их настройку. В LogoCRM учёт, заявки и связь с
            родителями уже вместе.
          </p>
          <div className={s.cost}>
            <div className={s.costColumn}>
              <h3 className={s.costTitle}>Отдельные сервисы</h3>
              <dl className={s.costList}>
                {STACK.map((item) => (
                  <div key={item.name} className={s.costRow}>
                    <dt>{item.name}</dt>
                    <dd>{som(item.price)} сом/мес</dd>
                  </div>
                ))}
                <div className={s.costRow}>
                  <dt>Настройка и связка между ними</dt>
                  <dd>от {som(STACK_SETUP)} сом разово</dd>
                </div>
                <div className={s.costTotal}>
                  <dt>Итого за год</dt>
                  <dd>{som(STACK_YEAR)} сом</dd>
                </div>
              </dl>
            </div>
            <div className={s.costColumnOurs}>
              <h3 className={s.costTitle}>LogoCRM «Расширенный»</h3>
              <dl className={s.costList}>
                <div className={s.costRow}>
                  <dt>Учёт, заявки, онлайн-запись, Telegram для родителей</dt>
                  <dd>{som(OURS_MONTH)} сом/мес</dd>
                </div>
                <div className={s.costRow}>
                  <dt>Скидка при оплате за год</dt>
                  <dd>−{prepayDiscountPercent(12)}%</dd>
                </div>
                <div className={s.costRow}>
                  <dt>Внедрение под ключ при оплате за год</dt>
                  <dd>0 сом</dd>
                </div>
                <div className={s.costTotal}>
                  <dt>Итого за год</dt>
                  <dd>{som(OURS_YEAR)} сом</dd>
                </div>
              </dl>
            </div>
          </div>
          <p className={s.costSaving}>
            Остаётся у центра — <strong>{som(SAVING_YEAR)} сом в год</strong>.
          </p>
          <p className={s.costFootnote}>
            Цены сервисов — по их публичным тарифам на ноябрь 2026.
          </p>
        </section>

        <section className={s.section} aria-labelledby="plans-title">
          <h2 id="plans-title" className={s.sectionTitle}>
            Тарифы
          </h2>
          <p className={s.sectionLead}>
            Платите за центр, а не за сотрудников. Первые 14 дней — бесплатно, без оплаты и привязки
            карты.
          </p>
          <LandingPlans plans={PLANS} contactHref={CONTACT_HREF} />
          <ul className={s.terms}>
            <li>
              <strong>Филиалы.</strong> Второй и каждый следующий центр одного владельца — на 10%
              дешевле. Скидка складывается со скидкой за срок оплаты.
            </li>
            <li>
              <strong>Внедрение.</strong> На «Расширенном» и «AI» при оплате за 6 месяцев — 5 часов
              эксперта, за год — 7 часов и внедрение под ключ: перенос базы, настройка, обучение
              команды. На «Базовом» и при помесячной оплате — по прайсу.
            </li>
            <li>
              <strong>Поддержка</strong> в WhatsApp и по email бесплатна на любом тарифе. Обновления
              входят в цену.
            </li>
          </ul>
        </section>

        <section className={s.closing} aria-labelledby="closing-title">
          <h2 id="closing-title" className={s.closingTitle}>
            Попробуйте на своём центре
          </h2>
          <p className={s.closingLead}>
            Нужны только email, пароль и название центра. Специалистов пригласите ссылкой.
          </p>
          <Link href="/login?mode=signup" className={s.button}>
            Попробовать бесплатно
          </Link>
        </section>
      </main>

      <footer className={s.footer}>
        <span>© 2026 LogoCRM</span>
        <Link href="/login" className={s.navLink}>
          Войти
        </Link>
      </footer>
    </div>
  )
}
