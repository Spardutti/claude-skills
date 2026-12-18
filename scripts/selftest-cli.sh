#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }
# Smoke tests for cli/bin/cli.mjs, which had no coverage at all.
# Sourced by gauntlet-selftest.sh; shares its $HERE, $TMP, $N, $PASS, $FAIL.
#
# main() is 270 lines of orchestration and nothing exercised it, so a refactor
# could break the installer and every test would still pass. --sync is the one
# non-interactive path through fetch, install, prune and manifest write, and
# --local reads the catalog from this working copy instead of GitHub, so these
# run offline against the code being changed.
#
# Not a substitute for the interactive path. It is the floor that makes moving
# code out of main() something other than a guess.

CLI="$HERE/../cli/bin/cli.mjs"
REPO="$HERE/.."

cli_run() {  # cli_run <project dir> [extra args...]
  ( cd "$1" && node "$CLI" --local="$REPO" "${@:2}" 2>&1 )
}

cli_case() {  # cli_case <label> <expected substring> <output>
  N=$((N+1))
  case "$3" in
    *"$2"*) PASS=$((PASS+1)); printf '  ok   %s\n' "$1" ;;
    *) FAIL=$((FAIL+1)); printf '  FAIL %s — want ~ %s, got: %s\n' "$1" "$2" "$(printf '%s' "$3" | tr '\n' ' ' | cut -c1-220)" ;;
  esac
}

