#!/usr/bin/env bash

DEPS_KNOWN=".dependency-cruiser-known-violations.json"
MIGRATION_RE='(^|/)(drizzle|migrations)/.*\.sql$'
ALEMBIC_RE='(^|/)(alembic|migrations)/versions/[^/]+\.py$'

deps_projects() {  # each project with a src/ folder that this change touched JS or TS in
  printf '%s\n' "$FILES" | grep -E '\.(ts|tsx|js|jsx|mjs|cjs)$' | while IFS= read -r f; do owner_of "$f"; done \
    | sort -u | while IFS= read -r o; do [ -d "$o/src" ] && printf '%s\n' "$o"; done
}

first_bin() {  # first_bin <name> <project>: the tool from the project, the repo root, or PATH
  local b
  for b in "$PROJECT_DIR/$2/node_modules/.bin/$1" "$PROJECT_DIR/node_modules/.bin/$1" "$PROJECT_DIR/$2/.venv/bin/$1"; do
    [ -x "$b" ] && { printf '%s\n' "$b"; return; }
  done
  command -v "$1"
}

deps_config() {  # deps_config <project>: its own config wins over the shipped one
  local c
  for c in .dependency-cruiser.cjs .dependency-cruiser.js .dependency-cruiser.mjs .dependency-cruiser.json; do
    [ -f "$1/$c" ] && { printf '%s\n' "$PROJECT_DIR/$1/$c"; return; }
  done
  printf '%s\n' "$HERE/depcruise.cjs"
}

deps_check() {
  local o bin cfg out status=0
  while IFS= read -r o; do
    [ -n "$o" ] || continue
    bin=$(first_bin depcruise "$o")
    if [ -z "$bin" ]; then
      echo "DEPENDENCIES — SKIPPED in $o: dependency-cruiser is not installed, so imports were not checked."
      echo; continue
    fi
    cfg=$(deps_config "$o")
    if [ ! -f "$o/$DEPS_KNOWN" ]; then
      (cd "$o" && "$bin" src --config "$cfg" --baseline >/dev/null 2>&1) \
        && echo "DEPENDENCIES — recorded today's import problems in $o/$DEPS_KNOWN as debt."
    fi
    if out=$(cd "$o" && "$bin" src --config "$cfg" --ignore-known --output-type err 2>&1); then
      printf '%s\n' "$out" | grep -q '^ *warn ' && { echo "DEPENDENCIES — notes in $o:"; printf '%s\n' "$out" | grep '^ *warn ' | sed 's/^ */  /'; echo; }
      continue
    fi
    status=1
    echo "DEPENDENCIES — new imports in $o that break the feature layout:"
    printf '%s\n' "$out" | sed '/^$/d; s/^/  /'
    echo "  Move shared code to src/shared/, or break the cycle. Old problems are in $DEPS_KNOWN."
    echo
  done <<< "$(deps_projects)"
  return $status
}

migration_files() { every_changed | grep -E "$MIGRATION_RE|$ALEMBIC_RE"; }

revision_of() {  # revision_of <key> <migration>: the quoted id after "<key> =" or "<key>: str =", or nothing
  sed -n "s/^$1[^=]*= *[\"']\([^\"']*\)[\"'].*/\1/p" "$2" | head -1
}

alembic_sql() {  # alembic_sql <migration> <out>: the SQL Alembic would run for it, from its own project
  local o cmd down rev err
  o=$(owner_of "$1"); cmd=$(py_bin alembic "$o/")
  [ -n "$cmd" ] || { echo "Alembic is not installed"; return 1; }
  grep -qE '^down_revision[^=]*= *[([]' "$1" && { echo "it merges branches"; return 1; }
  rev=$(revision_of revision "$1"); down=$(revision_of down_revision "$1")
  [ -n "$rev" ] || { echo "it names no revision"; return 1; }
  mkdir -p "$(dirname "$2")"
  # Offline mode wraps the SQL in BEGIN/COMMIT and creates its own version table first; keep the migration's part.
  err=$(cd "$o" && $cmd upgrade "${down:+$down:}$rev" --sql 2>&1 >"$2.raw") || { printf '%s\n' "$err" | tail -1; return 1; }
  sed -n '/^-- Running upgrade/,$p' "$2.raw" | grep -v '^COMMIT;$' > "$2"
}

migration_check() {
  local files=() f bin out sql tmp why
  tmp=$(mktemp -d)
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    case "$f" in *.sql) files+=("$f"); continue ;; esac
    sql="$tmp/$f.sql"
    if why=$(alembic_sql "$f" "$sql"); then files+=("$sql")
    else echo "MIGRATIONS — SKIPPED $f: Alembic could not print its SQL ($why)."; echo; fi
  done <<< "$(migration_files)"
  [ ${#files[@]} -gt 0 ] || { rm -rf "$tmp"; return 0; }
  bin=$(first_bin squawk "$(owner_of "$(migration_files | head -1)")")
  if [ -z "$bin" ]; then
    echo "MIGRATIONS — SKIPPED: Squawk is not installed, so ${#files[@]} changed migration(s) were not checked."
    echo; rm -rf "$tmp"; return 0
  fi
  # Drizzle and Alembic run each migration in a transaction; Drizzle never writes IF NOT EXISTS.
  out=$("$bin" --reporter gcc --assume-in-transaction --exclude prefer-robust-stmts "${files[@]}" 2>&1) && { rm -rf "$tmp"; return 0; }
  echo "MIGRATIONS — Squawk found risks in the changed migrations:"
  printf '%s\n' "$out" | sed "/^$/d; s#$tmp/##; s/^/  /"
  echo "  Fix the migration as the database skill says. Old migrations are never checked."
  echo; rm -rf "$tmp"
  return 1
}

has_contract() { grep -qs '^\[importlinter' "$1/.importlinter" "$1/setup.cfg" || grep -qsE '^\[\[?tool\.importlinter' "$1/pyproject.toml"; }

imports_check() {  # each Python project this change touched, against its own import-linter contract
  local o cmd out status=0
  while IFS= read -r o; do
    [ -n "$o" ] || continue
    if ! has_contract "$o"; then
      echo "IMPORTS — SKIPPED in $o: no import-linter contract, so imports between features were not checked."
      echo; continue
    fi
    cmd=$(py_bin lint-imports "$o/")
    [ -n "$cmd" ] || { echo "IMPORTS — SKIPPED in $o: import-linter is not installed, so imports were not checked."; echo; continue; }
    out=$(cd "$o" && $cmd --no-cache 2>&1) && continue
    status=1
    echo "IMPORTS — new imports in $o break its import-linter contract:"
    { printf '%s\n' "$out" | sed -n '/^Broken contracts/,$p' | grep . || printf '%s\n' "$out"; } | sed '/^$/d; s/^/  /'
    echo "  Move shared code out of the feature. Old imports the project accepts go in the contract's ignore_imports."
    echo
  done <<< "$(printf '%s\n' "$FILES" | grep -E '\.py$' | while IFS= read -r f; do owner_of "$f"; done | sort -u)"
  return $status
}
