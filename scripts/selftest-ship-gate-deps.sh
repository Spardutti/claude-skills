#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "ship-gate: imports between features, and migrations"
newrepo sg_deps
mkdir -p web/src/features/a web/drizzle
printf 'GAUNTLET_MUTATE="echo clean"\n' > .claude/gauntlet.conf
echo node_modules > .gitignore; echo '{}' > web/package.json
echo 'export const a = 1' > web/src/features/a/x.ts
echo 'CREATE TABLE "t" ("id" bigint);' > web/drizzle/0000_old.sql
git add -A; git commit -qm base; git branch develop; git checkout -qb feat/a
DLOG="$R/tool.log"

stub() {  # stub <tool> <exit code> <output>: logs its folder and every argument to tool.log
  mkdir -p web/node_modules/.bin
  printf '#!/bin/sh\n{ echo "%s cwd[$(basename "$PWD")]"; for a in "$@"; do printf "arg[%%s]\\n" "$a"; done; } >> "%s"\ncase "$*" in *--baseline*) echo "[]" > .dependency-cruiser-known-violations.json; exit 0 ;; esac\nprintf "%%s\\n" "%s"\nexit %s\n' \
    "$1" "$DLOG" "$3" "$2" > "web/node_modules/.bin/$1"
  chmod +x "web/node_modules/.bin/$1"
}
calls_are() {  # calls_are <label> <expected tool.log>
  N=$((N+1))
  got=$(cat "$DLOG" 2>/dev/null)
  if [ "$got" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want %s\n       got  %s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')" "$(printf '%s' "$got" | tr '\n' ' ')"; fi
}
cruise() { printf 'depcruise cwd[web]\n'; printf 'arg[%s]\n' src --config "$1" "${@:2}"; }

echo 'export const a = 2' > web/src/features/a/x.ts
sg "with no dependency-cruiser, the gate says it skipped" "DEPENDENCIES — SKIPPED in web" 0

stub depcruise 0 ""; rm -f "$DLOG"
sg "a first run records today's problems as debt" "recorded today's import problems in web/.dependency-cruiser-known-violations.json" 0
calls_are "it records, then checks with the shipped config, from the project folder" \
  "$(cruise "$HERE/depcruise.cjs" --baseline; cruise "$HERE/depcruise.cjs" --ignore-known --output-type err)"

stub depcruise 1 "error no-cross-feature: src/features/a/x.ts → src/features/b/y.ts"; rm -f "$DLOG"
sg "a new cross-feature import fails the gate" "src/features/a/x.ts → src/features/b/y.ts" 1
calls_are "with debt recorded, only the check runs" "$(cruise "$HERE/depcruise.cjs" --ignore-known --output-type err)"

echo 'module.exports = {};' > web/.dependency-cruiser.cjs; stub depcruise 0 "  warn no-orphans: src/x.ts"; rm -f "$DLOG"
sg "a warning is a note, not a block" "  warn no-orphans: src/x.ts" 0
calls_are "the project's own config wins" "$(cruise "$R/web/.dependency-cruiser.cjs" --ignore-known --output-type err)"
rm web/.dependency-cruiser.cjs

git checkout -q web/src; echo y >> README.md; rm -f "$DLOG"
sg "a change with no JS or TS" ""
calls_are "runs no dependency-cruiser" ""
git checkout -q README.md

echo 'ALTER TABLE "t" ADD COLUMN "x" bigint;' > web/drizzle/0001_new.sql
sg "with no Squawk, a changed migration is named as skipped" "MIGRATIONS — SKIPPED: Squawk is not installed, so 1 changed"
stub squawk 0 ""; rm -f "$DLOG"
sg "a clean migration passes" ""
calls_are "Squawk gets only the changed migration, in a transaction, without prefer-robust-stmts" \
  "$(printf 'squawk cwd[sg_deps]\n'; printf 'arg[%s]\n' --reporter gcc --assume-in-transaction --exclude prefer-robust-stmts web/drizzle/0001_new.sql)"
stub squawk 1 "web/drizzle/0001_new.sql:1:0: warning: require-lock-timeout missing"
sg "a risky migration fails the gate" "MIGRATIONS — Squawk found risks" 1
K1=$(bash "$SG" --key); echo '-- more' >> web/drizzle/0001_new.sql
N=$((N+1)); if [ "$K1" != "$(bash "$SG" --key)" ]; then PASS=$((PASS+1)); echo "  ok   editing a migration needs the gate again"
else FAIL=$((FAIL+1)); echo "  FAIL editing a migration needs the gate again"; fi
cd "$TMP" || exit 1
