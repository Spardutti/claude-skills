#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "cli --stacks --yes"
yes_run() {  # yes_run <project dir> [args...]; no stdin, so any question left fails instead of hanging
  ( cd "$1" && timeout 120 node "$CLI" --local="$REPO" "${@:2}" </dev/null 2>&1 )
}
manifest_has() {  # manifest_has <label> <project dir> <id>...
  N=$((N+1))
  local f="$2/.claude/.claude-skills.json" missing=""
  for id in "${@:3}"; do grep -q "\"$id\"" "$f" 2>/dev/null || missing="$missing $id"; done
  if [ -z "$missing" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — missing:%s\n' "$1" "$missing"; fi
}

CY="$TMP/cli_yes"; rm -rf "$CY"; mkdir -p "$CY"
OUT=$(yes_run "$CY" --stacks=backend --yes); CODE=$?
N=$((N+1))
if [ "$CODE" = 0 ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "--stacks --yes finishes with no input"
else FAIL=$((FAIL+1)); printf '  FAIL %s — exit %s: %s\n' "--stacks --yes finishes with no input" "$CODE" "$(printf '%s' "$OUT" | tail -5 | tr '\n' ' ')"; fi
manifest_has "it installs the stack's skills" "$CY" backend database
manifest_has "and every foundation skill" "$CY" code-structure testing-best-practices
manifest_has "and the commands" "$CY" deliver.md
N=$((N+1))
if grep -qs autoMode "$HOME/.claude/settings.json"; then FAIL=$((FAIL+1)); printf '  FAIL %s\n' "--yes leaves ~/.claude/settings.json alone"
else PASS=$((PASS+1)); printf '  ok   %s\n' "--yes leaves ~/.claude/settings.json alone"; fi

printf '#!/bin/sh\n# old\n' > "$CY/.claude/hooks/gauntlet.sh"
yes_run "$CY" --stacks=frontend --yes >/dev/null
N=$((N+1)); if cmp -s "$CY/.claude/hooks/gauntlet.sh" "$REPO/scripts/gauntlet.sh"; then PASS=$((PASS+1)); echo "  ok   a re-install refreshes the hooks it installed before"
else FAIL=$((FAIL+1)); echo "  FAIL a re-install refreshes the hooks it installed before"; fi
manifest_has "a second stack adds to the first" "$CY" backend database frontend

CB="$TMP/cli_yes_bad"; rm -rf "$CB"; mkdir -p "$CB"
OUT=$(yes_run "$CB" --stacks=backend,nope --yes); CODE=$?
N=$((N+1))
if [ "$CODE" != 0 ] && [ ! -e "$CB/.claude" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "an unknown stack stops before writing anything"
else FAIL=$((FAIL+1)); printf '  FAIL %s — exit %s\n' "an unknown stack stops before writing anything" "$CODE"; fi
cli_case "and names the stacks it knows" "Unknown stack: nope. Known: frontend, backend, core" "$OUT"
