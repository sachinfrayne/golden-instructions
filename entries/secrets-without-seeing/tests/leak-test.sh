#!/usr/bin/env bash
# Runs the .env examples against a local fake API using canary values, then checks:
#   1. the API received exactly the right credentials (escaping and parsing work,
#      and a hostile PATH= key in the file didn't hijack curl), and
#   2. no canary value appears anywhere in the scripts' stdout or stderr.
# Never touches a real .env: everything lives in a temp dir.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
EX="$HERE/../examples"
TMP=$(mktemp -d)
trap 'kill "${SERVER_PID:-}" 2>/dev/null || true; rm -rf "$TMP"' EXIT

CANARY_USER='canary-user-7f3a'
CANARY_PASS='canary-P@ss"quote\back slash'
CANARY_TOKEN='canary-token-9b2c'

# CRLF line endings, export prefix, single and double quotes, a comment, and a
# key that would break the script if it were ever loaded.
printf '%s\r\n' \
  '# test file' \
  "export USERNAME=$CANARY_USER" \
  "PASSWORD='$CANARY_PASS'" \
  "API_TOKEN=\"$CANARY_TOKEN\"" \
  'PATH=/nonexistent' \
  'BASH_ENV=/nonexistent/evil.sh' >"$TMP/.env"

python3 -I "$HERE/fake_api.py" 0 "$TMP/port" "$TMP/auth.log" &
SERVER_PID=$!
for _ in $(seq 50); do [[ -s $TMP/port ]] && break; sleep 0.1; done
URL="http://127.0.0.1:$(cat "$TMP/port")/login"

fail=0
check() { # name, expected header, command...
  local name=$1 want=$2 out bad=0
  shift 2
  : >"$TMP/auth.log"
  out=$(ENV_FILE="$TMP/.env" API_URL="$URL" "$@" 2>&1) || {
    echo "FAIL $name: exited non-zero"
    bad=1
  }
  if [[ $out != *"Result: 200" ]]; then
    echo "FAIL $name: expected 'Result: 200' at the end of the output"
    bad=1
  fi
  if [[ "$(cat "$TMP/auth.log")" != "$want" ]]; then
    echo "FAIL $name: server got the wrong Authorization header"
    bad=1
  fi
  # The raw values, the generic canary prefix, and the encoded header value.
  for canary in "$CANARY_USER" "$CANARY_PASS" "$CANARY_TOKEN" canary- "${want#* }"; do
    if grep -qF -- "$canary" <<<"$out"; then
      echo "FAIL $name: output contains a secret"
      bad=1
    fi
  done
  if ((bad)); then fail=1; else echo "ok   $name"; fi
}

BASIC="Basic $(printf '%s:%s' "$CANARY_USER" "$CANARY_PASS" | base64 | tr -d '\n')"
BEARER="Bearer $CANARY_TOKEN"

check "bash basic" "$BASIC" bash "$EX/bash/use-secret.sh" basic
check "bash bearer" "$BEARER" bash "$EX/bash/use-secret.sh" bearer
check "python basic" "$BASIC" python3 -I "$EX/python/use_secret.py" basic
check "python bearer" "$BEARER" python3 -I "$EX/python/use_secret.py" bearer

exit $fail
