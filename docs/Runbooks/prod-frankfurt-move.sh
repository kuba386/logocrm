#!/usr/bin/env bash
# Перенос prod из Мумбаи во Франкфурт — docs/Runbooks/prod-frankfurt.md.
#
# Повторяемый: каждый запуск заново очищает данные в новой базе и грузит их
# из старой. Пробный и боевой перенос — один и тот же запуск.
#
#   1. Схема — нашими миграциями (supabase db push), как Deploy production.
#   2. Данные — pg_dump --data-only: схема public целиком и из auth только
#      users и identities (сессии не переносятся — все входят заново).
#   3. Загрузка — одной транзакцией с session_replication_role = replica:
#      триггеры не срабатывают, журнал аудита, очередь событий и
#      денормализованные таблицы переносятся как есть. Ошибка — откат целиком.
#
# Пароли спрашиваются в терминале и никуда не пишутся. Дамп лежит во
# временной папке с доступом только владельцу и удаляется в конце.
# Запуск из корня репозитория:  bash docs/Runbooks/prod-frankfurt-move.sh
set -euo pipefail

PG=/usr/local/opt/libpq/bin
OLD_REF=vlsnfuhmozkywbovkazc
OLD_HOST=aws-0-ap-south-1.pooler.supabase.com
NEW_REF=riadzfqcusxnlysvroge
NEW_HOST=aws-1-eu-central-1.pooler.supabase.com

[ -x "$PG/pg_dump" ] || { echo "Нет $PG/pg_dump: brew install libpq"; exit 1; }
[ -d packages/db/supabase/migrations ] || { echo "Запускайте из корня репозитория"; exit 1; }

ask() {
  local v=""
  while [ -z "$v" ]; do
    read -rsp "$1" v; echo >&2
    [ -n "$v" ] || echo "Пустой пароль — введите ещё раз (вставка: Cmd+V, затем Enter)." >&2
  done
  printf '%s' "$v"
}
OLD_PW=$(ask "Пароль базы СТАРОГО prod (logocrm-prod, Мумбаи): ")
NEW_PW=$(ask "Пароль базы НОВОГО prod (logocrm-prod-eu, Франкфурт): ")
echo "Пароли получены: ${#OLD_PW} и ${#NEW_PW} символов."

enc() { python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe=""))' "$1"; }
OLD_URL="postgresql://postgres.$OLD_REF:$(enc "$OLD_PW")@$OLD_HOST:5432/postgres?sslmode=require"
NEW_URL="postgresql://postgres.$NEW_REF:$(enc "$NEW_PW")@$NEW_HOST:5432/postgres?sslmode=require"
unset OLD_PW NEW_PW

umask 077
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "== 1/4 Проверка подключения"
"$PG/psql" "$OLD_URL" -w -Atqc "select 'старый: ' || current_setting('server_version')" \
  || { echo "Старый проект не принял пароль. Сбросьте его: Database → Settings старого проекта."; exit 1; }
"$PG/psql" "$NEW_URL" -w -Atqc "select 'новый: '  || current_setting('server_version')" \
  || { echo "Новый проект не принял пароль. Сбросьте его: Database → Settings нового проекта."; exit 1; }

echo "== 2/4 Схема нового проекта — миграции"
(cd packages/db && npx supabase db push --db-url "$NEW_URL" --include-all --yes)

echo "== 3/4 Дамп данных старого проекта"
"$PG/pg_dump" "$OLD_URL" -w --data-only --no-owner --no-privileges --schema=public -f "$TMP/public.sql"
"$PG/pg_dump" "$OLD_URL" -w --data-only --no-owner --no-privileges \
  --table=auth.users --table=auth.identities -f "$TMP/auth.sql"
echo "дамп: $(du -sh "$TMP" | cut -f1)"

echo "== 4/4 Загрузка в новый проект (одна транзакция)"
cat > "$TMP/load.sql" <<'SQL'
\set ON_ERROR_STOP on
set session_replication_role = replica;
do $$
declare r record;
begin
  for r in select tablename from pg_tables where schemaname = 'public' loop
    execute format('truncate table public.%I cascade', r.tablename);
  end loop;
end $$;
delete from auth.identities;
delete from auth.users;
\i auth.sql
\i public.sql
SQL
(cd "$TMP" && "$PG/psql" "$NEW_URL" -w -q -v ON_ERROR_STOP=1 --single-transaction -f load.sql >/dev/null)

echo "Готово. Напишите помощнику «перенёс» — он сверит обе базы."
