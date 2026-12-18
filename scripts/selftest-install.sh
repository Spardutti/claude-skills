#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }
# Cases for installing over an EXISTING install rather than a fresh one: a
# skill that gained reference files, hooks registered under an old matcher,
# the once-a-day version notice, and what a project still needs.
# Sourced by gauntlet-selftest.sh; shares its $HERE, $TMP, $N, $PASS, $FAIL.

# --------------------------------------------- a skill that GAINS a reference file
# A bundle grows: testing-best-practices gained FAST-TESTS.md and PROPERTY-TESTS.md. A project that installed
# the skill before those existed has to receive them, or it keeps a SKILL.md
# routing to files that are not there.
echo "upgrading a skill that gained reference files"
newrepo skillupg
mkdir -p .claude/skills/testing-best-practices
printf -- '---\nname: testing-best-practices\n---\n# old copy, no references\n' > .claude/skills/testing-best-practices/SKILL.md
node -e "
  const src = '$HERE/..';
  Promise.all([import(src + '/cli/lib/local.mjs'), import(src + '/cli/lib/install.mjs')])
    .then(async ([local, install]) => {
      const skills = await local.makeLocalSource(src).fetchSkills();
      const testing = skills.find((s) => s.dirName === 'testing-best-practices');
      await install.installSkills([testing], '$PWD');
    });
" >/dev/null 2>&1