# --sync never reaches runPostInstall, which is the interactive half and the
# part just lifted out of main(). Importing it resolves every one of its imports
# and proves the export cli.mjs calls exists — the failure mode of moving code
# between modules, and invisible to --sync.
echo "cli modules load"
N=$((N+1))
OUT=$(node -e "
  Promise.all([
    import('$REPO/cli/lib/post-install.mjs'),
    import('$REPO/cli/lib/setup-hook.mjs'),
  ]).then(([p]) => console.log(typeof p.runPostInstall))
   .catch((e) => console.log('ERR ' + e.message));
" 2>&1)
if [ "$OUT" = "function" ]; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "post-install.mjs loads and exports runPostInstall"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s — got: %s\n' "post-install.mjs loads and exports runPostInstall" "$OUT"
fi

N=$((N+1))
if node --check "$CLI" 2>/dev/null; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "cli.mjs parses"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "cli.mjs parses"
fi

echo "cli --sync"
CP="$TMP/cli_sync"; rm -rf "$CP"; mkdir -p "$CP/.claude"

# No manifest: --sync must say so rather than installing a guess.
cli_case "an empty project is told to run without --sync" \
  "Nothing to sync" "$(cli_run "$CP" --sync)"

# A manifest naming one real skill and one real command is the whole path:
# read the catalog, install both, pull in the agents the command declares,
# rewrite the manifest.
cat > "$CP/.claude/.claude-skills.json" <<'J'
{ "catalogVersion": "0.0.0", "skills": ["testing-best-practices"], "commands": ["deliver.md"], "agents": [] }
J
OUT=$(cli_run "$CP" --sync)
cli_case "a manifest syncs to the catalog version" "Synced to catalog v" "$OUT"

have_file() {  # have_file <label> <path>
  N=$((N+1))
  if [ -s "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — %s missing or empty\n' "$1" "$2"; fi
}

have_file "the named skill is installed"    "$CP/.claude/skills/testing-best-practices/SKILL.md"
have_file "its reference files come too"    "$CP/.claude/skills/testing-best-practices/MUTATION-TESTING.md"
have_file "the named command is installed"  "$CP/.claude/commands/deliver.md"
# deliver.md declares gauntlet-gate in requires-agents; installing the command
# has to bring it, or /deliver launches an agent that is not there.
have_file "the agents it requires arrive"   "$CP/.claude/agents/gauntlet-gate.md"

# A project that declined the hooks must not get them from a sync.
N=$((N+1))
if [ -e "$CP/.claude/hooks/ship-gate.sh" ]; then
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "--sync installs no hooks where there were none"
else
  PASS=$((PASS+1)); printf '  ok   %s\n' "--sync installs no hooks where there were none"
fi

# A sync that kept old hooks shipped every hook fix to nobody who synced.
mkdir -p "$CP/.claude/hooks"
printf '#!/bin/sh\n# old\n' > "$CP/.claude/hooks/skill-gate.sh"
printf '#!/bin/sh\n# old\n' > "$CP/.claude/hooks/gauntlet.sh"
printf '# Mine\n\n<!-- claude-skills:skill-evaluation:start -->\n## Skills\n\nEmit [skills-checked]\n<!-- claude-skills:skill-evaluation:end -->\n\n<!-- claude-skills:tooling:start -->\n- **Ship gate:** old advice\n<!-- claude-skills:tooling:end -->\n' > "$CP/CLAUDE.md"
cli_run "$CP" --sync >/dev/null
N=$((N+1))
if grep -q "The Stop hook runs" "$CP/CLAUDE.md" && ! grep -q "old advice" "$CP/CLAUDE.md" && grep -q "^# Mine" "$CP/CLAUDE.md"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "--sync rewrites the CLAUDE.md tooling block, keeping the rest"
else FAIL=$((FAIL+1)); printf '  FAIL %s\n%s\n' "--sync rewrites the CLAUDE.md tooling block, keeping the rest" "$(cat "$CP/CLAUDE.md")"; fi
N=$((N+1))
if grep -q "whose description fits" "$CP/CLAUDE.md" && ! grep -q "skills-checked" "$CP/CLAUDE.md"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "--sync replaces the old skills ritual in CLAUDE.md"
else FAIL=$((FAIL+1)); printf '  FAIL %s\n%s\n' "--sync replaces the old skills ritual in CLAUDE.md" "$(cat "$CP/CLAUDE.md")"; fi
rm -f "$CP/CLAUDE.md"
N=$((N+1))
if cmp -s "$CP/.claude/hooks/gauntlet.sh" "$REPO/scripts/gauntlet.sh" && [ ! -e "$CP/.claude/hooks/skill-gate.sh" ]; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "--sync refreshes installed hooks and deletes the old skill gate"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s — %s\n' "--sync refreshes installed hooks and deletes the old skill gate" "$(ls "$CP/.claude/hooks" | tr '\n' ' ')"
fi
printf '#!/bin/sh\n# old\n' > "$CP/.claude/hooks/gauntlet.sh"
cli_run "$CP" --sync >/dev/null
N=$((N+1))
if cmp -s "$CP/.claude/hooks/gauntlet.sh" "$REPO/scripts/gauntlet.sh"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "a second --sync, with the skill gate gone, still refreshes hooks"
else FAIL=$((FAIL+1)); printf '  FAIL %s\n' "a second --sync, with the skill gate gone, still refreshes hooks"; fi
rm -rf "$CP/.claude/hooks"

N=$((N+1))
if grep -q '"catalogVersion"' "$CP/.claude/.claude-skills.json" \
   && ! grep -q '"0.0.0"' "$CP/.claude/.claude-skills.json"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "the manifest is rewritten with the new version"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "the manifest is rewritten with the new version"
fi

# An entry the catalog no longer has is pruned rather than left on disk.
mkdir -p "$CP/.claude/skills/gone-skill"
printf -- '---\nname: gone-skill\n---\n' > "$CP/.claude/skills/gone-skill/SKILL.md"
node -e "
  const f='$CP/.claude/.claude-skills.json', fs=require('fs');
  const m=JSON.parse(fs.readFileSync(f,'utf8'));
  m.skills.push('gone-skill');
  fs.writeFileSync(f, JSON.stringify(m));
"
mkdir -p "$CP/.claude/skills/brand"
printf -- '---\nname: brand\n---\n' > "$CP/.claude/skills/brand/SKILL.md"
node -e "
  const f='$CP/.claude/.claude-skills.json', fs=require('fs');
  const m=JSON.parse(fs.readFileSync(f,'utf8'));
  m.custom=['brand'];
  fs.writeFileSync(f, JSON.stringify(m));
"
OUT=$(cli_run "$CP" --sync)
cli_case "an item dropped upstream is pruned" "Pruned 1 item" "$OUT"
N=$((N+1))
if [ -f "$CP/.claude/skills/brand/SKILL.md" ] && grep -q '"brand"' "$CP/.claude/.claude-skills.json"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "a custom skill survives a sync, on disk and in the list"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "a custom skill survives a sync, on disk and in the list"
fi
N=$((N+1))
if [ -d "$CP/.claude/skills/gone-skill" ]; then
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "and its directory is gone"
else
  PASS=$((PASS+1)); printf '  ok   %s\n' "and its directory is gone"
fi

# /plan-feature scouted through three subagents until 2.58.0; an upgrade removes them.
CPA="$TMP/cli_scouts"; rm -rf "$CPA"; mkdir -p "$CPA/.claude/agents"
for a in plan-feature-reuse plan-feature-pattern plan-feature-touch-points; do printf -- '---\nname: %s\n---\n' "$a" > "$CPA/.claude/agents/$a.md"; done
printf '{ "catalogVersion": "2.57.0", "skills": [], "commands": ["plan-feature.md"], "agents": ["plan-feature-pattern.md", "plan-feature-reuse.md", "plan-feature-touch-points.md"] }\n' > "$CPA/.claude/.claude-skills.json"
OUT=$(cli_run "$CPA" --sync)
N=$((N+1))
if ! ls "$CPA"/.claude/agents/plan-feature-*.md >/dev/null 2>&1 && ! grep -q 'plan-feature-' "$CPA/.claude/.claude-skills.json" && [ -f "$CPA/.claude/commands/plan-feature.md" ]; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "a sync removes the retired plan-feature scouts and keeps the command"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n       agents: %s\n' "a sync removes the retired plan-feature scouts and keeps the command" "$(ls "$CPA/.claude/agents" 2>&1 | tr '\n' ' ')"
fi

echo "cli --sync-all"
ROOT="$TMP/cli_sync_all"; rm -rf "$ROOT"
old_manifest() {  # old_manifest <project dir>
  mkdir -p "$1/.claude"
  printf '{ "catalogVersion": "0.0.0", "skills": ["database"], "commands": [], "agents": [] }\n' > "$1/.claude/.claude-skills.json"
}
old_manifest "$ROOT/app-a"
old_manifest "$ROOT/clients/app-b"
old_manifest "$ROOT/app-c/node_modules/some-pkg"
mkdir -p "$ROOT/not-a-project/src" "$ROOT/app-b-hooks/.claude/hooks"
old_manifest "$ROOT/app-b-hooks"
printf '#!/bin/sh\n# old\n' > "$ROOT/app-b-hooks/.claude/hooks/gauntlet.sh"

OUT=$( cd "$TMP" && node "$CLI" --local="$REPO" --sync-all="$ROOT" 2>&1 )
cli_case "every project under the root is synced, nested ones too" "3 of 3 project(s) synced" "$OUT"
have_file "a top-level project gets its skill" "$ROOT/app-a/.claude/skills/database/SKILL.md"
have_file "a nested project gets its skill"    "$ROOT/clients/app-b/.claude/skills/database/SKILL.md"
N=$((N+1))
if grep -q '"0.0.0"' "$ROOT/app-c/node_modules/some-pkg/.claude/.claude-skills.json"; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "a manifest inside node_modules is left alone"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "a manifest inside node_modules is left alone"
fi
N=$((N+1))
if cmp -s "$ROOT/app-b-hooks/.claude/hooks/gauntlet.sh" "$REPO/scripts/gauntlet.sh" \
   && [ ! -e "$ROOT/app-a/.claude/hooks" ]; then
  PASS=$((PASS+1)); printf '  ok   %s\n' "hooks are refreshed only where they were installed"
else
  FAIL=$((FAIL+1)); printf '  FAIL %s\n' "hooks are refreshed only where they were installed"
fi
