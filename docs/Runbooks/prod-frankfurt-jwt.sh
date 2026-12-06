#!/usr/bin/env bash
# Сервисные JWT для нового prod-проекта (logocrm-prod-eu) — часть 1, шаг 7
# docs/Runbooks/prod-frankfurt.md.
#
# Выпускает два токена, подписанных legacy JWT secret (HS256) нового проекта:
#   bot_worker      — SUPABASE_BOT_JWT бота и JWT в учётных данных n8n;
#   public_booking  — SUPABASE_BOOKING_JWT сайта (публичная запись).
# Затем проверяет, что новый проект их принимает: вызывает функции только на
# чтение и печатает лишь HTTP-коды — сами токены на экран не выводятся.
#
# Секрет спрашивается в терминале и никуда не пишется. Токены сохраняются в
# ~/.logocrm-eu-tokens (доступ только владельцу) — оттуда их вписывать в
# Vercel, Railway и n8n в ночь переключения.
#
# Где взять секрет: Supabase → logocrm-prod-eu → Project Settings → JWT Keys →
# Legacy JWT Secret → Reveal.
# Где взять publishable key: Project Settings → API Keys (sb_publishable_…).
# Запуск из корня репозитория:  bash docs/Runbooks/prod-frankfurt-jwt.sh
set -euo pipefail

NEW_REF=riadzfqcusxnlysvroge
URL="https://$NEW_REF.supabase.co"
OUT="$HOME/.logocrm-eu-tokens"

ask() {
  local v=""
  while [ -z "$v" ]; do
    read -rsp "$1" v; echo >&2
    [ -n "$v" ] || echo "Пусто — введите ещё раз (вставка: Cmd+V, затем Enter)." >&2
  done
  printf '%s' "$v"
}
# Секрет из файла (SECRET_FILE=~/.logocrm-hs256-secret) — без буфера и ручной
# вставки: 6.12 ручной ввод дважды дал не тот секрет.
if [ -n "${SECRET_FILE:-}" ] && [ -s "$SECRET_FILE" ]; then
  SECRET=$(tr -d '\n' < "$SECRET_FILE")
else
  SECRET=$(ask "Общий секрет HS256 нового проекта (legacy или свой из JWT Keys): ")
fi
# kid — для своего ключа из JWT Keys (Key ID на странице ключа); для legacy — пусто.
read -rp "Key ID (kid) своего ключа, для legacy — Enter: " KID
PUB=$(ask "Publishable key нового проекта (sb_publishable_…): ")
echo "Получено: секрет ${#SECRET} символов, ключ ${#PUB} символов."

# HS256 без сторонних пакетов: секрет — через переменную окружения, не аргумент.
# $1 роль, $2 как трактовать секрет: raw — байты строки (legacy), b64 / b64url —
# строка как base64 (так дашборд может хранить свой shared secret), $3 kid: yes/no.
mint() {
  JWT_SECRET="$SECRET" JWT_KID="$KID" python3 -I - "$1" "$2" "$3" <<'PY'
import base64, hashlib, hmac, json, os, sys, time
b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()
role, mode, use_kid = sys.argv[1], sys.argv[2], sys.argv[3] == "yes"
sec = os.environ["JWT_SECRET"]
pad = "=" * (-len(sec) % 4)
try:
    key = {"raw": lambda: sec.encode(),
           "b64": lambda: base64.b64decode(sec + pad, validate=True),
           "b64url": lambda: base64.urlsafe_b64decode(sec + pad)}[mode]()
except Exception:
    sys.exit(1)
now = int(time.time())
hdr = {"alg": "HS256", "typ": "JWT"}
if use_kid and os.environ.get("JWT_KID"): hdr["kid"] = os.environ["JWT_KID"]
head = b64(json.dumps(hdr, separators=(",", ":")).encode())
body = b64(json.dumps({"iss": "supabase", "role": role, "iat": now,
                       "exp": now + 10 * 365 * 24 * 3600}, separators=(",", ":")).encode())
sig = hmac.new(key, f"{head}.{body}".encode(), hashlib.sha256).digest()
print(f"{head}.{body}.{b64(sig)}")
PY
}

# Код ответа без тела; токен — через заголовок из stdin, не в аргументах curl.
call() { # $1 apikey, $2 bearer, $3 функция, $4 json
  printf 'apikey: %s\nAuthorization: Bearer %s\n' "$1" "$2" |
    curl -s -o /dev/null -w '%{http_code}' -H @- -H 'Content-Type: application/json' \
      -X POST "$URL/rest/v1/rpc/$3" -d "$4"
}

# Подбор: какой вариант подписи принимает проект (бот: 400 = принят, 401 = нет).
MODE=""; USEKID=""
for m in raw b64 b64url; do
  for k in yes no; do
    T=$(mint bot_worker "$m" "$k") || continue
    c=$(call "$PUB" "$T" event_messages '{"p_event_id":0}')
    echo "вариант $m, kid=$k: $c"
    if [ "$c" != "401" ]; then MODE=$m; USEKID=$k; break 2; fi
  done
done
[ -n "$MODE" ] || { unset SECRET; echo "Ни один вариант не принят — токены НЕ перезаписаны. Напишите помощнику."; exit 1; }

BOT=$(mint bot_worker "$MODE" "$USEKID")
BOOK=$(mint public_booking "$MODE" "$USEKID")
unset SECRET

umask 077
cat > "$OUT" <<EOF
# logocrm-prod-eu ($NEW_REF), выпущены $(date '+%Y-%m-%d %H:%M'), подпись: $MODE, kid=$USEKID
SUPABASE_BOT_JWT=$BOT
SUPABASE_BOOKING_JWT=$BOOK
EOF
echo "Токены сохранены в $OUT (вариант $MODE, kid=$USEKID)"

echo "== Проверка (запись 200, бот 400 «Событие не найдено» = токен принят; 401 — не принят)"
echo "бот  (apikey = publishable, как у бота):  $(call "$PUB" "$BOT" event_messages '{"p_event_id":0}')"
echo "старый способ n8n (apikey = JWT), ждём 401: $(call "$BOT" "$BOT" event_messages '{"p_event_id":0}')"
echo "запись (public_booking):                 $(call "$PUB" "$BOOK" booking_center_info '{"p_slug":"__nonexistent__"}')"
echo "контроль: случайная подпись (ждём 401):  $(call "$PUB" "${BOT%.*}.AAAA" event_messages '{"p_event_id":0}')"
echo "Напишите помощнику коды из четырёх строк выше."
