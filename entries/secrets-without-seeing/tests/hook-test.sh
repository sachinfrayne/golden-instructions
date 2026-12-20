#!/usr/bin/env bash
# The $ in the sample commands is meant literally.
# shellcheck disable=SC2016
# Feeds the PreToolUse hook sample tool calls and checks which ones it blocks.
set -uo pipefail

HOOK="$(cd "$(dirname "$0")/.." && pwd)/hooks/guard-secrets.sh"
fail=0

expect() { # block|allow, tool, json tool_input
  local want=$1 tool=$2 input=$3 code
  jq -n --arg t "$tool" --argjson i "$input" '{tool_name: $t, tool_input: $i}' |
    bash "$HOOK" 2>/dev/null
  code=$?
  local got=allow
  [[ $code == 2 ]] && got=block
  if [[ $got == "$want" ]]; then
    echo "ok   $want  $tool $input"
  else
    echo "FAIL expected $want, got $got (exit $code): $tool $input"
    fail=1
  fi
}

expect block Read '{"file_path":"/p/.env"}'
expect block Read '{"file_path":"/p/sub/.env.local"}'
expect block Edit '{"file_path":"/p/.env.production"}'
expect block Write '{"file_path":".env"}'
expect allow Read '{"file_path":"/p/.env.example"}'
expect allow Read '{"file_path":"/p/settings.env.md"}'
expect allow Read '{"file_path":"/p/README.md"}'
expect block Grep '{"pattern":"KEY","path":"/p/.env"}'
expect block Grep '{"pattern":"KEY","glob":".env*"}'
expect allow Grep '{"pattern":"KEY","path":"/p/src"}'

expect block Bash '{"command":"cat .env"}'
expect block Bash '{"command":"cat ./config/.env.local"}'
expect block Bash '{"command":"source .env && run"}'
expect block Bash '{"command":"export $(cat .env | xargs)"}'
expect block Bash '{"command":"grep TOKEN .env"}'
expect block Bash '{"command":"cat .en*"}'
expect block Bash '{"command":"head .envrc"}'
expect allow Bash '{"command":"cat .env.example"}'
expect allow Bash '{"command":"cp .env.example .env.example.bak"}'
expect allow Bash '{"command":"./examples/bash/use-secret.sh bearer"}'
expect allow Bash '{"command":"echo $ENV_FILE"}'
expect allow Bash '{"command":"python3 -m venv .venv"}'

exit $fail
