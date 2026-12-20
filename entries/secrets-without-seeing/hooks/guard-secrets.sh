#!/usr/bin/env bash
# PreToolUse hook: stop Claude from opening .env files directly.
#
# Blocks (exit 2, reason on stderr, which Claude sees):
#   - Read, Edit, Write, MultiEdit, NotebookEdit, Grep on a .env file
#   - Bash commands that name a .env file (cat .env, source .env, grep X .env.local)
# Allows:
#   - .env.example, .env.sample, .env.template, .env.dist (fake values by convention)
#   - scripts that find the .env themselves, so the command line never names it
#
# This catches accidents, not a determined agent: `python -c "open('.e'+'nv')"`
# gets through. See the entry README, "Limits".
set -uo pipefail

if ! command -v jq >/dev/null 2>&1; then
  echo "secrets-without-seeing: jq is not installed, so the .env guard is OFF." >&2
  exit 1 # non-blocking: tell the user, don't break every tool call
fi

input=$(cat)
tool=$(jq -r '.tool_name // ""' <<<"$input")

# A .env name: ".env" or ".env.<suffix>", as a whole path component.
SAFE_SUFFIX='(example|sample|template|dist)'
is_secret_path() {
  local base=${1##*/}
  [[ $base =~ ^\.env(\..+)?$ ]] || return 1
  [[ $base =~ ^\.env\.$SAFE_SUFFIX(\..*)?$ ]] && return 1
  return 0
}

block() {
  echo "Blocked by secrets-without-seeing: $1" >&2
  echo "Don't read .env files. Run a script that loads the values itself and prints only key names and results. See the secrets-without-seeing skill." >&2
  exit 2
}

case "$tool" in
  Read | Edit | Write | MultiEdit | NotebookEdit)
    path=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$input")
    is_secret_path "$path" && block "$tool on $path"
    ;;
  Grep)
    path=$(jq -r '.tool_input.path // ""' <<<"$input")
    glob=$(jq -r '.tool_input.glob // ""' <<<"$input")
    { is_secret_path "$path" || [[ $glob == *.env* && $glob != *.env.example* ]]; } &&
      block "Grep over a .env file"
    ;;
  Bash)
    cmd=$(jq -r '.tool_input.command // ""' <<<"$input")
    # Every ".env" token in the command, with any suffix, as a path component.
    while IFS= read -r tok; do
      [[ -z $tok ]] && continue
      is_secret_path "$tok" && block "the command names $tok"
    done < <(grep -oE '(^|[^A-Za-z0-9_.-])\.env(\.[A-Za-z0-9_.-]+)?' <<<"$cmd" |
      sed -E 's/^[^.]//')
    # Globs that would expand to a .env file.
    if grep -qE '(^|[^A-Za-z0-9_.-])\.env?[*?[]|\.e[*?]' <<<"$cmd"; then
      block "the command uses a glob that can match .env"
    fi
    ;;
esac

exit 0
