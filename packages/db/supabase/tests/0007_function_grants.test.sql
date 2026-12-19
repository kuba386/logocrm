-- pgTAP: кому разрешено исполнять функции в public.
-- Запуск: pnpm db:test   (supabase test db)
--
-- CLAUDE.md отмечает, что pgTAP ходит от роли authenticated и грантов не
-- проверяет. Здесь это обходится: has_function_privilege принимает имя роли
-- аргументом, переключаться на неё не нужно.
--
-- Тест появился после того, как линтер Supabase нашёл в 0006 четыре
-- служебные функции, открытые роли authenticated: `revoke ... from public,
-- anon` не снимает грант, который Supabase выдаёт authenticated по
-- умолчанию.

begin;

create extension if not exists pgtap with schema extensions;
set search_path = public, extensions;

select * from no_plan();


-- 1. Четыре функции из 0007 закрыты для всех прикладных ролей ------------------

select ok(
  not has_function_privilege(role_name, func, 'EXECUTE'),
  format('%s не может исполнять %s', role_name, func)
)
from unnest(array[
  'public.rebuild_lesson_participants(uuid)',
  'public.lessons_participants_trigger()',
  'public.group_students_participants_trigger()',
  'public.lesson_slot_conflicts(uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz, uuid)',
  'public.seed_attendance_statuses(uuid)',
  'public.centers_seed_statuses()',
  'public.subscriptions_apply_freeze_shift()',
  'public.attendance_fill_and_check()',
  'public.attendance_recalc_trigger()',
  'public.lessons_recalc_attendance_trigger()',
  'public.recalc_subscription_usage(uuid)',
  'public.check_absent_streak(uuid, uuid, uuid)',
  'public.subscriptions_guard_soft_delete()',
  'public.attendance_statuses_check_default()',
  'public.centers_seed_payment_sources()',
  'public.payments_recalc_trigger()',
  'public.financial_period_guard()',
  'public.subscription_types_guard_sold_fields()',
  'public.subscription_freezes_guard_backdate()',
  'public.seed_payment_sources(uuid)',
  'public.recalc_subscription_paid(uuid)',
  'public.students_track_payer()',
  'public.backfill_subscription_payments()',
  'public.backfill_student_payers_history()',
  'public.centers_seed_expense_categories()',
  'public.seed_expense_categories(uuid)',
  'public.teacher_rates_set_created_by()',
  'public.approved_salary_guard()',
  'public.emit_event(text,jsonb,uuid)',
  'public.emit_event_unchecked(text,jsonb,uuid)',
  'public.installments_notify()',
  'public.installment_plans_cancel_live(uuid)',
  'public.subscriptions_cancel_installments()',
  'public.memberships_last_owner_guard()',
  'public.apply_role_rls(text, text, text, boolean)',
  'public.salary_runs_immutable()',
  'public.payments_no_overpay()',
  'public.seed_goal_stages(uuid)',
  'public.centers_seed_goal_stages()',
  'public.homework_exercises_check_center_refs()',
  'public.goals_sync_achieved_at()',
  'public.homework_status_transition()',
  'public.clinical_teacher_taught(uuid,uuid)',
  'public.notification_homework_recipients(uuid,uuid)',
  'public.notification_homework_targets(uuid,uuid,text)',
  'public.notification_user_targets(uuid,uuid,text)',
  'public.centers_protect_plan()',
  'public.center_readonly_guard()',
  'public.readonly_guard_exempt_tables()',
  'public.apply_readonly_guard(text, boolean)',
  'public.apply_module_guard(text, text, boolean)',
  'public.center_writable(uuid)',
  'public.emit_event_platform(text,jsonb,uuid)',
  'public.notification_platform_targets(text)',
  'public.message_templates_platform_audience()',
  'public.message_templates_mandatory_active()',
  'public.subscription_reminders()',
  'public.assert_one_trial_center(uuid, boolean)',
  'public.memberships_one_trial_per_owner()',
  'public.center_month_start(uuid)',
  'public.center_ai_notes_used(uuid)',
  'public.ai_notes_reserved(uuid, bigint)',
  'public.assert_ai_quota(uuid)',
  'public.funnel_stage_rank(text)',
  'public.students_funnel_stage_guard()',
  'public.students_funnel_events()',
  'public.subscriptions_funnel_transition()',
  'public.attendance_funnel_transition()',
  'public.plan_limit(uuid,text)',
  'public.center_plan_name(uuid)',
  'public.assert_center_limit(uuid,text,integer,text)',
  'public.teachers_check_limit()',
  'public.students_check_limit()',
  'public.lesson_notes_approval_transition()',
  'public.clinical_check_lesson_participant()',
  'public.goals_student_immutable()',
  'public.arm_voice_request(text,bigint)',
  'public.report_voice_note(bigint,text,integer)',
  'public.ai_job_begin(bigint)',
  'public.ai_job_finish(bigint)',
  'public.ai_job_fail(bigint,text)',
  'public.ai_usage_record(bigint,text,text,integer,integer,integer,text)',
  'public.ai_write_lesson_note(bigint,jsonb)',
  'public.lesson_note_goal_scores_check_student()',
  'public.notification_log_transition()',
  'public.notification_log_subject_required()',
  'public.center_write_state(uuid)',
  'public.export_center_excluded_tables()',
  'public.booking_published(uuid)',
  'public.notification_front_desk_targets(uuid,text)',
  'public.booking_center_info(text)',
  'public.booking_teacher_busy(text,uuid,date)',
  'public.submit_booking_request(text,uuid,uuid,timestamptz,text,text,text)',
  'public.report_period_check(date,date)',
  'public.ai_model_rates()',
  'public.assistant_intents_for(text)',
  'public.center_ai_questions_used(uuid)',
  'public.assistant_questions_reserved(uuid)',
  'public.diagnostic_set_details(uuid,uuid,text[],jsonb)',
  'public.emit_event_internal(text,jsonb,uuid)',
  'public.bot_lesson_rights(uuid,uuid)',
  'public.bot_assert_writable(uuid,uuid)',
  'public.bot_voice_pending(uuid,uuid)',
  'public.bot_lesson_participants(uuid)',
  'public.bot_arm_action(bigint,text,uuid)',
  'public.bot_pick_student(bigint,uuid)',
  'public.bot_mark_attendance(bigint,uuid)',
  'public.bot_bind_prompt(bigint,bigint)',
  'public.bot_write_note(bigint,text,bigint)',
  'public.bot_debts(bigint)',
  'public.bot_cash(bigint)',
  'public.bot_debts_center(uuid,uuid)',
  'public.bot_balance_center(uuid,uuid)',
  'public.digest_debt_text(uuid)',
  -- 0097: планировщики со сдвигаемым временем и помощники подмены — ни у кого.
  'public.lesson_reminders_at(timestamptz)',
  'public.teacher_schedules_at(timestamptz)',
  'public.debt_reminders_at(timestamptz)',
  'public.period_subscription_reminders_at(timestamptz)',
  'public.debt_payers_center(uuid,uuid)',
  'public.center_notification_enabled(uuid,text)',
  'public.lesson_reminder_day(timestamptz,text,timestamptz)',
  'public.subscription_renewed(uuid)',
  'public.attendance_status_notice()',
  'public.message_templates_channel_allowed()',
  -- 0098: вставка в auth.users — ни у кого.
  'public.create_bot_parent_user(text)',
  'public.export_center_predicate(text)',
  'public.exercise_is_specialist_only(text[])',
  'public.center_payments_day(uuid,date)',
  'public.saved_filter_params_ok(text,jsonb)',
  'public.platform_day_end(uuid,date)',
  'public.platform_reason(text)',
  'public.center_deleted_by_platform(uuid)',
  -- 0100: просрочка по абонементам центра — только для definer-обёрток.
  'public.subscription_overdue_unchecked(uuid)',
  -- 0101: помощники и триггеры денег центра — без грантов.
  'public.lesson_advance_block_unchecked(uuid,uuid)',
  'public.salary_totals_unchecked(uuid,date,uuid)',
  'public.salary_expense_category_unchecked(uuid)',
  'public.expense_categories_code_immutable()',
  'public.expenses_links_guard()',
  'public.cash_transfers_immutable()',
  'public.seed_discount_reasons(uuid)',
  'public.centers_seed_discount_reasons()',
  -- 0102: остатки касс — помощники и триггер без грантов.
  'public.cash_counts_immutable()',
  'public.cash_movements_unchecked(uuid,timestamp with time zone,timestamp with time zone)',
  'public.cash_after_count(timestamp with time zone,timestamp with time zone,timestamp with time zone,timestamp with time zone,timestamp with time zone)',
  'public.cash_count_diffs_unchecked(uuid,uuid,date,date)',
  'public.cash_balances_unchecked(uuid,date)',
  -- 0104: тип центра и модули — помощники и триггеры без грантов.
  'public.center_has_module(uuid,text)',
  'public.module_guarded_tables()',
  'public.module_guard()',
  'public.centers_seed_modules()',
  'public.centers_kind_guard()',
  'public.centers_kind_changed()',
  -- 0105: отработки — помощники и триггеры без грантов.
  'public.makeup_policy_live(uuid)',
  'public.attendance_makeup_sync()',
  'public.attendance_makeup_delete_guard()',
  'public.makeup_bookings_guard()',
  'public.makeup_bookings_rebuild()',
  'public.lessons_makeup_sync()',
  'public.students_makeup_archive()',
  'public.makeup_credits_cancel()',
  'public.group_students_makeup_close()',
  -- 0106: несколько услуг у типа — помощники и триггеры без грантов.
  'public.subscription_type_covers(uuid,uuid)',
  'public.subscription_type_breadth(uuid)',
  'public.subscription_type_extra_services_guard()',
  'public.subscription_types_primary_guard()',
  'public.subscriptions_lock_type()',
  -- 0109: онлайн-запись — генератор окон, читатель настроек, триггеры, дайджест.
  'public.centers_validate_booking_settings()',
  'public.booking_settings_unchecked(uuid)',
  'public.booking_slots_unchecked(uuid,uuid,uuid,date,date)',
  'public.waitlist_entries_transition()',
  'public.waitlist_digest_at(timestamptz)',
  -- 0103: выбор абонемента отметки — одна копия для триггера и метки панели.
  'public.attendance_subscription_candidates_unchecked(uuid,uuid,uuid,date)',
  'public.attendance_pick_subscription_unchecked(uuid,uuid,uuid,date)',
  -- 0117: модули по тарифу — помощники без грантов (оракул по чужим центрам).
  'public.module_override_active(uuid,text,text)',
  'public.module_available(uuid,text)',
  'public.module_min_plan_name(text)',
  'public.module_denied_text(uuid,text)',
  'public.center_module_overrides_immutable()',
  -- 0118: ключ сравнения ФИО импорта — без грантов.
  'public.import_name_key(text)',
  -- 0119: ИИ-администратор — помощники и триггеры без грантов.
  'public.receptionist_chats_transition()',
  'public.receptionist_messages_guard()',
  'public.receptionist_live_chat(bigint)',
  'public.receptionist_available(uuid)',
  'public.receptionist_assert_bot(bigint)',
  'public.receptionist_handoff_internal(receptionist_chats,text)',
  'public.receptionist_staff_chat(uuid)',
  -- 0122: напоминание «родитель ждёт ответа» и расход бота — без грантов.
  'public.receptionist_handoff_intents()',
  'public.receptionist_unanswered_at(timestamptz)',
  'public.center_ai_receptionist_used(uuid)'
]) as func,
unnest(array['public', 'anon', 'authenticated']) as role_name;


