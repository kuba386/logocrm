-- =============================================================================
-- 0118_import_students.sql — импорт учеников из Excel/CSV (этап 21)
--
-- Решение владельца 6.12.2026: перенос базы центра файлом. Разбор файла —
-- в браузере (код из Atomic CRM, MIT); запись и все решения — здесь. План —
-- reports/stage-21.md, ревью architect — 12 находок (пометки А-N).
--
--   Р1. Каждая строка — через create_student_with_payer (лимиты тарифа,
--       аудит, события — как при ручном создании) в своей подтранзакции:
--       ошибка строки не роняет пачку.
--   Р2 (А-2). Предпросмотр (p_dry_run) — один вызов на весь файл (до 500
--       строк): строки идут последовательно в одном внешнем блоке, который
--       откатывается в конце. Поэтому предпросмотр видит плательщиков,
--       дубли и расход лимита от предыдущих строк — те же статусы, что даст
--       загрузка. student_id в ответе предпросмотра — null.
--   Р3 (А-1). Тот же телефон с другим ФИО родителя — payer_conflict: строка
--       не создаётся, пока пользователь явно не подтвердит «тот же родитель»
--       (флаг confirm_payer в строке). Иначе ребёнок молча уходит в чужую семью, а с
--       кабинетом родителя — и его данные. Подтверждение — флагом
--       confirm_payer, не id: родитель из предыдущей строки файла в
--       предпросмотре откатан, его id не существует (ревью SQL, п. 2).
--   Р4 (А-3, А-8). Лок на центр — импорты внутри центра последовательны;
--       боевая пачка — до 50 строк (кэш подтранзакций и лок лимита).
--   Р5 (А-4). Ловим только свои ошибки строк по SQLSTATE; остальное
--       (PT402, 42501, таймаут, баги) откатывает вызов целиком. Тексты
--       констрейнтов наружу не уходят.
--   Р6 (А-5). Импорт — служебное движение воронки (cause = 'import'):
--       перенос базы не рисует сотни новых лидов.
--   Р7 (А-6). Дубль — подсказка импорта, не инвариант: то же ФИО у того же
--       плательщика, архивные — отдельным статусом.
--   Р8 (А-10). Даты — только ISO (ДД.ММ.ГГГГ и серийные даты Excel
--       переводит веб); «сегодня» — в поясе центра.
--   Р9 (А-9). Событие students.imported — только боевое и с created > 0,
--       без персональных данных.
-- =============================================================================

create or replace function public.import_name_key(p text)
  returns text
  language sql
  immutable
  set search_path = ''
as $$
  -- Неразрывный пробел (U+00A0) из Excel — тоже пробел: иначе дубль не узнаётся.
  select nullif(lower(btrim(regexp_replace(coalesce(p, ''), E'[\\s\\u00a0]+', ' ', 'g'))), '');
$$;

comment on function public.import_name_key(text) is
  'Ключ сравнения ФИО при импорте (0118): без регистра и лишних пробелов. Без грантов.';
revoke all on function public.import_name_key(text) from public, anon, authenticated, service_role;

create or replace function public.import_students(
  p_rows         jsonb,
  p_dry_run      boolean default true,
  p_funnel_stage text    default 'active'
)
  returns jsonb
  language plpgsql
  security definer
  set search_path = ''
as $$
declare
  v_center   uuid := public.current_center();
  v_today    date;
  v_total    integer;
  v_results  jsonb := '[]'::jsonb;
  v_created  integer := 0;
  v_row      jsonb;
  v_no       integer;
  v_name     text;
  v_pname    text;
  v_phone    text;
  v_norm     text;
  v_birth    date;
  v_gender   text;
  v_payer    uuid;
  v_found    public.payers;
  v_status   text;
  v_payer_st text;
  v_message  text;
  v_student  uuid;
  v_cabinet  boolean;
  v_existing text;
  v_relation text;
  v_got      public.payers;
  v_got_id   uuid;
