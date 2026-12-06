'use server'

import { revalidatePath } from 'next/cache'
import { createClient } from '@/lib/supabase/server'
import { toAppError } from '@/lib/errors'
import { t } from '@/lib/messages'

export type AdminState = { message?: string; notice?: string }

/**
 * Подтверждение — extend_subscription (0051): тариф, месяцы и сумма —
 * параметры действия администратора, не поля заявки (заявка на 12 месяцев
 * за месячную цену не должна продлевать год). План и срок центра меняются
 * одним update; повтор по той же заявке — отказ без изменений.
 */
export async function confirmPayment(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const paymentId = String(formData.get('paymentId') ?? '').trim()
  const plan = String(formData.get('plan') ?? '').trim()
  const months = Number(formData.get('months') ?? 0)
  const amountSom = Number(String(formData.get('amountSom') ?? '').replace(',', '.'))
  const receiptReceived = formData.get('receiptReceived') === 'on'

  if (!paymentId || !plan || !Number.isInteger(months) || months < 1 || !Number.isFinite(amountSom) || amountSom <= 0) {
    return { message: t('admin', 'confirmFailed') }
  }

  const supabase = await createClient()
  const { data, error } = await supabase.rpc('extend_subscription', {
    p_payment_id: paymentId,
    p_plan: plan,
    p_months: months,
    p_amount_tiyin: Math.round(amountSom * 100),
    p_receipt_received: receiptReceived,
  })
  if (error) return toAppError(error, t('admin', 'confirmFailed'))

  revalidatePath('/admin')
  const until = (data as { subscription_until?: string } | null)?.subscription_until
  return { notice: t('admin', 'confirmed', { until: until ? until.slice(0, 10) : '—' }) }
}

/**
 * Второй центр владельцу — platform_create_center (0052 Р9): владелец по
 * подтверждённому email, платформа членства не получает, trial-лимит из
 * платформенной сессии не действует.
 */
export async function createCenterForOwner(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const name = String(formData.get('name') ?? '').trim()
  const ownerEmail = String(formData.get('ownerEmail') ?? '').trim()
  const city = String(formData.get('city') ?? '').trim()
  if (!name || !ownerEmail) return { message: t('admin', 'createCenterFailed') }

  const supabase = await createClient()
  const { error } = await supabase.rpc('platform_create_center', {
    p_name: name,
    p_owner_email: ownerEmail,
    p_city: city || undefined,
  })
  if (error) return toAppError(error, t('admin', 'createCenterFailed'))

  revalidatePath('/admin')
  return { notice: t('admin', 'centerCreated', { name }) }
}

/** Отклонение с причиной — reject_platform_payment (0051 Р3). Центр видит причину в истории заявок. */
export async function rejectPayment(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const paymentId = String(formData.get('paymentId') ?? '').trim()
  const reason = String(formData.get('reason') ?? '').trim()
  if (!paymentId || !reason) return { message: t('admin', 'rejectNeedsReason') }

  const supabase = await createClient()
  const { error } = await supabase.rpc('reject_platform_payment', { p_payment_id: paymentId, p_reason: reason })
  if (error) return toAppError(error, t('admin', 'rejectFailed'))

  revalidatePath('/admin')
  return { notice: t('admin', 'rejected') }
}

export type ConfirmPreview = {
  currentPlan: string | null
  currentUntil: string | null
  switching: boolean
  remainingDays: number | null
  convertedDays: number | null
  newUntil: string | null
  excessDays: number
  excessTiyin: number
}

/**
 * Что сделает подтверждение с ЭТИМИ тарифом, месяцами и суммой (0096 Р6):
 * platform_payment_preview — тот же расчёт, что extend_subscription.
 * Исправить подтверждение нечем (ADR-011), поэтому форма показывает итог
 * для значений формы, а не только для заявленных.
 */
