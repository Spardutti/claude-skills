#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "ship-gate: Alembic migrations through Squawk, and import-linter"
newrepo sg_py
mkdir -p api/app/orders api/migrations/versions api/.venv/bin
printf 'GAUNTLET_MUTATE="echo clean"\n' > .claude/gauntlet.conf
printf '.venv\n' > .gitignore; echo '[project]' > api/pyproject.toml
echo 'x = 1' > api/app/orders/views.py
printf 'revision = "0001"\ndown_revision = None\n' > api/migrations/versions/0001_a.py
git add -A; git commit -qm base; git branch develop; git checkout -qb feat/py
PLOG="$R/py.log"

py_stub() {  # py_stub <tool> <exit code> <stdout> [stderr]: logs its folder and arguments; a .sql argument logs its text
  printf '#!/bin/sh\n{ echo "%s cwd[$(basename "$PWD")]"; for a in "$@"; do case "$a" in *.sql) echo "sql[$(cat "$a")]" ;; *) printf "arg[%%s]\\n" "$a" ;; esac; done; } >> "%s"\nprintf "%%b" "%s"\nprintf "%%b" "%s" >&2\nexit %s\n' \
    "$1" "$PLOG" "$3" "${4:-}" "$2" > "api/.venv/bin/$1"
  chmod +x "api/.venv/bin/$1"
}
py_calls() {  # py_calls <label> <expected py.log>
  N=$((N+1)); got=$(cat "$PLOG" 2>/dev/null); rm -f "$PLOG"
  if [ "$got" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want %s\n       got  %s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')" "$(printf '%s' "$got" | tr '\n' ' ')"; fi
}
OFFLINE='BEGIN;\n\nCREATE TABLE alembic_version (version_num VARCHAR(32));\n\n-- Running upgrade 0001 -> 0002\n\nALTER TABLE t ADD COLUMN x bigint;\n\nCOMMIT;\n'
SQUAWK_FLAGS=$(printf 'arg[%s]\n' --reporter gcc --assume-in-transaction --exclude prefer-robust-stmts)

printf 'revision: str = "0002"\ndown_revision: str = "0001"\n' > api/migrations/versions/0002_b.py
py_stub alembic 0 "$OFFLINE"; py_stub squawk 0 ""; rm -f "$PLOG"
sg "a clean Alembic migration passes" "" 0
py_calls "Alembic prints the one migration's SQL from its project; Squawk gets only the migration's part" \
  "$(printf '%s\n' 'alembic cwd[api]'; printf 'arg[%s]\n' upgrade 0001:0002 --sql; echo 'squawk cwd[sg_py]'; echo "$SQUAWK_FLAGS"
     printf 'sql[%s\n\nALTER TABLE t ADD COLUMN x bigint;]\n' '-- Running upgrade 0001 -> 0002')"
py_stub squawk 1 "/tmp/x/api/migrations/versions/0002_b.py.sql:3:0: warning: require-lock-timeout"
sg "a risky Alembic migration fails the gate" "MIGRATIONS — Squawk found risks" 1
rm -f "$PLOG"

rm api/migrations/versions/0002_b.py; printf 'revision = "0003"\ndown_revision = None\n' > api/migrations/versions/0003_c.py
py_stub squawk 0 ""; sg "a first migration runs from the base" "" 0
py_calls "with no down revision, Alembic upgrades to it alone" \
  "$(printf '%s\n' 'alembic cwd[api]'; printf 'arg[%s]\n' upgrade 0003 --sql; echo 'squawk cwd[sg_py]'; echo "$SQUAWK_FLAGS"
     printf 'sql[%s\n\nALTER TABLE t ADD COLUMN x bigint;]\n' '-- Running upgrade 0001 -> 0002')"
py_stub alembic 1 "" 'Traceback\nKeyError: DATABASE_URL\n'
sg "when Alembic cannot run, the migration is named as skipped, with its error" "MIGRATIONS — SKIPPED api/migrations/versions/0003_c.py: Alembic could not print its SQL (KeyError: DATABASE_URL)" 0
printf 'revision = "0003"\ndown_revision = ("0001", "0002")\n' > api/migrations/versions/0003_c.py
sg "a merge migration is named as skipped" "Alembic could not print its SQL (it merges branches)"
rm -f "$PLOG" api/migrations/versions/0003_c.py

echo 'x = 2' > api/app/orders/views.py
sg "Python with no import-linter contract says imports were not checked" "IMPORTS — SKIPPED in api: no import-linter contract" 0
printf '[project]\n\n[[tool.importlinter.contracts]]\ntype = "independence"\n' > api/pyproject.toml
py_stub lint-imports 1 'BANNER\nBroken contracts\n----\napp.orders is not allowed to import app.billing\n'; rm -f "$PLOG"
sg "a broken contract fails the gate with only the broken part" "  app.orders is not allowed to import app.billing" 1
case "$out" in *BANNER*) FAIL=$((FAIL+1)); echo "  FAIL import-linter's banner is cut" ;; *) PASS=$((PASS+1)); echo "  ok   import-linter's banner is cut" ;; esac; N=$((N+1))
py_calls "import-linter runs from the project, with no cache left there" "$(printf '%s\n' 'lint-imports cwd[api]' 'arg[--no-cache]')"
py_stub lint-imports 0 "Contracts: 1 kept, 0 broken."
sg "a kept contract passes" "" 0
cd "$TMP" || exit 1