-- 2. Забор: что вообще доступно каждой роли -----------------------------------

-- Смысл не в проверке текущего состояния, а в том, что любая новая функция
-- в будущей миграции ломает тест, пока автор явно не решит, кому она видна.
-- Фильтр по pg_depend отсекает функции расширений — иначе набор поедет от
-- смены версии Postgres.

select is_empty(
  $$ select p.oid::regprocedure::text
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.prokind in ('f','p')
        and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        and has_function_privilege('public', p.oid, 'EXECUTE') $$,
  'Роль PUBLIC не исполняет ни одной функции в public'
);

select set_eq(
  $$ select p.oid::regprocedure::text
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.prokind in ('f','p')
        and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        and has_function_privilege('anon', p.oid, 'EXECUTE') $$,
  $$ values ('invitation_preview(text)') $$,
  'anon исполняет только invitation_preview — единственную функцию до входа'
);

-- Ключ бота — единственная точка входа в контур bot_worker: любая новая
-- функция с грантом ему должна быть добавлена сюда осознанно (0072, ревью:
-- внутренний помощник с грантом «стать пользователем» иначе никто не заметит).
select set_eq(
  $$ select p.oid::regprocedure::text
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.prokind in ('f','p')
        and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        and has_function_privilege('bot_worker', p.oid, 'EXECUTE') $$,
  $$ values
    ('ack_events(bigint[])'),
    ('ai_job_begin(bigint)'),
    ('ai_job_fail(bigint,text)'),
    ('ai_job_finish(bigint)'),
    ('ai_usage_record(bigint,text,text,integer,integer,integer,text)'),
    ('receptionist_book(bigint,uuid,uuid,timestamp with time zone,text,text,text)'),
    ('receptionist_begin(bigint,bigint,text)'),
    ('receptionist_consent(bigint,text)'),
    ('receptionist_finish(uuid,text,text,boolean,text,integer,integer)'),
    ('receptionist_handoff(bigint,text)'),
    ('receptionist_open(bigint,text)'),
    ('receptionist_outbox_claim()'),
    ('receptionist_outbox_done(uuid)'),
    ('receptionist_prices(bigint)'),
    ('receptionist_redact()'),
    ('receptionist_slots(bigint,uuid,uuid,date,integer)'),
    ('receptionist_stop(bigint)'),
    ('receptionist_unanswered()'),
    ('ai_write_lesson_note(bigint,jsonb)'),
    ('arm_voice_request(text,bigint)'),
    ('bot_arm_action(bigint,text,uuid)'),
    ('bot_balance(bigint)'),
    ('bot_bind_prompt(bigint,bigint)'),
    ('bot_cash(bigint)'),
    ('bot_debts(bigint)'),
    ('bot_mark_attendance(bigint,uuid)'),
    ('bot_pick_student(bigint,uuid)'),
    ('bot_today(bigint)'),
    ('bot_write_note(bigint,text,bigint)'),
    ('claim_events(integer)'),
    ('confirm_lesson_by_event(bigint,bigint,uuid)'),
    ('confirm_lesson(bigint,uuid,uuid)'),
    ('daily_digest()'),
    ('event_messages(bigint)'),
    ('fail_events(bigint[],text)'),
    ('installments_notify()'),
    ('lesson_reminders()'),
    ('link_telegram(text,bigint)'),
    ('link_payer_telegram(text,bigint,text)'),
    ('bot_unlink_telegram(bigint)'),
    ('notification_schedules()'),
    ('notification_begin(bigint,uuid,text,uuid)'),
    ('notification_finish(uuid,text,text,text)'),
    ('notification_skip(bigint,text)'),
    ('release_stale_claims(interval)'),
    ('report_voice_note(bigint,text,integer)'),
    ('subscription_reminders()') $$,
  'bot_worker исполняет ровно перечисленные функции — ни внутренних помощников, ни лишнего'
);