begin
  -- А-11: uid → центр → роль → оплата → размер → лок → цикл, и для предпросмотра тоже.
  if auth.uid() is null or v_center is null then
    raise exception 'Требуется авторизация' using errcode = '42501';
  end if;
  if not public.can_front_desk() then
    raise exception 'Недостаточно прав' using errcode = '42501';
  end if;
  if not public.center_writable(v_center) then
    raise exception 'Подписка центра истекла — доступно только чтение. Оплатите тариф в настройках центра'
      using errcode = 'PT402';
  end if;
  if p_dry_run is null then
    raise exception 'Укажите: предпросмотр или загрузка' using errcode = '22023';
  end if;
  -- Центр без тарифа — один отказ, а не ошибка на каждой строке.
  perform public.plan_limit(v_center, 'students');
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'Нет строк для загрузки' using errcode = '22023';
  end if;
  v_total := jsonb_array_length(p_rows);
  if v_total = 0 then
    raise exception 'Нет строк для загрузки' using errcode = '22023';
  end if;
  if p_dry_run and v_total > 500 then
    raise exception 'В файле больше 500 строк — разделите его на части' using errcode = '22023';
  end if;
  if not p_dry_run and v_total > 50 then
    raise exception 'За один раз загружается не больше 50 строк' using errcode = '22023';
  end if;
  if p_funnel_stage is null
     or not exists (select 1 from public.funnel_stages f where f.code = p_funnel_stage)
     or p_funnel_stage = 'completed' then
    raise exception 'Выберите этап воронки для загружаемых учеников' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('students_import:' || v_center::text, 0));
  v_today := public.center_today(v_center);

  -- Р6: служебный переход воронки — как set_funnel_stage (0055).
  perform set_config('logocrm.funnel_cause', 'import', true);
  perform set_config('logocrm.funnel_is_service', 'true', true);

  begin  -- внешний блок: в предпросмотре откатывается целиком (Р2)
    for v_row in select value from jsonb_array_elements(p_rows) loop
      v_no       := case when coalesce(v_row ->> 'row_no', '') ~ '^[0-9]{1,6}$' then (v_row ->> 'row_no')::integer else 0 end;
      v_status   := null;
      v_payer_st := null;
      v_message  := null;
      v_student  := null;
      v_cabinet  := false;
      v_existing := null;
      v_payer    := null;

      begin  -- подтранзакция строки (Р1)
        v_name  := btrim(coalesce(v_row ->> 'full_name', ''));
        v_pname := btrim(coalesce(v_row ->> 'payer_name', ''));
        v_phone := v_row ->> 'payer_phone';

        if v_name = '' then
          raise exception 'Нет ФИО ребёнка' using errcode = '22004';
        end if;

        v_birth := nullif(btrim(coalesce(v_row ->> 'birth_date', '')), '')::date;
        if v_birth is not null and v_birth > v_today then
          raise exception 'Дата рождения в будущем' using errcode = '22023';
        end if;

        v_gender := lower(btrim(coalesce(v_row ->> 'gender', '')));
        v_gender := case
          when v_gender = '' then null
          when v_gender in ('м', 'm', 'муж', 'мужской', 'мальчик', 'male') then 'м'
          when v_gender in ('ж', 'f', 'жен', 'женский', 'девочка', 'female') then 'ж'
          else 'x'
        end;
        if v_gender = 'x' then
          raise exception 'Пол — «м» или «ж»' using errcode = '22023';
        end if;

        -- Плательщик — по телефону. Тот же номер с другим ФИО — конфликт,
        -- пока пользователь не подтвердит «тот же родитель» (Р3): флагом, а
        -- не id — родитель из предыдущей строки файла в предпросмотре откатан.
        v_norm := public.normalize_kg_phone(v_phone);
        if v_norm is null then
          raise exception 'Телефон родителя — в кыргызском формате, например 0700 123 456' using errcode = '22023';
        end if;
        if v_pname = '' then
          raise exception 'Нет ФИО родителя' using errcode = '22004';
        end if;

        v_relation := lower(btrim(replace(coalesce(v_row ->> 'relation', ''), chr(160), ' ')));
        v_relation := case
          when v_relation = '' then null
          when v_relation in ('мама', 'мать', 'mother') then 'мама'
          when v_relation in ('папа', 'отец', 'father') then 'папа'
          when v_relation in ('бабушка', 'баба') then 'бабушка'
          when v_relation in ('дедушка', 'дед') then 'дедушка'
          when v_relation in ('опекун', 'опекунша') then 'опекун'
          when v_relation = 'другое' then 'другое'
          else 'x'
        end;
        if v_relation = 'x' then
          raise exception 'Кем приходится — мама, папа, бабушка, дедушка, опекун или другое' using errcode = '22023';
        end if;

        select * into v_found from public.payers p
         where p.center_id = v_center and p.deleted_at is null
           and public.normalize_kg_phone(p.phone) = v_norm;
        if found then
          if public.import_name_key(v_found.full_name) is distinct from public.import_name_key(v_pname)
             and coalesce((v_row ->> 'confirm_payer')::boolean, false) is not true then
            v_status   := 'payer_conflict';
            v_existing := v_found.full_name;
            v_message  := format('Этот номер уже у родителя «%s» — подтвердите, что это тот же человек, или исправьте номер', v_found.full_name);
          end if;
          v_payer := v_found.id;
        end if;

        if v_payer is not null then
          v_cabinet := exists (
            select 1 from public.memberships m
             where m.center_id = v_center and m.role = 'parent' and m.payer_id = v_payer
          );
        end if;

        if v_status is null and v_payer is not null then
          -- Р7: дубль — подсказка, включая архив.
          select case when s.status = 'archived' then 'archived_duplicate' else 'duplicate' end
            into v_status
            from public.students s
           where s.center_id = v_center and s.payer_id = v_payer and s.deleted_at is null
             and public.import_name_key(s.full_name) = public.import_name_key(v_name)
           order by (s.status = 'archived')
           limit 1;
          if v_status = 'duplicate' then
            v_message := 'Такой ученик у этого родителя уже есть';
          elsif v_status = 'archived_duplicate' then
            v_message := 'Такой ученик есть в архиве — восстановите его карточку';
          end if;
        end if;

        if v_status is null then
          select r.student_id, r.payer_id into v_student, v_got_id
            from public.create_student_with_payer(
              p_full_name       => v_name,
              p_payer_id        => v_payer,
              p_payer_full_name => case when v_payer is null then v_pname end,
              p_payer_phone     => case when v_payer is null then v_phone end,
              p_payer_relation  => case when v_payer is null then v_relation end,
              p_birth_date      => v_birth,
              p_gender          => v_gender,
              p_source          => 'import',
              p_notes           => nullif(btrim(coalesce(v_row ->> 'notes', '')), ''),
              p_funnel_stage    => p_funnel_stage
            ) r;
          -- А-5 ревью: родителя с этим номером могли завести вручную между
          -- нашим поиском и create — тогда ребёнок не уходит молча в чужую семью.
          if v_payer is null then
            select * into v_got from public.payers p where p.id = v_got_id;
            if public.import_name_key(v_got.full_name) is distinct from public.import_name_key(v_pname) then
              raise exception 'Родитель с этим номером только что добавлен другим пользователем — повторите строку'
                using errcode = '22023';
            end if;
          end if;
          v_status   := 'created';
          v_payer_st := case when v_payer is null then 'new' else 'existing' end;
          v_created  := v_created + 1;
        end if;
      exception
        when sqlstate '22004' or sqlstate '22023' or sqlstate '22007' or sqlstate '22008'
          or sqlstate '22P02' or sqlstate '23514' or sqlstate '23505' then
          v_status  := 'error';
          v_student := null;
          v_message := case
            when sqlstate = '23505' and sqlerrm like '%payers_center_phone_uniq%' then
              'Родитель с этим номером только что добавлен другим пользователем — повторите строку'
            when sqlstate in ('22007', '22008') then 'Дата рождения — в формате ДД.ММ.ГГГГ'
            when sqlstate = '22P02' then 'Проверьте данные строки'
            when sqlerrm ~ '[А-Яа-яЁё]' and sqlerrm !~* '(constraint|violates|_uniq|_check)' then sqlerrm
            else 'Проверьте данные строки'
          end;
      end;

      v_results := v_results || jsonb_build_array(jsonb_build_object(
        'row_no',          v_no,
        'status',          v_status,
        'payer',           v_payer_st,
        'parent_cabinet',  v_cabinet,
        'existing_payer',  v_existing,
        'message',         v_message,
        'student_id',      case when p_dry_run then null else v_student end
      ));
    end loop;

    if p_dry_run then
      raise exception using errcode = 'P0117', message = 'import dry run';
    end if;
  exception
    when sqlstate 'P0117' then
      null;  -- предпросмотр: всё созданное откатано, результаты — в переменной
  end;

  perform set_config('logocrm.funnel_cause', '', true);
  perform set_config('logocrm.funnel_is_service', '', true);

  if not p_dry_run and v_created > 0 then
    perform public.emit_event('students.imported',
      jsonb_build_object('center_id', v_center, 'created', v_created), v_center);
  end if;

  return jsonb_build_object('dry_run', p_dry_run, 'created', v_created, 'rows', v_results);
end;
$$;

comment on function public.import_students(jsonb, boolean, text) is
  'Импорт учеников (0118, этап 21): строка → create_student_with_payer в своей подтранзакции; предпросмотр — весь файл одним вызовом с откатом в конце (те же статусы, что загрузка); тот же телефон с другим ФИО родителя — payer_conflict до явного подтверждения. Статусы: created, duplicate, archived_duplicate, payer_conflict, error.';

revoke all on function public.import_students(jsonb, boolean, text) from public, anon, service_role;
grant execute on function public.import_students(jsonb, boolean, text) to authenticated;
