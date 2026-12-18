#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

# A bare `paths:` key makes Claude Code drop the skill: every Skill(name) says "Unknown skill".
echo "no shipped skill carries a bare paths: key"
for f in "$HERE"/../skills/*/SKILL.md; do
  N=$((N+1))
  s=$(basename "$(dirname "$f")")
  if grep -q '^paths:' "$f"; then
    FAIL=$((FAIL+1)); printf '  FAIL %s has a bare paths: — Claude Code will not load it\n' "$s"
  else
    PASS=$((PASS+1)); printf '  ok   %s\n' "$s"
  fi
done
