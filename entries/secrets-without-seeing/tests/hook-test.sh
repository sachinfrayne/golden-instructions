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
# Recursive searches read .env without naming it.
expect block Bash '{"command":"grep -r API_TOKEN ."}'
expect block Bash '{"command":"grep -rn API_TOKEN ."}'
expect block Bash '{"command":"grep -inR \"a|b\" src"}'
expect block Bash '{"command":"cd app && /usr/bin/grep --recursive KEY ."}'
expect block Bash '{"command":"X=$(grep -r KEY .)"}'
expect block Bash '{"command":"find . -type d | xargs grep -r KEY"}'
expect block Bash '{"command":"grep -r --include=\"*\" KEY ."}'
expect block Bash '{"command":"grep -r --exclude=.env KEY ."}'
expect block Bash '{"command":"grep -r --exclude=\".env*\" KEY . ; cat .env"}'
expect block Bash '{"command":"rg --hidden KEY"}'
expect block Bash '{"command":"rg -uu KEY"}'
expect block Bash '{"command":"rg -u -u KEY"}'
expect allow Bash '{"command":"grep -r --exclude=\".env*\" KEY ."}'
expect allow Bash '{"command":"grep -rnE \"a|b\" . --exclude='"'.env*'"'"}'
expect allow Bash '{"command":"grep -rn --include=\"*.py\" KEY ."}'
expect allow Bash '{"command":"grep -rn --include \"*.py\" KEY ."}'
expect allow Bash '{"command":"grep -n KEY src/app.py"}'
expect allow Bash '{"command":"grep -e -r notes.txt"}'
expect allow Bash '{"command":"ps aux | grep server"}'
expect allow Bash '{"command":"git grep KEY"}'
expect allow Bash '{"command":"git commit -m \"block grep -r KEY .\""}'
expect allow Bash '{"command":"rg KEY"}'
expect allow Bash '{"command":"rg -u KEY"}'
expect allow Bash '{"command":"rg --hidden -g '"'!.env*'"' KEY"}'
expect allow Bash '{"command":"cat .env.example"}'
expect allow Bash '{"command":"cp .env.example .env.example.bak"}'
expect allow Bash '{"command":"./examples/bash/use-secret.sh bearer"}'
expect allow Bash '{"command":"echo $ENV_FILE"}'
expect allow Bash '{"command":"python3 -m venv .venv"}'

exit $fail
