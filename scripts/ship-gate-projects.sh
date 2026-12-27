#!/usr/bin/env bash
# Sourced by ship-gate.sh: which project owns a file, how it runs mutmut, and
# whether a project's last clean verdict still stands.

# Half the cores at the lowest priority: every tool defaults to the whole machine,
# and three projects' gates at once froze the editor with the fans at full speed.
renice -n 19 -p $$ >/dev/null 2>&1
gate_workers() { echo $(( ($(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2) + 1) / 2 )); }

# mutmut is installed into the project's environment, not onto PATH. Ask the
# project how to run its own tools before falling back to a bare binary.
py_mutmut() {
  d="$1"
  # Returned relative to the PROJECT, because the command runs from inside it.
  # Tests that need a database, a queue, or any other service cannot run on the
  # host: mutmut still generates every mutant and reports them all "not
  # checked", which prints exactly like a clean run. An executable .mutmut-run
  # in the project runs mutmut wherever those services are — typically
  # `docker compose run` against the app container — and takes precedence over
  # every host-local option below.
  if [ -x "$d.mutmut-run" ]; then printf './.mutmut-run\n'; return; fi
  py_bin mutmut "$d"
}

py_bin() {  # py_bin <tool> <base>: how the project at <base> runs its own <tool>, relative to it
  if [ -x "$2.venv/bin/$1" ]; then printf './.venv/bin/%s\n' "$1"; return; fi
  if [ -f "$2""uv.lock" ] && command -v uv >/dev/null 2>&1; then printf 'uv run %s\n' "$1"; return; fi
  if [ -f "$2""poetry.lock" ] && command -v poetry >/dev/null 2>&1; then printf 'poetry run %s\n' "$1"; return; fi
  command -v "$1" >/dev/null 2>&1 && printf '%s\n' "$1"
}

# Node that lives only in Docker leaves no Stryker on the host. An executable
# .stryker-run runs it there instead, taking the arguments stryker would.
stryker_bin() { if [ -x "$1.stryker-run" ]; then echo ./.stryker-run; else echo npx --no-install stryker; fi; }
# Stock Vitest reloads every test file once per mutant; the batch runner loads it once.
# Local only: Docker behind .stryker-run cannot see this host path.
stryker_batch() {  # stryker_batch <base>: the extra Stryker arguments, or nothing
  [ ! -x "$1.stryker-run" ] && [ -f "$HERE/stryker-batch-runner.mjs" ] || return 0
  grep -qsE "testRunner[\"']?[[:space:]]*:[[:space:]]*[\"']vitest[\"']" "$1"stryker.conf* || return 0
  d=$(cd "${1:-.}" && node -p "require('path').dirname(require.resolve('@stryker-mutator/vitest-runner/package.json'))" 2>/dev/null)
  [ -f "$d/dist/src/vitest-test-runner.js" ] && printf " --testRunner vitest-batch --appendPlugins '%s'" "$HERE/stryker-batch-runner.mjs"
}
stryker_elsewhere() {  # stryker_elsewhere <tool> <base>: after a failed run, say where Stryker could run
  [ "$1" = stryker ] && [ ! -x "$2.stryker-run" ] || return 0
  d=$(cd "${2:-.}" && pwd)
  while [ "$d" != / ]; do [ -d "$d/node_modules/@stryker-mutator/core" ] && return 0; d=$(dirname "$d"); done
  echo "      Stryker is not installed on this machine. If Node runs only in Docker, add an"
  echo "      executable $2.stryker-run that runs it there and passes on its arguments:"
  echo "        docker compose run --rm -T <service> nice -n 19 npx stryker \"\$@\""
}

owner_of() {
  d=$(dirname "$1")
  while :; do
    if [ -f "$d/package.json" ] || [ -f "$d/pyproject.toml" ] \
       || [ -f "$d/pytest.ini" ] || [ -f "$d/setup.cfg" ]; then
      printf '%s\n' "${d#./}"; return
    fi
    [ "$d" = "." ] || [ "$d" = "/" ] && { printf '.\n'; return; }
    d=$(dirname "$d")
  done
}

