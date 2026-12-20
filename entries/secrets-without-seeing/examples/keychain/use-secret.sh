#!/usr/bin/env bash
# Same pattern with no .env at all: the token lives in the OS secret store
# and goes straight from there into curl. Nothing in the project folder for
# anyone (or any agent) to open.
#
# One-time setup, done by you, not by Claude (each prompts for the value):
#   macOS:  security add-generic-password -s golden-instructions-demo -a "$USER" -w
#   Linux:  secret-tool store --label=golden-instructions-demo service golden-instructions-demo
#
# Then:     ./use-secret.sh
#
# Other stores work the same way, for example 1Password:
#   op read "op://Private/demo/token"      (value to stdout, pipe it, never print it)
#   op run --env-file=.env.tpl -- ./app    (.env.tpl holds op:// references, not values)
#
# Never run this with `bash -x` or `set -x`: tracing prints every expanded value.
set -euo pipefail

SERVICE="${SERVICE:-golden-instructions-demo}"
API_URL="${API_URL:-https://api.example.invalid/login}"

read_token() {
  case "$(uname -s)" in
    Darwin) security find-generic-password -s "$SERVICE" -w 2>/dev/null ;;
    Linux) secret-tool lookup service "$SERVICE" 2>/dev/null ;;
    *) return 1 ;;
  esac
}

# Capture into a variable. Nothing is printed. A missing entry is reported by
# name only.
if ! SECRET_TOKEN=$(read_token) || [[ -z $SECRET_TOKEN ]]; then
  echo "No secret named '$SERVICE' in the OS secret store. See the setup lines at the top of this script." >&2
  exit 1
fi

s=${SECRET_TOKEN//\\/\\\\}
s=${s//\"/\\\"}
status=$(printf 'header = "Authorization: Bearer %s"\n' "$s" |
  curl -sS -o /dev/null -w '%{http_code}' -K - "$API_URL" 2>/dev/null) || status="no response"

echo "Called $API_URL with the bearer token from secret store entry '$SERVICE'. Result: $status"
