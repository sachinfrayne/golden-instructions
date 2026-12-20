#!/usr/bin/env bash
# Variables are set by name (printf -v) and read by name (${!1}):
# shellcheck disable=SC2034,SC2154
# Uses secrets from a .env file in an API call without ever printing them.
# Key names may be printed. Values never are.
#
#   ./use-secret.sh          basic auth with USERNAME and PASSWORD
#   ./use-secret.sh bearer   "Authorization: Bearer" header with API_TOKEN
#
# Overrides: ENV_FILE (default: ../.env), API_URL (default: a fake .invalid
# address that never resolves, so nothing leaves the machine).
#
# Never run this with `bash -x` or `set -x`: tracing prints every expanded value.
set -euo pipefail

MODE="${1:-basic}"
ENV_FILE="${ENV_FILE:-$(cd "$(dirname "$0")/.." && pwd)/.env}"
API_URL="${API_URL:-https://api.example.invalid/login}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "No .env at $ENV_FILE. Copy .env.example to .env and fill it in." >&2
  exit 1
fi

KEY_RE='^[[:space:]]*(export[[:space:]]+)?([A-Za-z_][A-Za-z0-9_]*)[[:space:]]*=(.*)$'

# 1. List the key names, so the caller knows what exists. Values are not kept.
list_keys() {
  local line keys=()
  while IFS= read -r line || [[ -n $line ]]; do
    [[ $line =~ $KEY_RE ]] && keys+=("${BASH_REMATCH[2]}")
  done <"$ENV_FILE"
  echo "Keys found in .env: ${keys[*]:-(none)}"
}

# 2. load KEY: copy one value into the variable SECRET_<KEY>. Prints nothing.
#    Only keys the script asks for are loaded, under a SECRET_ prefix, so a key
#    named PATH, IFS or BASH_ENV in the file can never change how this runs.
#    Handles `export KEY=`, CRLF line endings and surrounding quotes.
load() {
  local want=$1 line value="" found=0
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line%$'\r'}
    [[ $line =~ $KEY_RE && ${BASH_REMATCH[2]} == "$want" ]] || continue
    value=${BASH_REMATCH[3]}
    value=${value#"${value%%[![:space:]]*}"}  # trim leading space
    value=${value%"${value##*[![:space:]]}"}  # trim trailing space
    if [[ $value =~ ^\"(.*)\"$ || $value =~ ^\'(.*)\'$ ]]; then
      value=${BASH_REMATCH[1]}
    fi
    found=1
    break
  done <"$ENV_FILE"
  if ((!found)) || [[ -z $value ]]; then
    echo "$want is missing or empty in .env" >&2
    exit 1
  fi
  printf -v "SECRET_$want" '%s' "$value"
}

# 3. cfg_quote IN OUT: escape a value for a double-quoted curl config string
#    (backslash and double quote), into variable OUT. Prints nothing.
cfg_quote() {
  local s=${!1}
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  printf -v "$2" '"%s"' "$s"
}

list_keys

# 4. Make the call. Credentials reach curl as a config file on stdin (-K -),
#    never as arguments, so they don't appear in `ps` or shell history.
#    printf is a bash builtin, so it doesn't show in `ps` either.
#    curl's stderr is dropped because a config parse error can echo the line.
case "$MODE" in
  basic)
    load USERNAME
    load PASSWORD
    SECRET_USERPASS="$SECRET_USERNAME:$SECRET_PASSWORD"
    cfg_quote SECRET_USERPASS q
    used="basic auth from USERNAME, PASSWORD"
    status=$(printf 'user = %s\n' "$q" |
      curl -sS -o /dev/null -w '%{http_code}' -K - "$API_URL" 2>/dev/null) || status="no response"
    ;;
  bearer)
    load API_TOKEN
    SECRET_HEADER="Authorization: Bearer $SECRET_API_TOKEN"
    cfg_quote SECRET_HEADER q
    used="bearer token from API_TOKEN"
    status=$(printf 'header = %s\n' "$q" |
      curl -sS -o /dev/null -w '%{http_code}' -K - "$API_URL" 2>/dev/null) || status="no response"
    ;;
  *)
    echo "Usage: $0 [basic|bearer]" >&2
    exit 2
    ;;
esac

# 5. Report. Names and status only.
echo "Called $API_URL with $used. Result: $status"