# mutmut records every mutant "not checked" when it stops before testing one.
# Blaming an unreachable database for that sent one agent chasing Docker for 20 minutes.
mutmut_unchecked() {  # mutmut_unchecked <label> <base> <count> <run log>
  echo "  $1 mutmut — UNPROVEN: $3 mutant(s) were never run."
  # "Failed to run pytest with args" is one line carrying every selected test id — 20KB of
  # them on one repo — so the line is cut. Unlisted, the gate blamed a database instead.
  stop='Failed to run clean test|failed to collect stats|Failed to collect list of tests|Stopping early|Failed to run pytest with args|BadTestExecutionCommandsException'
  if grep -aqsE "$stop" "$4"; then
    echo "      mutmut stopped before testing a single mutant:"
    grep -aE "^(FAILED|ERROR) |^[A-Za-z]*Error: |$stop" "$4" | tail -8 | cut -c1-200 | sed 's/^/        /'
    echo "      It runs the whole suite, then these tests again in one process, so a"
    echo "      test that passes alone can fail here on state an earlier test left."
    echo "      mutmut hides pytest's own error: set debug = true under [tool.mutmut]"
    echo "      and run it again to read it."
    return
  fi
  echo "      They are recorded \"not checked\", so the suite proved nothing"
  echo "      about them. Usually the tests need a service this run cannot"
  echo "      reach — a database, a queue. Put an executable .mutmut-run in"
  echo "      ${2}that runs mutmut where those services are, typically"
  echo "      docker compose run against the app container; the gate uses"
  echo "      it ahead of every host-local option."
}

# mutmut forks after importing the app, so code that only runs at import survives
# every mutant. One agent baselined 39 of those as harmless.
survivor_list() {  # survivor_list <survivors> <tool>
  printf '%s\n' "$1" | sed 's/^/      /'
  if [ "$2" = stryker ]; then
    echo "      Equivalent, so no test can tell? Put the reason above that line, never --force:"
    echo "      // Stryker disable next-line <Mutator>: <why> — then run this again."
    return 0
  fi
  [ "$2" = mutmut ] || return 0
  echo "      Only runs at import (app setup, router registration)? Then it is unreachable,"
  echo "      not equivalent — see testing-best-practices/MUTATION-TESTING.md."
}

# .claude/ is this tooling, installed: gating it made a diff that only removed its hooks UNPROVEN.
changed_files() {
  { git diff "$BASE"...HEAD --name-only 2>/dev/null
    git diff HEAD --name-only 2>/dev/null
    git ls-files --others --exclude-standard 2>/dev/null; } | sort -u | grep -vE '(^|/)\.claude/'
}

file_hunks() {  # file_hunks <base> <file> — its new-side line ranges, one "start-end" a line
  local h
  h=$(git diff -U0 "$1" -- "$2" 2>/dev/null | grep -oE '^@@ -[0-9,]+ \+[0-9]+(,[0-9]+)?' | sed 's/.*+//' \
      | while IFS=, read -r s l; do l=${l:-1}; [ "$l" -gt 0 ] && echo "$s-$((s+l-1))"; done)
  if [ -n "$h" ]; then printf '%s\n' "$h"; else echo "1-$(wc -l < "$2" | tr -d ' ')"; fi
}

# The audit's scope: every changed text file, minus generated, vendored and lock files. Tab-separated: paths may hold spaces.
scope_report() {
  local f r new
  echo "base $BASE"
  printf '%s\n' "$CHANGED" | grep -vE '(^|/)(package-lock\.json|pnpm-lock\.yaml|[^/]*\.lock)$' | while IFS= read -r f; do
    [ -f "$f" ] && ! is_ignored "$f" && grep -qI . "$f" || continue
    r=$(file_hunks "$BASE" "$f" | sed -E 's/^([0-9]+)-\1$/\1/' | paste -sd, -)
    new=""; git cat-file -e "$BASE:$f" 2>/dev/null || new=" (new)"
    printf '%s\t%s%s\n' "$f" "$r" "$new"
  done
}

# Ignored extensions are left out; see the comment where ship-gate.sh first calls this.
receipt_key() {
  { printf '%s\n' "$PROJECT_DIR"
    { changed_files | grep -viE "\.($GAUNTLET_IGNORE_EXT)$"; setup_files; agent_files; migration_files; } | LC_ALL=C sort -u | while IFS= read -r f; do
      [ -n "$f" ] || continue
      printf '%s\n' "$f"
      [ -f "$f" ] && cat "$f"
    done; } | git hash-object --stdin
}

