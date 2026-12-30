#!/usr/bin/env bash
# Asks a project how the night of automatic reminders went
# (public.reminder_jobs_status()) and prints one line. Run by
# .github/workflows/check-reminder-night.yml. Exits 0 only when there is nothing
# to do. The log is public, so the address and the key are never printed: curl
# stays silent about its own errors.
set -euo pipefail

if [ -z "${SUPABASE_URL:-}" ] || [ -z "${SUPABASE_PUBLISHABLE_KEY:-}" ]; then
  echo "Not configured; nothing to check."
  exit 0
fi

body_file=$(mktemp)
trap 'rm -f "$body_file"' EXIT

# --retry-all-errors: a refused connection or an unknown host is retried too.
if ! code=$(curl -s --retry 3 --retry-all-errors --max-time 30 --retry-max-time 90 \
  -o "$body_file" -w '%{http_code}' -X POST \
  "$SUPABASE_URL/rest/v1/rpc/reminder_jobs_status" \
  -H "apikey: $SUPABASE_PUBLISHABLE_KEY" -H "Authorization: Bearer $SUPABASE_PUBLISHABLE_KEY" \
  -H "Content-Type: application/json" -d '{}'); then
  echo "The project did not answer after 3 retries."
  exit 1
fi
body=$(<"$body_file")

# The answer is one JSON string; any other body is not printed.
text_pattern='^"([^"\\[:cntrl:]]+)"$'
if [ "$code" = 200 ] && [[ $body =~ $text_pattern ]]; then
  status=${BASH_REMATCH[1]}
  echo "$status"
  [ "$status" = "ok" ] || [ "$status" = "not set up" ]
elif [ "$code" = 404 ] && grep -q '"code":"PGRST202"' <<<"$body"; then
  echo "reminder_jobs_status() is not deployed yet; nothing to check."
else
  echo "HTTP $code"
  exit 1
fi