select set_eq(
  $$ select p.oid::regprocedure::text
       from pg_proc p join pg_namespace n on n.oid = p.pronamespace
      where n.nspname = 'public' and p.prokind in ('f','p')
        and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
        and has_function_privilege('authenticated', p.oid, 'EXECUTE') $$,
  $$ values
    ('accept_invitation(text)'),
    ('age_years(date)'),
    ('assistant_begin()'),
    ('assistant_finish(uuid,text,text,text,integer,integer,text)'),
    ('assistant_quota()'),
    ('archive_attendance_status(uuid)'),
    ('archive_expense_category(uuid)'),
    ('archive_payment_source(uuid)'),
    ('archive_student(uuid)'),
    ('archive_subscription_type(uuid)'),
    ('cancel_lesson(uuid,text)'),
    ('cancel_series_from(uuid,date,text)'),
    ('center_timezone(uuid)'),
    ('change_member_role(uuid,text)'),
    ('close_month(date)'),
    ('create_center(text,text,text)'),
    ('create_invitation(text,text,text,text,uuid,uuid)'),
    ('create_lesson_series(jsonb)'),
    ('create_lesson_series_preview(jsonb)'),
    ('create_student_with_payer(text,uuid,text,text,text,date,text,uuid,text,text,text)'),
    ('set_funnel_stage(uuid,text,text,boolean)'),
    ('funnel_summary(date,date)'),
    ('global_search(text,integer)'),
    ('funnel_stuck(integer)'),
    ('current_center()'),
    ('find_payer_by_phone(text)'),
    ('has_feature(text)'),
    ('invitation_preview(text)'),
    ('is_member(uuid)'),
    ('link_parent_payer(uuid,uuid)'),
    ('mark_lesson_status(uuid,text,text)'),
    ('my_payer_id()'),
    ('my_role()'),
    ('my_teacher_id()'),
    ('normalize_kg_phone(text)'),
    ('parent_of_lesson(uuid)'),
    ('parent_of_student(uuid)'),
    ('payer_display_name(uuid)'),
    ('record_expense(uuid,integer,text,uuid,date,text)'),
    ('record_payment(uuid,integer,text,uuid,uuid,uuid,timestamp with time zone,text,date)'),
    ('cancel_salary_run(uuid,date)'),
    ('reopen_month(date)'),
    ('reschedule_lesson(uuid,timestamp with time zone,timestamp with time zone)'),
    ('restore_attendance_status(uuid)'),
    ('restore_expense_category(uuid)'),
    ('restore_payment_source(uuid)'),
    ('restore_student(uuid)'),
    ('restore_subscription_type(uuid)'),
    ('revoke_membership(uuid)'),
    ('role_in(uuid)'),
    ('ru_month_year(date)'),
    ('series_dates(jsonb)'),
    ('set_default_attendance_status(uuid)'),
    ('substitute_teacher(uuid,uuid)'),
    ('switch_center(uuid)'),
    ('teacher_of_lesson(uuid)'),
    ('teacher_teaches_student(uuid)'),
    ('teacher_vacation(uuid,date,date)'),
    ('teacher_vacation_preview(uuid,date,date)'),
    ('user_email(uuid)'),
    ('was_access_revoked()'),
    ('calc_lesson_price(integer,integer)'),
    ('center_today(uuid)'),
    ('export_payments(date,date)'),
    ('export_salary_summary(date)'),
    ('export_salary_details(date)'),
    ('export_attendance(date,date)'),
    ('export_debts()'),
    ('freeze_subscription(uuid,date,date)'),
    ('mark_attendance(uuid,uuid,text,text)'),
    ('mark_attendance_bulk(uuid,jsonb)'),
    ('refund_calc(uuid)'),
    ('refund_subscription(uuid,integer,integer,uuid)'),
    ('sell_subscription(uuid,uuid,integer,date,uuid)'),
    ('student_subscription_badge(uuid)'),
    ('student_balance_pick(uuid)'),
    ('subscription_current_freeze(uuid,date)'),
    ('subscription_freeze_days(uuid)'),
    ('subscription_lessons_left(uuid)'),
    ('subscription_state(uuid)'),
    ('subscription_summary(uuid)'),
    ('transfer_remaining(uuid,uuid)'),
    ('unfreeze_subscription(uuid,date)'),
    ('archive_teacher(uuid)'),
    ('restore_teacher(uuid)'),
    ('record_salary_adjustment(uuid,date,integer,text)'),
    ('calc_salary(uuid,date)'),
    ('approve_salary(uuid,date)'),
    ('salary_summary(date)'),
    ('create_installment_plan(uuid,integer,date,smallint,integer)'),
    ('pay_installment(uuid,integer,uuid,date,text)'),
    ('cancel_installment_plan(uuid)'),
    ('subscription_payment_summary(uuid)'),
    ('sell_subscription_paid(uuid,uuid,uuid,integer,date,integer,uuid,date,integer,date,smallint,integer,uuid)'),
    ('can_front_desk(uuid)'),
    ('can_finance(uuid)'),
    ('can_payments(uuid)'),
    ('students_brief()'),
    ('payers_brief()'),
    ('student_debts()'),
    ('student_debt_problems()'),
    ('student_debt_summary(integer)'),
    ('students_at_risk(integer)'),
    ('student_debt_page()'),
    ('parent_exercise_ids()'),
    ('student_subscriptions_overdue()'),
    ('revenue_facts()'),
    ('month_open_lessons_count(date)'),
    ('create_telegram_link_code()'),
    ('unlink_telegram()'),
    ('payer_telegram_linked(uuid)'),
    ('payer_telegram_status(uuid)'),
    ('create_payer_telegram_link(uuid)'),
    ('preview_message(text,jsonb)'),
    ('upsert_message_template(text,text,text,boolean)'),
    ('reset_message_template(text,text)'),
    ('clinical_teacher_sees(uuid)'),
    ('clinical_goal_visible(uuid)'),
    ('clinical_role_allowed(text)'),
    ('request_voice_note(uuid,uuid)'),
    ('ai_usage_summary(date,date)'),
    ('student_attendance_brief(uuid,date,date)'),
    ('student_goal_dynamics_brief(uuid,date,date)'),
    ('student_monthly_report(uuid,date)'),
    ('send_monthly_report(uuid,date,text,boolean)'),
    ('clinical_homework_visible(uuid)'),
    ('clinical_visible_to_caller(uuid)'),
    ('student_diagnostics_brief(uuid)'),
    ('student_goals_brief(uuid)'),
    ('student_notes_brief(uuid)'),
    ('is_platform_admin()'),
    ('center_limits()'),
    ('submit_platform_payment(text,integer,text,text)'),
    ('withdraw_platform_payment(uuid)'),
    ('reject_platform_payment(uuid,text)'),
    ('extend_subscription(uuid,text,integer,integer,boolean)'),
    ('platform_payment_preview(uuid,text,integer,integer)'),
    ('platform_open_payments()'),
    ('platform_centers()'),
    ('platform_summary()'),
    ('platform_center_health()'),
    ('platform_create_center(text,text,text,text)'),
    ('record_diagnostic(uuid,text,jsonb,jsonb,date,uuid,text,text[],jsonb)'),
    ('update_diagnostic(uuid,text,jsonb,jsonb,date,text,text[],jsonb)'),
    ('archive_diagnostic(uuid)'),
    ('clinical_diagnostic_visible(uuid)'),
    ('student_conclusions()'),
    ('export_center_lookups()'),
    ('suggest_speech_conclusion(jsonb)'),
    ('student_alive(uuid)'),
    ('clinical_student_visible(uuid)'),
    ('set_student_anamnesis(uuid,jsonb,timestamp with time zone)'),
    ('student_primary_teacher(uuid)'),
    ('set_student_articulation(uuid,jsonb,timestamp with time zone)'),
    ('record_syllable_assessment(uuid,date,uuid,text[],text[],text)'),
    ('update_syllable_assessment(uuid,date,text[],text[],text,timestamp with time zone)'),
    ('archive_syllable_assessment(uuid)'),
    ('record_prosody_assessment(uuid,date,uuid,text,text,text,text,text,text,text)'),
    ('update_prosody_assessment(uuid,date,text,text,text,text,text,text,text,timestamp with time zone)'),
    ('archive_prosody_assessment(uuid)'),
    ('record_reading_writing_assessment(uuid,date,uuid,text,text,text,text[],text,text[],text)'),
    ('update_reading_writing_assessment(uuid,date,text,text,text,text[],text,text[],text,timestamp with time zone)'),
    ('archive_reading_writing_assessment(uuid)'),
    ('create_goal(uuid,uuid,text,text,text,date)'),
    ('create_goals_from_diagnostic(uuid,text[])'),
    ('goal_suggestions(uuid)'),
    ('log_speech_card_opened(uuid)'),
    ('update_goal(uuid,text,text,text,uuid,date)'),
    ('set_goal_status(uuid,text)'),
    ('archive_goal(uuid)'),
    ('record_goal_progress(uuid,integer,text,uuid,date,uuid)'),
    ('update_goal_progress(uuid,integer,text)'),
    ('archive_goal_progress(uuid)'),
    ('assign_homework(uuid,text,uuid[],uuid,date,uuid)'),
    ('update_homework(uuid,date,text,uuid[])'),
    ('submit_homework(uuid,text)'),
    ('review_homework(uuid,text)'),
    ('archive_homework(uuid)'),
    ('write_lesson_note(uuid,uuid,jsonb,text,uuid)'),
    ('approve_lesson_note(uuid)'),
    ('archive_lesson_note(uuid)'),
    ('complete_lesson(uuid,jsonb)'),
    ('save_exercise(text,uuid,text,text,text,text,text,integer,integer,text[],boolean)'),
    ('export_center_tables()'),
    ('export_center_table(text)'),
    ('export_center_audit(date,date)'),
    ('record_center_export()'),
    ('export_center_info()'),
    ('my_memberships()'),
    ('request_center_deletion(text)'),
    ('cancel_center_deletion()'),
    ('center_deletion_state()'),
    ('set_booking_enabled(boolean)'),
    ('booking_request_payer_match(uuid)'),
    ('confirm_booking_request(uuid,uuid)'),
    ('decline_booking_request(uuid,text)'),
    -- 0087: счёт занятий и погашение долга
    ('lesson_debt_account()'),
    ('accept_lesson_debt_payment(uuid,integer,uuid,date,integer,text)'),
    ('refund_lesson_debt_credit(uuid,integer,uuid,date,integer)'),
    ('write_off_lesson_debt(uuid,integer,text,integer)'),
    -- 0088: покрытие долга абонементом
    ('cover_lesson_debt_preview(uuid)'),
    ('cover_lesson_debt(uuid,integer,integer)'),
    ('uncover_lesson_debt(uuid)'),
    -- 0090: оплата по абонементу с карточки, списание недоплаты владельцем.
    ('accept_subscription_payment(uuid,integer,uuid,date,integer)'),
    ('write_off_subscription(uuid,integer,text)'),
    -- 0093: отмена ошибочного платежа владельцем.
    ('void_payment(uuid,text)'),
    -- 0094: сохранённые фильтры; saved_filter_pages — предикат политики чтения.
    ('save_filter(text,text,jsonb)'),
    ('archive_saved_filter(uuid)'),
    ('saved_filter_pages()'),
    -- 0099: ручные действия платформы над центрами (первой строкой is_platform_admin).
    ('platform_grant_subscription(uuid,text,date,timestamp with time zone,text,boolean)'),
    ('platform_extend_trial(uuid,date,timestamp with time zone,text)'),
    ('platform_delete_center(uuid,text,text)'),
    ('platform_restore_center(uuid,text)'),
    ('platform_deleted_centers()'),
    ('platform_center_actions_recent(integer)'),
    ('platform_set_module_override(uuid,text,text,text,date)'),
    ('platform_clear_module_override(uuid,text,text)'),
    ('platform_center_modules(uuid)'),
    ('platform_gifted_since_payment(uuid)'),
    -- 0100: деньги семьи на карточке плательщика, поступления за день в вебе.
    ('payer_money_summary(uuid)'),
    ('payments_day_summary(date)'),
    -- 0101: аванс, выплата зарплаты, отмена расхода, переводы, причины и отчёт по скидкам.
    ('lesson_advance_preview(uuid)'),
    ('accept_lesson_advance(uuid,integer,uuid,date,integer,text)'),
    ('pay_salary(uuid,date,integer,uuid,date,integer,text)'),
    ('void_expense(uuid,text)'),
    ('record_cash_transfer(uuid,uuid,integer,uuid,date,text)'),
    ('archive_discount_reason(uuid)'),
    ('restore_discount_reason(uuid)'),
    ('subscription_discounts(date,date)'),
    ('subscription_discount_totals(date,date)'),
    -- 0102: остатки касс и сверка.
    ('cash_count_preview(uuid,date)'),
    ('record_cash_count(uuid,date,bigint,bigint,uuid,text)'),
    ('cancel_cash_count(uuid,text)'),
    ('cash_counts_list(date)'),
    ('cash_report(date)'),
    -- 0104: тип центра и модули.
    ('has_module(text)'),
    ('module_visible(text)'),
    ('module_state()'),
    ('import_students(jsonb,boolean,text)'),
    ('receptionist_take(uuid)'),
    ('receptionist_return(uuid)'),
    ('receptionist_reply(uuid,text)'),
    ('set_center_module(text,boolean)'),
    ('set_center_kind(text)'),
    -- 0105: отработки.
    ('set_makeup_policy(integer,integer)'),
    ('book_makeup(uuid,uuid)'),
    ('cancel_makeup_booking(uuid)'),
    ('makeup_lesson_options(uuid)'),
    ('student_makeups(uuid)'),
    -- 0106: набор услуг типа абонемента.
    ('set_subscription_type_services(uuid,uuid[])'),
    -- 0107: отмена и возврат штрафа за пропуск.
    ('cancel_attendance_fee(uuid,text)'),
    ('restore_attendance_fee(uuid)'),
    -- 0109: онлайн-запись и лист ожидания.
    ('set_booking_settings(integer,integer)'),
    ('set_teacher_booking(uuid,text,jsonb)'),
    ('offer_waitlist_entry(uuid)'),
    ('withdraw_waitlist_entry(uuid,text)'),
    ('waitlist_entry_payer_match(uuid)'),
    ('enroll_waitlist_entry(uuid,uuid)'),
    ('decline_booking_phone(uuid,text)'),
    -- 0112: оплата специалисту по статусу — к прошлым отметкам.
    ('apply_status_pay_to_marks(uuid,date,boolean)'),
    -- 0114: абонемент ребёнка для student_balance одним проходом.
    ('student_balance_picks()'),
    -- 0103: метка панели отметки с учётом услуги занятия.
    ('lesson_attendance_balances(uuid)')
  $$,
  'authenticated исполняет только функции из белого списка'
);