export async function previewConfirm(
  paymentId: string,
  plan: string,
  months: number,
  amountSom: number,
): Promise<{ preview?: ConfirmPreview; message?: string }> {
  if (!paymentId || !plan || !Number.isInteger(months) || months < 1 || months > 24 || !(amountSom > 0)) {
    return { message: 'Проверьте тариф, месяцы и сумму' }
  }
  const supabase = await createClient()
  const { data, error } = await supabase.rpc('platform_payment_preview', {
    p_payment_id: paymentId,
    p_plan: plan,
    p_months: months,
    p_amount_tiyin: Math.round(amountSom * 100),
  })
  if (error) return { message: toAppError(error, 'Не удалось посчитать срок').message }
  const p = data?.[0]
  if (!p) return { message: 'Не удалось посчитать срок' }
  return {
    preview: {
      currentPlan: p.current_plan,
      currentUntil: p.current_until,
      switching: p.switching,
      remainingDays: p.remaining_days,
      convertedDays: p.converted_days,
      newUntil: p.new_until,
      excessDays: p.excess_days ?? 0,
      excessTiyin: p.excess_tiyin ?? 0,
    },
  }
}

// ---------- Ручные действия над центрами (0099) ----------
// Права, даты, сверку срока и причину решают RPC; здесь — только разбор формы.

const reasonOf = (formData: FormData) => String(formData.get('reason') ?? '')
// Пустая дата — null: функция ответит по-русски, а не PostgREST английским 22007.
const dayOf = (formData: FormData) => {
  const v = String(formData.get('until') ?? '')
  return v === '' ? null : v
}
const expectedOf = (formData: FormData) => {
  const v = String(formData.get('expectedUntil') ?? '')
  return v === '' ? null : v
}

export async function grantSubscription(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const supabase = await createClient()
  const { error } = await supabase.rpc('platform_grant_subscription', {
    p_center_id: String(formData.get('centerId') ?? ''),
    p_plan: String(formData.get('plan') ?? ''),
    p_until: dayOf(formData) as string,
    p_expected_until: expectedOf(formData) as string,
    p_reason: reasonOf(formData),
    p_allow_shorten: formData.get('shorten') === 'on',
  })
  if (error) return { message: toAppError(error, t('admin', 'actionFailed')).message }
  revalidatePath('/admin')
  return { notice: t('admin', 'grantDone') }
}

export async function extendTrial(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const supabase = await createClient()
  const { error } = await supabase.rpc('platform_extend_trial', {
    p_center_id: String(formData.get('centerId') ?? ''),
    p_until: dayOf(formData) as string,
    p_expected_until: expectedOf(formData) as string,
    p_reason: reasonOf(formData),
  })
  if (error) return { message: toAppError(error, t('admin', 'actionFailed')).message }
  revalidatePath('/admin')
  return { notice: t('admin', 'trialDone') }
}

export async function deleteCenter(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const supabase = await createClient()
  const { error } = await supabase.rpc('platform_delete_center', {
    p_center_id: String(formData.get('centerId') ?? ''),
    p_confirm_name: String(formData.get('confirmName') ?? ''),
    p_reason: reasonOf(formData),
  })
  if (error) return { message: toAppError(error, t('admin', 'actionFailed')).message }
  revalidatePath('/admin')
  return { notice: t('admin', 'deleteDone') }
}

export async function restoreCenter(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const supabase = await createClient()
  const { error } = await supabase.rpc('platform_restore_center', {
    p_center_id: String(formData.get('centerId') ?? ''),
    p_reason: reasonOf(formData),
  })
  if (error) return { message: toAppError(error, t('admin', 'actionFailed')).message }
  revalidatePath('/admin')
  return { notice: t('admin', 'restoreDone') }
}

/**
 * Модуль центра вручную (0117): подключить продаваемый модуль сверх тарифа,
 * закрыть любой или снять решение. Права, срок и причину проверяет база.
 */
export async function setCenterModule(_prev: AdminState, formData: FormData): Promise<AdminState> {
  const supabase = await createClient()
  const centerId = String(formData.get('centerId') ?? '')
  const moduleCode = String(formData.get('module') ?? '')
  const mode = String(formData.get('mode') ?? '')
  const until = String(formData.get('until') ?? '').trim()
  const { error } =
    mode === 'clear'
      ? await supabase.rpc('platform_clear_module_override', {
          p_center_id: centerId,
          p_module: moduleCode,
          p_reason: reasonOf(formData),
        })
      : await supabase.rpc('platform_set_module_override', {
          p_center_id: centerId,
          p_module: moduleCode,
          p_mode: mode,
          p_reason: reasonOf(formData),
          ...(until ? { p_until: until } : {}),
        })
  if (error) return { message: toAppError(error, t('admin', 'actionFailed')).message }
  revalidatePath('/admin')
  return { notice: t('admin', 'moduleDone') }
}