have() {  # have <label> <path>
  N=$((N+1))
  if [ -s "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — %s missing or empty\n' "$1" "$2"; fi
}

have "a newly added reference file arrives" .claude/skills/testing-best-practices/FAST-TESTS.md
have "a second one does too"                .claude/skills/testing-best-practices/PROPERTY-TESTS.md
have "the existing references are still there" .claude/skills/testing-best-practices/MUTATION-TESTING.md
N=$((N+1))
if grep -q 'FAST-TESTS.md' .claude/skills/testing-best-practices/SKILL.md; then
  PASS=$((PASS+1)); echo "  ok   SKILL.md was replaced, not left stale"
else
  FAIL=$((FAIL+1)); echo "  FAIL SKILL.md still the old copy — it does not route to FAST-TESTS.md"
fi

# ------------------------------------------------------------ upgrade, not just install
# Every hook bug that reached a release survived because it was only ever tested
# as a FRESH install. A project that already had an older version kept whatever
# settings.json it was first written with — which is how the skill gates went on
# watching Write|Edit|MultiEdit after they learned to cover Bash.
echo "upgrading an existing install"
newrepo upg
mkdir -p .claude/skills/demo .claude/hooks
printf -- '---\nname: demo\n---\n## Rules\n- x\n' > .claude/skills/demo/SKILL.md
for f in skill-gate.sh skill-application-gate.sh skill-gate-automark.sh skill-report.mjs; do echo old > ".claude/hooks/$f"; done
cat > .claude/settings.json <<'OLD'
{
  "hooks": {
    "PreToolUse": [
      { "matcher": "Write|Edit|MultiEdit",
        "hooks": [{ "type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/skill-gate.sh" },
                  { "type": "command", "command": "./mine.sh" }] },
      { "matcher": "Write|Edit|MultiEdit|Bash",
        "hooks": [{ "type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/skill-application-gate.sh" }] },
      { "matcher": "Write|Edit",
        "hooks": [{ "type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/lock-check.sh" }] }
    ],
    "PostToolUse": [
      { "matcher": "Skill",
        "hooks": [{ "type": "command", "command": "$CLAUDE_PROJECT_DIR/.claude/hooks/skill-gate-automark.sh" }] }
    ]
  },
  "permissions": { "allow": ["Bash(npm test)", "Bash(touch /tmp/claude-skill-gate-*)",
    "Bash(touch /tmp/claude-skill-acked-*)", "Bash(touch /tmp/claude-skill-loaded-*)"] }
}
OLD
node -e "import('$HERE/../cli/lib/setup-hook.mjs').then(m=>m.setupHook('$PWD'))" >/dev/null 2>&1

check_json() {  # check_json <label> <node expression returning true>
  N=$((N+1))
  if node -e "const s=require('$PWD/.claude/settings.json'); process.exit(($2)?0:1)" 2>/dev/null; then
    PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else
    FAIL=$((FAIL+1)); printf '  FAIL %s\n       settings.json: %s\n' "$1" "$(cat "$PWD/.claude/settings.json" | tr -d '\n ')"
  fi
}

GONE="['skill-gate.sh','skill-application-gate.sh','skill-gate-automark.sh']"
check_json "an old settings.json with both skill gates ends with neither" \
  "!Object.values(s.hooks).flat().some(e=>e.hooks.some(h=>$GONE.some(f=>h.command.endsWith(f))))"
check_json "a hook of the user's own beside the gate is kept" \
  "s.hooks.PreToolUse.some(e=>e.matcher==='Write|Edit|MultiEdit' && e.hooks.length===1 && e.hooks[0].command==='./mine.sh')"
check_json "a stale matcher is corrected, not left alone" \
  "s.hooks.PreToolUse.find(e=>e.hooks[0].command.endsWith('lock-check.sh')).matcher==='Write|Edit|MultiEdit|Bash'"
check_json "an upgrade gains the lock on the gate's settings, once" \
  "s.hooks.PreToolUse.filter(e=>e.hooks[0].command.endsWith('lock-check.sh') && e.matcher==='Write|Edit|MultiEdit|Bash').length===1"
N=$((N+1)); printf '{"tool_input":{"file_path":"%s/.claude/gauntlet.conf"}}' "$PWD" | bash .claude/hooks/lock-check.sh >/dev/null 2>&1
if [ $? = 2 ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "the installed lock blocks an edit to gauntlet.conf"
else FAIL=$((FAIL+1)); printf '  FAIL %s\n' "the installed lock blocks an edit to gauntlet.conf"; fi
check_json "hooks missing from the old file are added" \
  "s.hooks.Stop && s.hooks.Stop.some(e=>e.hooks[0].command.endsWith('gauntlet.sh'))"
check_json "an upgrade gains the SessionStart version check" \
  "s.hooks.SessionStart && s.hooks.SessionStart.some(e=>e.hooks[0].command.endsWith('version-check.sh'))"

check_json "the gate's marker allow rules are removed, the user's own kept" \
  "JSON.stringify(s.permissions.allow)==='[\"Bash(npm test)\"]'"
N=$((N+1))
if ls .claude/hooks | grep -qE '^skill-(gate|application-gate|gate-automark|report)'; then FAIL=$((FAIL+1)); echo "  FAIL the old gate scripts are deleted — $(ls .claude/hooks | tr '\n' ' ')"
else PASS=$((PASS+1)); echo "  ok   the old gate scripts are deleted"; fi

node -e "import('$HERE/../cli/lib/setup-hook.mjs').then(m=>m.setupHook('$PWD'))" >/dev/null 2>&1
check_json "reinstalling does not duplicate a hook" \
  "s.hooks.PreToolUse.filter(e=>e.hooks[0].command.endsWith('lock-check.sh')).length===1"

# A version nudge that costs a network round trip at session start is a version
# nudge that hangs the session on a bad connection. This one only ever reads a
# cache, and says nothing at all until it has one.
echo "version check"
VC="$HERE/version-check.sh"
vc() {  # vc <label> <expected substring, or empty for no output> [setup...]
  N=$((N+1))
  out=$(bash "$VC" 2>&1)
  ok=1
  if [ -z "$2" ]; then
    [ -n "$out" ] && ok=0
  else
    case "$out" in *"$2"*) ;; *) ok=0 ;; esac
  fi
  if [ $ok = 1 ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want ~ %s\n       got: %s\n' "$1" "${2:-<nothing>}" "$out"
  fi
}

newrepo vc1
printf '#!/bin/sh\nexit 1\n' > bin/curl; chmod +x bin/curl  # the background refresh once overwrote the cache with real npm mid-test
export HOME="$TMP/vchome"; mkdir -p "$HOME/.claude"
vc "no manifest, so nothing is said" ""

printf '{"catalogVersion":"2.0.0","skills":[]}\n' > .claude/.claude-skills.json
vc "no cache yet, so nothing is said" ""

echo "2.1.0" > "$HOME/.claude/.claude-skills-version"
vc "a newer published version is reported" "2.0.0 installed, 2.1.0 published"
vc "and not reported twice the same day" ""

rm -f "$HOME/.claude/.claude-skills-version-told"
echo "2.0.0" > "$HOME/.claude/.claude-skills-version"
vc "the same version is not an update" ""

echo "1.9.0" > "$HOME/.claude/.claude-skills-version"
vc "a cache behind the install is not an update" ""

echo "2.10.0" > "$HOME/.claude/.claude-skills-version"
vc "versions compare numerically, not as text" "2.0.0 installed, 2.10.0 published"

rm -f "$HOME/.claude/.claude-skills-version-told"
CLAUDE_SKILLS_NO_VERSION_CHECK=1 bash "$VC" > "$TMP/vc.out" 2>&1
N=$((N+1))
if [ ! -s "$TMP/vc.out" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "the opt-out silences it"
else FAIL=$((FAIL+1)); printf '  FAIL %s\n' "the opt-out silences it"; fi
export HOME="$TMP/home"

# ------------------------------------------- build output is not a project
# Next.js writes a package.json into .next/, .next/dev/ and .next/standalone/.
# The tool-needs scan skipped only a hardcoded list of build dirs, so it walked
# into all three and told the user to install Stryker in each — and then dropped
# the real repo root, because those phantoms made it look like a root that
# delegates to a workspace. It asks git what is ignored now.
echo "tool needs, against build output"
newrepo toolneeds
printf '{"name":"app"}\n' > package.json
printf '.next/\n' > .gitignore
mkdir -p .next/standalone .next/dev
printf '{"name":"next"}\n' > .next/package.json
printf '{"name":"sa"}\n'   > .next/standalone/package.json
printf '{"name":"dev"}\n'  > .next/dev/package.json
node -e "
  import('$HERE/../cli/lib/tool-needs.mjs').then(async (local) => {
    const needs = await local.reportToolNeeds('$PWD');
    console.log(needs.map((n) => n.label).join(' '));
  });
" > "$TMP/needs.out" 2>&1
needs=$(cat "$TMP/needs.out")

N=$((N+1))
case "$needs" in
  *.next*) FAIL=$((FAIL+1)); printf '  FAIL %s\n       got %s\n' "gitignored build output is not a project" "$needs" ;;
  *)       PASS=$((PASS+1)); printf '  ok   %s\n' "gitignored build output is not a project" ;;
