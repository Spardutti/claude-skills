#!/usr/bin/env bash

DEPS_KNOWN=".dependency-cruiser-known-violations.json"
MIGRATION_RE='(^|/)(drizzle|migrations)/.*\.sql$'

deps_projects() {  # each project with a src/ folder that this change touched JS or TS in
  printf '%s\n' "$FILES" | grep -E '\.(ts|tsx|js|jsx|mjs|cjs)$' | while IFS= read -r f; do owner_of "$f"; done \
    | sort -u | while IFS= read -r o; do [ -d "$o/src" ] && printf '%s\n' "$o"; done
}

first_bin() {  # first_bin <name> <project>: the tool from the project, the repo root, or PATH
  local b
  for b in "$PROJECT_DIR/$2/node_modules/.bin/$1" "$PROJECT_DIR/node_modules/.bin/$1"; do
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

migration_files() { every_changed | grep -E "$MIGRATION_RE"; }

migration_check() {
  local files=() f bin out
  while IFS= read -r f; do [ -f "$f" ] && files+=("$f"); done <<< "$(migration_files)"
  [ ${#files[@]} -gt 0 ] || return 0
  bin=$(first_bin squawk "$(owner_of "${files[0]}")")
  if [ -z "$bin" ]; then
    echo "MIGRATIONS — SKIPPED: Squawk is not installed, so ${#files[@]} changed migration(s) were not checked."
    echo; return 0
  fi
  # Drizzle and Alembic run each migration in a transaction; Drizzle never writes IF NOT EXISTS.
  out=$("$bin" --reporter gcc --assume-in-transaction --exclude prefer-robust-stmts "${files[@]}" 2>&1) && return 0
  echo "MIGRATIONS — Squawk found risks in the changed migrations:"
  printf '%s\n' "$out" | sed '/^$/d; s/^/  /'
  echo "  Fix the migration as the database skill says. Old migrations are never checked."
  echo
  return 1
}
