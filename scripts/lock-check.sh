#!/usr/bin/env bash

INPUT=$(cat)
LOCKED='(\.claude/gauntlet\.conf|\.line-limit-baseline|\.lint-baseline|\.mutmut-baseline|\.dependency-cruiser-known-violations\.json)'

deny() {
  printf 'LOCKED — %s sets the gate'"'"'s own rules. Never change it to get past a check: fix the code.\nIf the rule itself is wrong, tell the user why. They change this file by hand.\n' "$1" >&2
  exit 2
}

FILE=$(printf '%s' "$INPUT" | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' \
       | head -1 | sed 's/.*:[[:space:]]*"//; s/"$//')
if [ -n "$FILE" ]; then
  printf '%s\n' "$FILE" | grep -Eq "$LOCKED\$" && deny "$FILE"
  exit 0
fi

# Shell writes only: a script's own --baseline, run on purpose by /add-rule and /deliver, is allowed.
CMD=$(printf '%s' "$INPUT" | grep -o '"command"[[:space:]]*:[[:space:]]*".*' | head -1)
HIT=$(printf '%s' "$CMD" | grep -Eo "$LOCKED" | head -1)
[ -z "$HIT" ] && exit 0
printf '%s' "$CMD" | grep -Eq ">[[:space:]]*[^[:space:]]*$LOCKED|(sed|perl)[[:space:]]+-[a-zA-Z]*i|(^|[^[:alnum:]_-])(tee|mv|cp|rm|truncate|ln)[[:space:]]" \
  && deny "$HIT"
exit 0
