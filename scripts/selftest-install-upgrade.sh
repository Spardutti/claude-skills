#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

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

