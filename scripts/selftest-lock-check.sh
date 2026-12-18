#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "the lock on the gate's own settings"
lk() {  # lk <label> <tool input json> <expected exit>
  N=$((N+1))
  out=$(printf '{"tool_name":"X","tool_input":%s}' "$2" | bash "$HERE/lock-check.sh" 2>&1); rc=$?
  if [ "$rc" = "$3" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — want exit %s, got exit %s: %s\n' "$1" "$3" "$rc" "$out"; fi
}

lk "editing .claude/gauntlet.conf is blocked"      '{"file_path":"/r/.claude/gauntlet.conf"}' 2
lk "editing the home gauntlet.conf is blocked"     '{"file_path":"/home/u/.claude/gauntlet.conf"}' 2
lk "editing .line-limit-baseline is blocked"       '{"file_path":"/r/.line-limit-baseline"}' 2
lk "editing .lint-baseline is blocked"             '{"file_path":"/r/apps/web/.lint-baseline"}' 2
lk "editing .mutmut-baseline is blocked"           '{"file_path":"/r/.mutmut-baseline"}' 2
lk "editing dependency-cruiser's debt is blocked"  '{"file_path":"/r/web/.dependency-cruiser-known-violations.json"}' 2
lk "editing an ordinary file passes"               '{"file_path":"/r/src/app.ts"}' 0
lk "a file that only starts with a locked name passes" '{"file_path":"/r/.lint-baseline.md"}' 0
lk "a shell redirect into a baseline is blocked"   '{"command":"echo 999 src/a.ts >> .line-limit-baseline"}' 2
lk "sed -i on gauntlet.conf is blocked"            '{"command":"sed -i s/200/400/ .claude/gauntlet.conf"}' 2
lk "deleting a baseline is blocked"                '{"command":"rm .lint-baseline"}' 2
lk "reading a baseline passes"                     '{"command":"cat .lint-baseline | grep src"}' 0
lk "a ratchet's own --baseline passes"          '{"command":"node .claude/hooks/lint-ratchet.mjs --baseline no-any"}' 0
lk "a command that names no locked file passes"    '{"command":"rm -rf dist"}' 0
out=$(printf '{"tool_input":{"file_path":"/r/.lint-baseline"}}' | bash "$HERE/lock-check.sh" 2>&1)
N=$((N+1)); case "$out" in *"They change this file by hand"*) PASS=$((PASS+1)); printf '  ok   %s\n' "the block tells Claude to ask the user" ;;
  *) FAIL=$((FAIL+1)); printf '  FAIL the block message — got: %s\n' "$out" ;; esac