# A scoped --baseline replaces only the changed modules' names. Rebuilding the whole
# file re-mutated an entire API to accept eleven of them.
baseline_write() {  # baseline_write <baseline file> <survivors file> <scope regex, or empty> [modules]
  if [ -z "$3" ]; then cp "$2" "$1"; return; fi
  { grep -vE "^($3)\.x" "$1"; cat "$2"; baseline_marked "$1" && printf '# module %s\n' $4; } | sort -u > "$1.new"
  mv "$1.new" "$1"
}

# A baseline names each module it has run as "# module <name>", so a first run tests only the diff.
# One with no such line predates them and came from a whole-repo run, so it covers every module.
baseline_marked() { [ ! -f "$1" ] || grep -q '^# module ' "$1"; }
baseline_uncovered() {  # baseline_uncovered <baseline> <modules>: the ones it has never run
  for m in $2; do baseline_marked "$1" && ! grep -qsx "# module $m" "$1" && echo "$m"; done
}

# A module's survivors on its first run predate this gate, so they are recorded, not charged.
# A module the branch adds has no past: it is only named, and its survivors are charged.
baseline_first() {  # baseline_first <baseline> <survivors file> <modules> <label> <added modules>
  new=$(baseline_uncovered "$1" "$3"); [ -n "$new" ] || return 1
  old=$(printf '%s\n' $new | grep -vxF -f <(printf '%s\n' $5))
  re=$(printf '%s\n' $old | sed 's/\./\\./g' | paste -sd'|' -)
  n=$(grep -cE "^($re)\.x" "$2")
  { cat "$1" 2>/dev/null; [ -n "$old" ] && grep -E "^($re)\.x" "$2"; printf '# module %s\n' $new; } | sort -u > "$1.new"
  mv "$1.new" "$1"
  [ -n "$old" ] || return 0
  echo "  $4 mutmut — first run for $(echo $old): $n existing survivor(s) recorded in $1."
  echo "      Commit it. From here only NEW survivors in these modules fail."
}

family_of() {  # js, py, or any when no manifest says
  o=$(owner_of "$1")
  if [ -f "$o/package.json" ]; then echo js
  elif [ -f "$o/pyproject.toml" ] || [ -f "$o/pytest.ini" ] || [ -f "$o/setup.cfg" ]; then echo py
  else echo any
  fi
}

# A project's verdict can only move when the gate or a changed file of its own
# kind moves, so fixing the API's tests no longer re-runs Stryker on two JS apps.
project_key() {  # project_key <owner> <tool>
  fam=$(family_of "$1/.")
  { printf '%s\n' "$PROJECT_DIR" "$1" "$2" "$(git rev-parse "$BASE" 2>/dev/null)" \
      "$GAUNTLET_NO_MUTATE" "$GAUNTLET_IGNORE_FILES"
    cat "$HERE/ship-gate.sh" "$HERE/ship-gate-projects.sh" "$HERE/ship-gate-files.sh" "$HERE/ship-gate-mutmut.sh" "$HERE/gate-config.sh" "$HERE/line-limit.sh" "$HERE"/stryker-batch-*.mjs
    printf '%s\n' "$CHANGED" | grep -vE '\.(md|mdx|txt|rst|adoc)$' | while IFS= read -r f; do
      [ -n "$f" ] || continue
      case "$(family_of "$f")" in "$fam"|any) printf '%s\n' "$f"; [ -f "$f" ] && cat "$f" ;; esac
    done; } | git hash-object --stdin
}

# A page test renders a whole screen, so it "kills" mutants in every util that screen calls.
# Backoffice ran 23 minutes that way, and hid 104 mutants no logic test checked.
stryker_page_tests() {  # stryker_page_tests <base> <label>
  grep -qs configFile "$1"stryker.conf* && return 0
  pages=$(git ls-files -co --exclude-standard -- "${1:-.}" | grep -E '\.test\.[jt]sx$' \
          | grep -vE '/(hooks|queries)/|(^|/)\.stryker-tmp/' | head -3)
  [ -n "$pages" ] || return 0
  echo "  $2 stryker — UNPROVEN: page tests count as proof for logic, e.g."
  printf '%s\n' "$pages" | sed 's/^/        /'
  echo "      Give Stryker a Vitest config that runs logic tests only — see"
  echo "      testing-best-practices/MUTATION-TESTING.md, \"Keep Page Tests Out Of The Run\"."
  [ "$STATUS" = 0 ] && STATUS=2
}
