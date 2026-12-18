// Registering the hooks in .claude/settings.json — which is a different job
// from writing the hook files, and the one with all the upgrade traps: a hook
// already registered under an old matcher stays on it unless corrected, and a
// legacy entry from an earlier version has to be removed rather than ignored.
import { readFile, writeFile } from "node:fs/promises";

const GAUNTLET_FILENAME = "gauntlet.sh";
const SHIP_GATE_FILENAME = "ship-gate.sh";
const SHIP_GATE_HOOK_FILENAME = "ship-gate-hook.sh";
const VERSION_CHECK_FILENAME = "version-check.sh";
const SKILL_FLAGS_FILENAME = "skill-flags-record.sh";
const EDIT_CHECK_FILENAME = "edit-check.sh";
const BASH_CHECK_FILENAME = "bash-check.sh";
const LOCK_CHECK_FILENAME = "lock-check.sh";
export const LEGACY_HOOK_FILENAMES = [
  "skill-forced-eval-hook.sh", "skill-audit-runner.sh",
  "skill-gate.sh", "skill-application-gate.sh", "skill-gate-automark.sh",
];
const LEGACY_ALLOW = ["Bash(touch /tmp/claude-skill-gate-*)", "Bash(touch /tmp/claude-skill-acked-*)", "Bash(touch /tmp/claude-skill-loaded-*)"];


// Register the entry, or CORRECT the one already there. Skipping when a hook of
// this name exists leaves an existing install pinned to whatever matcher it was
// first written with — which is how the skill gates kept watching only
// Write|Edit|MultiEdit after they learned to cover Bash.
function upsert(list, filename, entry) {
  const existing = list.find((e) => e.hooks?.some((h) => h.command?.endsWith(filename)));
  if (!existing) return list.push(entry);
  if (entry.matcher === undefined) delete existing.matcher;
  else existing.matcher = entry.matcher;
  existing.hooks = entry.hooks;
}

export async function registerHooks(settingsPath) {
  let settings = {};
  try {
    settings = JSON.parse(await readFile(settingsPath, "utf-8"));
  } catch {
    // missing or invalid — start fresh
  }
  if (!settings.hooks) settings.hooks = {};

  for (const [event, list] of Object.entries(settings.hooks)) {
    if (!Array.isArray(list)) continue;
    const ours = (h) => LEGACY_HOOK_FILENAMES.some((f) => h.command?.endsWith(f));
    settings.hooks[event] = list
      .map((e) => (Array.isArray(e.hooks) ? { ...e, hooks: e.hooks.filter((h) => !ours(h)) } : e))
      .filter((e) => !Array.isArray(e.hooks) || e.hooks.length > 0);
    if (settings.hooks[event].length === 0) delete settings.hooks[event];
  }
  settings.hooks.PreToolUse ??= [];
  settings.hooks.PostToolUse ??= [];

  // Register PreToolUse ship-gate receipt check on Bash.
  const shipGateCommand = `$CLAUDE_PROJECT_DIR/.claude/hooks/${SHIP_GATE_HOOK_FILENAME}`;
  const shipGateEntry = {
    matcher: "Bash",
    hooks: [{ type: "command", command: shipGateCommand }],
  };
  upsert(settings.hooks.PreToolUse, SHIP_GATE_HOOK_FILENAME, shipGateEntry);

  const lockCheckEntry = {
    matcher: "Write|Edit|MultiEdit|Bash",
    hooks: [{ type: "command", command: `$CLAUDE_PROJECT_DIR/.claude/hooks/${LOCK_CHECK_FILENAME}` }],
  };
  upsert(settings.hooks.PreToolUse, LOCK_CHECK_FILENAME, lockCheckEntry);

  const editCheckEntry = {
    matcher: "Write|Edit|MultiEdit",
    hooks: [{ type: "command", command: `$CLAUDE_PROJECT_DIR/.claude/hooks/${EDIT_CHECK_FILENAME}` }],
  };
  upsert(settings.hooks.PostToolUse, EDIT_CHECK_FILENAME, editCheckEntry);

  const bashCheckEntry = {
    matcher: "Bash",
    hooks: [{ type: "command", command: `$CLAUDE_PROJECT_DIR/.claude/hooks/${BASH_CHECK_FILENAME}` }],
  };
  upsert(settings.hooks.PostToolUse, BASH_CHECK_FILENAME, bashCheckEntry);

  // Register SessionStart version check. No matcher: startup and resume both
  // want it, and the script's own daily stamp keeps a burst of resumes quiet.
  const versionCheckCommand = `$CLAUDE_PROJECT_DIR/.claude/hooks/${VERSION_CHECK_FILENAME}`;
  const versionCheckEntry = { hooks: [{ type: "command", command: versionCheckCommand }] };

  if (Array.isArray(settings.hooks.SessionStart)) {
    upsert(settings.hooks.SessionStart, VERSION_CHECK_FILENAME, versionCheckEntry);
  } else {
    settings.hooks.SessionStart = [versionCheckEntry];
  }

  // Register Stop gauntlet hook.
  const gauntletCommand = `$CLAUDE_PROJECT_DIR/.claude/hooks/${GAUNTLET_FILENAME}`;
  const gauntletEntry = { hooks: [{ type: "command", command: gauntletCommand }] };

  if (Array.isArray(settings.hooks.Stop)) {
    upsert(settings.hooks.Stop, GAUNTLET_FILENAME, gauntletEntry);
  } else {
    settings.hooks.Stop = [gauntletEntry];
  }

  // No matcher: the script filters on agent_type itself.
  const skillFlagsCommand = `$CLAUDE_PROJECT_DIR/.claude/hooks/${SKILL_FLAGS_FILENAME}`;
  const skillFlagsEntry = { hooks: [{ type: "command", command: skillFlagsCommand }] };

  if (Array.isArray(settings.hooks.SubagentStop)) {
    upsert(settings.hooks.SubagentStop, SKILL_FLAGS_FILENAME, skillFlagsEntry);
  } else {
    settings.hooks.SubagentStop = [skillFlagsEntry];
  }

  if (Array.isArray(settings.permissions?.allow)) {
    settings.permissions.allow = settings.permissions.allow.filter((r) => !LEGACY_ALLOW.includes(r));
  }

  await writeFile(settingsPath, JSON.stringify(settings, null, 2) + "\n", { mode: 0o644 });
}