esac

N=$((N+1))
case "$needs" in
  *"<repo root>"*) PASS=$((PASS+1)); printf '  ok   %s\n' "the real root is still reported" ;;
  *)               FAIL=$((FAIL+1)); printf '  FAIL %s\n       got %s\n' "the real root is still reported" "$needs" ;;
esac

# Splitting the lib left pythonAdvice behind in local.mjs, so every Python
# project without [tool.mutmut] ended the install on "pythonAdvice is not defined".
echo "tool needs, a Python project without mutmut"
newrepo toolneeds_py
mkdir -p app
printf '[project]\nname="api"\n[tool.uv]\n' > pyproject.toml
node -e "
  import('$HERE/../cli/lib/tool-needs.mjs').then(async (local) => {
    const needs = await local.reportToolNeeds('$PWD');
    console.log(needs.map((n) => n.install + ' | ' + n.config).join(' '));
  });
" > "$TMP/needs.out" 2>&1
N=$((N+1))
case "$(cat "$TMP/needs.out")" in
  *'uv add --dev mutmut | pyproject.toml  [tool.mutmut] source_paths=["app/"]'*) PASS=$((PASS+1)); printf '  ok   %s\n' "mutmut is advised with the project's own installer and source" ;;
  *) FAIL=$((FAIL+1)); printf '  FAIL %s\n       got %s\n' "mutmut is advised with the project's own installer and source" "$(cat "$TMP/needs.out")" ;;
esac
# The installer itself, and the Stryker scaffolding it runs — the CLI, not the
# gauntlet hook this file is named for.