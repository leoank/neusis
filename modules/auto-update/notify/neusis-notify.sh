# neusis-notify, `neusis notify` — send one alert to ntfy and by email (Postmark).
#
#   neusis notify [--env-file FILE] [--title T] [--priority P] [--tags a,b]
#                 [--no-email | [--email-subject S] [--email-text FILE] [--email-html FILE]]
#                 MESSAGE
#
# The email is MESSAGE under the title T, or what the --email options give instead of them; ntfy
# always gets T and MESSAGE.
#
# Channels are configured from the environment, or from a FILE of NAME=value lines, which is read
# and never run: a line that is none is skipped, and named by its number, since it may be a secret.
#   ntfy   NTFY_TOPIC (required), NTFY_URL (default https://ntfy.sh),
#          NTFY_TOKEN (optional bearer token)
#   email  POSTMARK_API_KEY (a Postmark server token), ALERT_FROM,
#          ALERT_TO (comma-separated),
#          POSTMARK_URL (default https://api.postmarkapp.com/email)
# A channel whose settings are missing is skipped. Exits non-zero when
# no channel is configured or every configured channel failed.

help() {
  cat <<'EOF'
Send one alert to ntfy and by email.

usage: neusis notify [--env-file FILE] [--title T] [--priority P] [--tags a,b]
                     [--no-email | [--email-subject S] [--email-text FILE] [--email-html FILE]]
                     MESSAGE
EOF
}
usage() {
  help >&2
  exit 2
}

read_env_file() {
  local line value n=0
  while IFS= read -r line || [ -n "$line" ]; do
    n=$((n + 1))
    [[ $line =~ ^[[:space:]]*(#|$) ]] && continue
    if ! [[ $line =~ ^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)=[[:space:]]*(.*)$ ]]; then
      echo "neusis notify: $1: line $n is not NAME=value, skipped" >&2
      continue
    fi
    value="${BASH_REMATCH[3]}"
    value="${value%"${value##*[![:space:]]}"}"
    case "$value" in
      \"*\" | \'*\') [ ${#value} -lt 2 ] || value="${value:1:${#value}-2}" ;;
    esac
    export "${BASH_REMATCH[2]}=$value"
  done <"$1"
}

title="neusis"
priority="default"
tags=""
email=1
subject=""
text_file=""
html_file=/dev/null
while [ $# -gt 0 ]; do
  case "$1" in
    --env-file)
      read_env_file "$2"
      shift 2
      ;;
    --title) title="$2"; shift 2 ;;
    --priority) priority="$2"; shift 2 ;;
    --tags) tags="$2"; shift 2 ;;
    --no-email) email=0; shift ;;
    --email-subject) subject="$2"; shift 2 ;;
    --email-text) text_file="$2"; shift 2 ;;
    --email-html) html_file="$2"; shift 2 ;;
    -h | --help) help; exit 0 ;;
    --) shift; break ;;
    -*) echo "neusis notify: unknown option $1" >&2; usage ;;
    *) break ;;
  esac
done
[ $# -eq 1 ] || usage
message="$1"

case "$priority" in
  min | low | default | high | urgent) ;;
  *) echo "neusis notify: --priority must be min, low, default, high or urgent" >&2; exit 2 ;;
esac

for file in "${text_file:-/dev/null}" "$html_file"; do
  [ -r "$file" ] || { echo "neusis notify: cannot read $file" >&2; exit 2; }
done

tried=0
sent=0

if [ -n "${NTFY_TOPIC:-}" ]; then
  tried=$((tried + 1))
  auth=()
  if [ -n "${NTFY_TOKEN:-}" ]; then
    auth=(-H "Authorization: Bearer $NTFY_TOKEN")
  fi
  if curl -fsS --max-time 30 -o /dev/null \
    -H "Title: $title" -H "Priority: $priority" -H "Tags: $tags" \
    "${auth[@]}" --data-binary "$message" \
    "${NTFY_URL:-https://ntfy.sh}/$NTFY_TOPIC"; then
    sent=$((sent + 1))
  else
    echo "neusis notify: ntfy failed" >&2
  fi
fi

if [ "$email" = 1 ] && [ -n "${POSTMARK_API_KEY:-}" ] && [ -n "${ALERT_FROM:-}" ] && [ -n "${ALERT_TO:-}" ]; then
  tried=$((tried + 1))
  text=(--arg text "$message")
  [ -z "$text_file" ] || text=(--rawfile text "$text_file")
  body=$(jq -n \
    --arg from "$ALERT_FROM" --arg to "$ALERT_TO" --arg subject "${subject:-$title}" \
    "${text[@]}" --rawfile html "$html_file" \
    '{
      From: "neusis <\($from)>",
      To: ($to | split(",") | map(gsub("^ +| +$"; "")) | join(", ")),
      Subject: $subject,
      TextBody: $text,
      MessageStream: "outbound"
    } + if $html == "" then {} else { HtmlBody: $html } end')
  if curl -fsS --max-time 30 -o /dev/null \
    -H "X-Postmark-Server-Token: $POSTMARK_API_KEY" \
    -H "Accept: application/json" -H "Content-Type: application/json" \
    --data-binary @- "${POSTMARK_URL:-https://api.postmarkapp.com/email}" < <(printf '%s' "$body"); then
    sent=$((sent + 1))
  else
    echo "neusis notify: email failed" >&2
  fi
fi

if [ "$tried" = 0 ]; then
  echo "neusis notify: no channel configured (NTFY_TOPIC, or POSTMARK_API_KEY + ALERT_FROM + ALERT_TO)" >&2
  exit 1
fi
[ "$sent" -gt 0 ]
