#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "the lint ratchet on Python, through ruff"
PY="$TMP/pyr"; rm -rf "$PY"; mkdir -p "$PY/scripts" "$PY/api/app/migrations/versions" "$PY/api/tests" "$PY/api/.venv/bin" "$PY/bin" "$PY/.claude/skills/code-structure"
echo x > "$PY/.claude/skills/code-structure/SKILL.md"; echo '[project]' > "$PY/api/pyproject.toml"
for f in app/m.py tests/test_m.py app/migrations/versions/0001_a.py; do echo 'x = 1' > "$PY/api/$f"; done
cp "$HERE/lint-ratchet.mjs" "$HERE/lint-runners.mjs" "$HERE/lint-rules.mjs" "$HERE/text-rules.mjs" "$HERE/test-checks.mjs" "$HERE/ratchet-baseline.mjs" "$PY/scripts/"
printf '# rules: ruff/PLR0913 ruff/PLR0915 ruff/PLR1702 ruff/C901 ruff/ANN001 ruff/ANN201 ruff/T201\n' > "$PY/.lint-baseline"
printf '#!/bin/sh\n{ echo "cwd[$(basename "$PWD")]"; for a in "$@"; do printf "arg[%%s]\\n" "$a"; done; } > "%s/ruff-args.log"\ncat "%s/ruff.json"\n' "$PY" "$PY" > "$PY/api/.venv/bin/ruff"
chmod +x "$PY/api/.venv/bin/ruff"
NODE_ONLY="$(dirname "$(command -v node)"):/usr/bin:/bin"
SELECT=PLR0915,PLR0913,PLR1702,C901,ANN001,ANN201
SHAPE=("lint.pylint.max-statements = 20" "lint.pylint.max-args = 4" "lint.pylint.max-nested-blocks = 3" "lint.mccabe.max-complexity = 10")

hits() {  # hits <file> <code> <n>: what the ruff stub reports
  local d="" i
  for i in $(seq "$3"); do d="$d{\"code\":\"$2\",\"filename\":\"$PY/$1\",\"location\":{\"row\":$i},\"message\":\"too many\"},"; done
  printf '[%s]' "${d%,}" > "$PY/ruff.json"
}
pr() {  # pr <label> <expected exit> <expected substring> <args...>
  local label="$1" want="$2" sub="$3"; shift 3
  N=$((N+1))
  out=$(env -C "$PY" PATH="${PR_PATH:-$NODE_ONLY}" node "$PY/scripts/lint-ratchet.mjs" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ] && case "$out" in *"$sub"*) true ;; *) false ;; esac; then PASS=$((PASS+1)); printf '  ok   %s\n' "$label"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — want exit %s ~ %s, got exit %s: %s\n' "$label" "$want" "$sub" "$rc" "$(printf '%s' "$out" | tr '\n' ' ')"; fi
}
ruff_args() {  # ruff_args <label> <expected log>
  N=$((N+1)); got=$(cat "$PY/ruff-args.log" 2>/dev/null); rm -f "$PY/ruff-args.log"
  if [ "$got" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want %s\n       got  %s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')" "$(printf '%s' "$got" | tr '\n' ' ')"; fi
}
ruff_same() {  # ruff_same <label> <want> <got>
  N=$((N+1))
  if [ "$3" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want %s\n       got  %s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')" "$(printf '%s' "$3" | tr '\n' ' ')"; fi
}
want_args() {  # want_args <select> <target> [extra --config value]: the full ruff call from the repo root
  printf 'cwd[pyr]\n'; printf 'arg[%s]\n' check --output-format json --no-cache --preview --select "$1"
  for c in "${SHAPE[@]}"; do printf 'arg[%s]\n' --config "$c"; done
  printf 'arg[%s]\n' "$2"
}

hits api/app/m.py PLR0913 1
pr "a new long argument list in Python is blocked" 1 "1 × ruff/PLR0913, was 0" --file api/app/m.py
ruff_args "ruff from api/.venv gets every rule, its limits, and only that file" "$(want_args "$SELECT" api/app/m.py)"
mkdir -p "$PY/.claude/skills/backend"; echo x > "$PY/.claude/skills/backend/SKILL.md"; hits api/app/m.py T201 1
pr "backend adds the print ban" 1 "api/app/m.py:1  too many" --file api/app/m.py
ruff_args "print is selected, with no limit of its own" "$(want_args "$SELECT,T201" api/app/m.py)"
rm -rf "$PY/.claude/skills/backend"
pr "a pytest file is not linted" 0 "" --file api/tests/test_m.py
ruff_args "ruff never runs for it" ""
pr "an Alembic migration is not linted" 0 "" --file api/app/migrations/versions/0001_a.py
ruff_args "ruff never runs for a migration" ""
echo "not json" > "$PY/ruff.json"
pr "a broken ruff blocks nothing and says so" 0 "NOTE — ruff crashed or printed no JSON, so ruff/PLR0915" --file api/app/m.py

mv "$PY/api/.venv/bin/ruff" "$PY/bin/ruff"; hits api/app/m.py C901 2; rm -f "$PY/.lint-baseline"
PR_PATH="$PY/bin:$NODE_ONLY" pr "with no .venv ruff, the one on PATH records the debt" 0 "1 rule/file pair(s)" --baseline-new
ruff_args "--baseline lints the whole repo once" "$(want_args "$SELECT" .)"
ruff_same "the baseline holds the ruff debt and no linter line" "$(printf '%s\n' '# rules: ruff/ANN001 ruff/ANN201 ruff/C901 ruff/PLR0913 ruff/PLR0915 ruff/PLR1702' '2 ruff/C901 api/app/m.py')" "$(cat "$PY/.lint-baseline")"
rm -f "$PY/.lint-baseline"
pr "with no ruff at all, --baseline-new says the Python rules did not run" 0 "NOTE — ruff is not installed" --baseline-new
rm -rf "$PY/api" "$PY/.lint-baseline"
PR_PATH="$PY/bin:$NODE_ONLY" pr "a project with no .py file records no Python debt" 0 "" --baseline-new
ruff_args "the ruff on PATH never runs without a .py file" ""
