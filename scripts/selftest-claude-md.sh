#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }
# The blocks the installer writes into a project's CLAUDE.md. Sourced by gauntlet-selftest.sh.

echo "CLAUDE.md blocks"
newrepo claudemd
printf '# Mine\n\nKeep this.\n' > CLAUDE.md
for _ in 1 2; do
  node -e "import('$HERE/../cli/lib/setup-claude-md.mjs').then((m) => m.setupClaudeMd('$PWD'))" >/dev/null 2>&1
done
md_has() {  # md_has <label> <count> <fixed string>
  N=$((N+1)); got=$(grep -cF -- "$3" CLAUDE.md)
  if [ "$got" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — want %s, got %s\n' "$1" "$2" "$got"; fi
}
md_has "the tooling block is written once, even on a rerun" 1 "<!-- claude-skills:tooling:start -->"
md_has "it says a sync never touches the user's own skill"   1 'A sync never touches it.'
md_has "it says to load the testing skill before a test"     1 "Before you write or change a test, load \`testing-best-practices\`"
md_has "it names GAUNTLET_BASE"                             1 'GAUNTLET_BASE'
md_has "the user's own text survives"                        1 "Keep this."
md_has "it says the Stop hook runs the tests, so Claude need not"  1 "The Stop hook runs the changed files' tests when you end your turn"
