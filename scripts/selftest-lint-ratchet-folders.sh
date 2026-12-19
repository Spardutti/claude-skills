#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "the lint ratchet in a monorepo: each project's own linter"
MR="$TMP/mr"; rm -rf "$MR"; mkdir -p "$MR/scripts" "$MR/web/src" "$MR/api" "$MR/.claude/skills/code-structure"
echo x > "$MR/.claude/skills/code-structure/SKILL.md"; echo '{}' > "$MR/web/package.json"; echo '{}' > "$MR/package.json"
cp "$HERE/lint-ratchet.mjs" "$HERE/lint-runners.mjs" "$HERE/lint-rules.mjs" "$HERE/text-rules.mjs" "$HERE/test-checks.mjs" "$HERE/ratchet-baseline.mjs" "$MR/scripts/"
printf '# rules: max-params\n' > "$MR/.lint-baseline"

linter_in() {  # linter_in <dir> <name>: a stub that logs its folder and arguments, then prints <dir>/out.json
  mkdir -p "$MR/$1/node_modules/.bin"
  printf '#!/bin/sh\n{ echo "cwd[$(basename "$PWD")]"; for a in "$@"; do case "$a" in -c|-f|json|--rule|{*|/*) ;; *) printf "arg[%%s]\\n" "$a" ;; esac; done; } >> "%s/calls.log"\ncat out.json\n' "$MR" > "$MR/$1/node_modules/.bin/$2"
  chmod +x "$MR/$1/node_modules/.bin/$2"
}
params() {  # params <dir> <file, relative to the repo> <hits>: what the eslint stub in <dir> reports
  local m="" i
  for i in $(seq "$3"); do m="$m{\"ruleId\":\"max-params\",\"line\":$i,\"message\":\"too many\"},"; done
  printf '[{"filePath":"%s/%s","messages":[%s]}]' "$MR" "$2" "${m%,}" > "$MR/$1/out.json"
}
mr() {  # mr <label> <expected exit> <expected substring> <args...>
  local label="$1" want="$2" sub="$3"; shift 3
  N=$((N+1))
  out=$(env -C "$MR" node "$MR/scripts/lint-ratchet.mjs" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ] && case "$out" in *"$sub"*) true ;; *) false ;; esac; then PASS=$((PASS+1)); printf '  ok   %s\n' "$label"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — want exit %s ~ %s, got exit %s: %s\n' "$label" "$want" "$sub" "$rc" "$(printf '%s' "$out" | tr '\n' ' ')"; fi
}
mr_same() {  # mr_same <label> <want> <got>
  N=$((N+1))
  if [ "$3" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want %s\n       got  %s\n' "$1" "$(printf '%s' "$2" | tr '\n' ' ')" "$(printf '%s' "$3" | tr '\n' ' ')"; fi
}
calls() { cat "$MR/calls.log" 2>/dev/null; rm -f "$MR/calls.log"; }

linter_in web eslint; params web web/src/a.ts 1
mr "ESLint only in web/ still blocks a new finding there" 1 "web/src/a.ts:1  too many" --file web/src/a.ts
mr_same "it runs from web/, on the file's path inside web/" "$(printf '%s\n' 'cwd[web]' 'arg[src/a.ts]')" "$(calls)"
echo 'export const x = 1' > "$MR/api/x.ts"
mr "a file no project's linter owns passes" 0 "" --file api/x.ts
mr_same "and no linter runs for it" "" "$(calls)"

linter_in . eslint; params . web/src/a.ts 1; params web web/src/a.ts 1; rm -f "$MR/.lint-baseline"
mr "--baseline lints the root and web/ each" 0 "1 rule/file pair(s)" --baseline max-params
mr_same "each folder lints itself once" "$(printf '%s\n' 'cwd[mr]' 'arg[.]' 'cwd[web]' 'arg[.]')" "$(calls)"
mr_same "a web/ file the root's linter also saw is counted once, by web/'s" "1 max-params web/src/a.ts" "$(grep -v '^#' "$MR/.lint-baseline")"

rm -rf "$MR/node_modules" "$MR/web/node_modules"; linter_in web oxlint
printf '{"diagnostics":[],"number_of_files":1}' > "$MR/web/out.json"
printf '# rules: weak-assert-js\n' > "$MR/.lint-baseline"
mr "a baseline with no lint debt is not called re-counted" 0 "Recording old code" --baseline-new
N=$((N+1)); case "$out" in *Re-counting*) FAIL=$((FAIL+1)); echo "  FAIL no re-count note for debt nobody counted — $out" ;; *) PASS=$((PASS+1)); echo "  ok   no re-count note for debt nobody counted" ;; esac
mr_same "the baseline names web/'s linter" "# linter: oxlint" "$(grep '^# linter' "$MR/.lint-baseline")"
