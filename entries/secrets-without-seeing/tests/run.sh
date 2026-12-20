#!/usr/bin/env bash
# Runs every check for this entry.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

fail=0
echo "== shellcheck"
shellcheck examples/bash/*.sh examples/keychain/*.sh hooks/*.sh tests/*.sh && echo "ok" || fail=1
echo "== leak test"
bash tests/leak-test.sh || fail=1
echo "== hook test"
bash tests/hook-test.sh || fail=1
exit $fail
