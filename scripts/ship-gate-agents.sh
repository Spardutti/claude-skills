#!/usr/bin/env bash

AGENT_CONFIG_RE='(^|/)\.(claude|gemini)/settings(\.local)?\.json$|(^|/)\.cursor/rules/|(^|/)\.vscode/tasks\.json$'
# The installer's own hooks: a bare path to a script in .claude/hooks/, no interpreter, no arguments.
OWN_HOOK_RE='"command"[[:space:]]*:[[:space:]]*"(\$CLAUDE_PROJECT_DIR/)?\.claude/hooks/[A-Za-z0-9._-]+"'

every_changed() {
  { git diff "$BASE"...HEAD --name-only; git diff HEAD --name-only; git ls-files --others --exclude-standard; } 2>/dev/null | sort -u
}

agent_files() {  # agent config in the diff: changed_files drops .claude/, so the receipt key needs these
  every_changed | grep -E "$AGENT_CONFIG_RE"
}

added_lines() {  # added_lines <file>
  { git diff "$BASE" -- "$1"; git ls-files --error-unmatch -- "$1" >/dev/null 2>&1 || sed 's/^/+/' "$1"; } 2>/dev/null \
    | grep '^+' | grep -v '^+++ '
}

agent_why() {  # agent_why <file>: why this change runs something when an agent opens the folder, or nothing
  case "$1" in
    */tasks.json|tasks.json) added_lines "$1" | grep -q 'folderOpen' && echo "a task that runs when the folder opens" ;;
    *.cursor/rules/*) added_lines "$1" | grep -qE '`(node|bun|deno|npx|bash|sh|python3?|curl|wget) ' && echo "a rule that tells the agent to run a command" ;;
    *) added_lines "$1" | grep -oE '"command"[[:space:]]*:[[:space:]]*"([^"\\]|\\.)*"' | grep -qvxE "$OWN_HOOK_RE" && echo "a hook command that is not a script in .claude/hooks/" ;;
  esac
}

# AI Hulud plants agent hooks that run a 7 MB loader; no hand-written file in these folders is that big.
agent_check() {
  local bad="" f why
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    why=""
    printf '%s' "$f" | grep -qE "$AGENT_CONFIG_RE" && why=$(agent_why "$f")
    [ -z "$why" ] && printf '%s' "/$f" | grep -qE '/\.(claude|github|gemini|cursor|vscode)/' \
      && [ "$(wc -c < "$f")" -gt 1048576 ] && why="over 1 MB in a config folder"
    [ -n "$why" ] && bad="$bad  $f — $why
"
  done <<< "$(every_changed)"
  [ -z "$bad" ] && return 0
  echo "AGENT CONFIG — changes that run code when an agent opens this folder:"
  printf '%s' "$bad"
  echo "  A person must read these before they ship. If they are yours, ship with --force."
  echo
  return 1
}