-- 3. Триггер жив после снятия грантов ------------------------------------------

-- Прямое доказательство того, что revoke не сломал состав участников:
-- вложенный вызов проходит, потому что триггерные функции security definer
-- и внутри них current_user = postgres, владелец функции.

insert into auth.users (instance_id, id, aud, role, email)
values ('00000000-0000-0000-0000-000000000000', '11111111-1111-1111-1111-111111111111',
        'authenticated', 'authenticated', 'grants-owner@test.kg');

insert into public.centers (id, name, slug, settings)
values ('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Центр прав', 'centr-prav', '{}'::jsonb);

insert into public.memberships (user_id, center_id, role)
values ('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'owner');

insert into public.teachers (id, center_id, full_name)
values ('cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid, 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Специалист');

insert into public.payers (id, center_id, full_name, phone)
values ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Родитель', '+996700000001');

insert into public.students (id, center_id, full_name, payer_id)
values ('eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', 'Ребёнок',
        'dddddddd-dddd-dddd-dddd-dddddddddddd');

create or replace function public.tests_claims(p_user uuid, p_center uuid)
  returns void language plpgsql as $$
begin
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', p_user, 'role', 'authenticated',
                      'app_metadata', json_build_object('center_id', p_center))::text,
    true
  );
end;
$$;

select public.tests_claims('11111111-1111-1111-1111-111111111111', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa');
set local role authenticated;

insert into public.lessons (id, teacher_id, student_id, starts_at, ends_at)
values ('ffffffff-ffff-ffff-ffff-ffffffffffff',
        'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid,
        'eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee',
        '2026-10-05 10:00:00+06', '2026-10-05 10:45:00+06');

select is(
  (select count(*) from public.lesson_participants
    where lesson_id = 'ffffffff-ffff-ffff-ffff-ffffffffffff')::int,
  1,
  'Триггер состава сработал, несмотря на снятые гранты'
);

select throws_ok(
  $q$ select public.rebuild_lesson_participants('ffffffff-ffff-ffff-ffff-ffffffffffff') $q$,
  '42501',
  null,
  'Прямой вызов rebuild_lesson_participants отбивается'
);

reset role;


select * from finish();

rollback;
