#!/usr/bin/env bash
# PreToolUse hook: stop Claude from opening .env files directly.
#
# Blocks (exit 2, reason on stderr, which Claude sees):
#   - Read, Edit, Write, MultiEdit, NotebookEdit, Grep on a .env file
#   - Bash commands that name a .env file (cat .env, source .env, grep X .env.local)
#   - recursive searches that would read one on the way (grep -r X ., rg --hidden X)
# Allows:
#   - .env.example, .env.sample, .env.template, .env.dist (fake values by convention)
#   - scripts that find the .env themselves, so the command line never names it
#   - recursive searches that skip .env files (grep -r --exclude='.env*' X .)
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

# Splits a shell command into words, one per line. Quotes are removed, and a
# lone \001 marks the end of each simple command (; | & newline and brackets).
split_words() {
  awk '
    function flush() { if (has) print w; w = ""; has = 0 }
    { text = text $0 "\n" }
    END {
      n = length(text); q = ""
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1)
        if (q != "") {
          if (c == q) q = ""
          else if (c == "\\" && q == "\"") { i++; w = w substr(text, i, 1) }
          else w = w (c == "\n" ? " " : c)
        }
        else if (c == "\"" || c == "\047") { q = c; has = 1 }
        else if (c == "\\") {
          i++; c = substr(text, i, 1)
          if (c != "\n") { w = w c; has = 1 }
        }
        else if (c == " " || c == "\t") flush()
        else if (index(";|&\n()`", c)) { flush(); print "\001" }
        else { w = w c; has = 1 }
      }
      flush(); print "\001"
    }'
}

# matches_any NAME GLOBS: GLOBS is newline-separated. {a,b} is not expanded.
matches_any() {
  local glob
  while IFS= read -r glob; do
    # shellcheck disable=SC2053 # the right side is meant to be a glob
    [[ -n $glob && $1 == $glob ]] && return 0
  done <<<"$2"
  return 1
}

# reads_env WORD...: true if this simple command is a recursive grep, or an rg
# that includes hidden files, and its include and exclude globs let a .env in.
reads_env() {
  local prog="" word next="" recursive=0 unrestricted=0 include="" exclude="" name
  for word in "$@"; do
    if [[ -z $prog ]]; then
      case "${word##*/}" in
        grep | egrep | fgrep | ggrep) prog="grep" ;;
        rg) prog="rg" ;;
        # Words that can come before the real command.
        *=* | -* | sudo | env | command | time | nice | xargs | if | while | then | do | else | ! | "{") ;;
        *) return 1 ;;
      esac
      continue
    fi
    # Turn "--include GLOB" and "-g GLOB" into the one-word form.
    if [[ -n $next ]]; then
      word="$next=$word"
      next=""
    fi
    case "$prog $word" in
      *" --") break ;;
      "grep --include" | "grep --exclude" | "rg --glob") next=$word ;;
      "rg -g") next=--glob ;;
      *" -"[efmABC]) next=value ;; # the next word is a value, not a flag
      "grep --include="*) include+="${word#*=}"$'\n' ;;
      "grep --exclude="*) exclude+="${word#*=}"$'\n' ;;
      "rg --glob=!"*) exclude+="${word#*=!}"$'\n' ;;
      "rg --glob="*) include+="${word#*=}"$'\n' ;;
      "rg -g!"*) exclude+="${word#-g!}"$'\n' ;;
      "rg -g"*) include+="${word#-g}"$'\n' ;;
      "grep --recursive" | "grep --dereference-recursive" | "grep --directories=recurse") recursive=1 ;;
      "rg --hidden") recursive=1 ;;
      "rg --unrestricted") unrestricted=$((unrestricted + 1)) ;;
      *" --"*) ;;
      # Short flags can be combined (-rn). Stop at one that takes a value (-e).
      "grep -"*) [[ $word =~ ^-[^efmABCdD]*[rR] || $word == -drecurse ]] && recursive=1 ;;
      "rg -"*)
        [[ $word =~ ^-[^efmABCgtTrjME]*\. ]] && recursive=1
        [[ $word =~ ^-[a-zA-Z]*(u+)$ ]] && word=${word//[^u]/} && unrestricted=$((unrestricted + ${#word}))
        ;;
    esac
  done
  # rg skips hidden files until it gets --hidden, -. or a second -u.
  ((recursive || unrestricted >= 2)) || return 1
  for name in .env .env.local .env.production .envrc; do
    [[ -n $include ]] && ! matches_any "$name" "$include" && continue
    matches_any "$name" "$exclude" || return 0
  done
  return 1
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
    # Recursive searches, which read .env without naming it.
    if [[ $cmd =~ grep|rg ]]; then
      words=()
      while IFS= read -r word; do
        if [[ $word != $'\001' ]]; then
          words+=("$word")
        elif ((${#words[@]})); then
          reads_env "${words[@]}" &&
            block "this recursive search would read .env files. Skip them: grep -r --exclude='.env*' ..., or rg --hidden -g '!.env*' ..."
          words=()
        fi
      done < <(split_words <<<"$cmd")
    fi
    # Leaving .env out of something is fine, so drop --exclude=.env* and
    # -g '!.env*' before looking for the name.
    cmd=$(sed -E "s/--exclude=['\"]?\.env[^[:space:];|&]*//g; s/!\.env[^[:space:];|&]*//g" <<<"$cmd")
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
