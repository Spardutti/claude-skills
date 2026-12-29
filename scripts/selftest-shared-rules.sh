#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "shared edit rules"
SR="$TMP/shared_rules"; rm -rf "$SR"; mkdir -p "$SR/scripts" "$SR/.claude" "$SR/src/routes"
cp "$HERE/lint-ratchet.mjs" "$HERE/lint-runners.mjs" "$HERE/lint-rules.mjs" "$HERE/text-rules.mjs" "$HERE/test-checks.mjs" "$HERE/ratchet-baseline.mjs" "$SR/scripts/"
cat > "$SR/.claude/edit-rules.shared.json" <<'J'
{ "text": [
  { "id": "no-todo", "files": "\\.ts$", "pattern": "TODO", "message": "shared: no TODO" },
  { "id": "route-no-fetch", "files": "{routes}", "pattern": "fetch\\(", "message": "shared: routes call the client" }
] }
J
printf '# rules: no-todo route-no-fetch\n' > "$SR/.lint-baseline"
echo '// TODO later' > "$SR/src/a.ts"; echo 'fetch("/x")' > "$SR/src/routes/r.ts"

sr() {  # sr <label> <expected exit> <expected substring> <args...>
  local label="$1" want="$2" sub="$3"; shift 3
  N=$((N+1))
  out=$(env -C "$SR" node "$SR/scripts/lint-ratchet.mjs" "$@" 2>&1); rc=$?
  if [ "$rc" = "$want" ] && case "$out" in *"$sub"*) true ;; *) false ;; esac; then PASS=$((PASS+1)); printf '  ok   %s\n' "$label"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — want exit %s ~ %s, got exit %s: %s\n' "$label" "$want" "$sub" "$rc" "$(printf '%s' "$out" | tr '\n' ' ')"; fi
}

sr "a shared rule fires with no project file"        1 "shared: no TODO" --file src/a.ts
sr "a rule with an unset role names itself"           0 "NOTE — shared rule route-no-fetch: no {routes} role in .edit-rules.json" --baseline-new
sr "and does not judge the file"                      0 "" --file src/routes/r.ts
echo '{ "roles": { "routes": "^src/routes/" } }' > "$SR/.edit-rules.json"
sr "a set role applies the rule to its files"         1 "shared: routes call the client" --file src/routes/r.ts
echo '{ "off": ["no-todo"] }' > "$SR/.edit-rules.json"
sr "off turns one shared rule off"                    0 "" --file src/a.ts
echo '{ "text": [{ "id": "no-todo", "files": "\\.ts$", "pattern": "TODO", "message": "own: no TODO" }] }' > "$SR/.edit-rules.json"
sr "a project rule with the same id replaces it"      1 "own: no TODO" --file src/a.ts
N=$((N+1)); case "$out" in *"shared: no TODO"*) FAIL=$((FAIL+1)); echo "  FAIL and the shared one is silent — $out" ;; *) PASS=$((PASS+1)); echo "  ok   and the shared one is silent" ;; esac

echo "cli: shared rules on install and sync"
CS="$TMP/cli_shared"; rm -rf "$CS"; mkdir -p "$CS"; git -C "$CS" init -q
( cd "$CS" && timeout 120 node "$CLI" --local="$REPO" --stacks=frontend --yes </dev/null >/dev/null 2>&1 )
F="$CS/.claude/edit-rules.shared.json"
ids() { node -e 'const r=require(process.argv[1]); console.log([...r.text, ...r.lessons].map((x) => x.id).join(" "))' "$1" 2>/dev/null; }
has_ids() {  # has_ids <label> <want: yes|no> <id>
  N=$((N+1))
  case " $(ids "$F") " in *" $3 "*) got=yes ;; *) got=no ;; esac
  if [ "$got" = "$2" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s — shared file: %s\n' "$1" "$(ids "$F")"; fi
}
has_ids "general rules ship to every project"         yes no-file-header
has_ids "an installed skill's rules ship"             yes field-error-as-toast
has_ids "a skill not installed ships none"            no  multi-write-in-transaction
echo '{ "text": [], "lessons": [] }' > "$F"; echo '{ "off": ["no-file-header"] }' > "$CS/.edit-rules.json"
( cd "$CS" && node "$CLI" --local="$REPO" --sync >/dev/null 2>&1 )
has_ids "sync rewrites the shared file"                yes no-file-header
N=$((N+1))
if [ "$(cat "$CS/.edit-rules.json")" = '{ "off": ["no-file-header"] }' ]; then PASS=$((PASS+1)); echo "  ok   sync never touches .edit-rules.json"
else FAIL=$((FAIL+1)); echo "  FAIL sync never touches .edit-rules.json — $(cat "$CS/.edit-rules.json")"; fi

echo "harvest"
HV="$TMP/harvest"; rm -rf "$HV"; mkdir -p "$HV/a" "$HV/b/node_modules/x"
echo '{ "text": [{ "id": "brand-new", "files": "x", "share": true, "message": "m" }, { "id": "no-file-header", "files": "x", "share": true, "message": "m" }], "lessons": [{ "id": "only-here", "files": "x", "message": "m" }] }' > "$HV/a/.edit-rules.json"
echo '{ "lessons": [{ "id": "brand-new", "files": "x", "share": true, "message": "m" }] }' > "$HV/b/.edit-rules.json"
echo '{ "lessons": [{ "id": "in-deps", "files": "x", "share": true, "message": "m" }] }' > "$HV/b/node_modules/x/.edit-rules.json"
OUT=$(node "$HERE/harvest-rules.mjs" "$HV")
N=$((N+1))
if [ "$(printf '%s\n' "$OUT" | grep -E '^[a-z0-9]' | cut -d'(' -f1)" = "$(printf 'brand-new \n1 rule')" ] && [[ "$OUT" == *"2 repo(s)"* ]]; then PASS=$((PASS+1)); echo "  ok   harvest lists only new shared rules, grouped across repos"
else FAIL=$((FAIL+1)); echo "  FAIL harvest lists only new shared rules, grouped across repos — $OUT"; fi

echo "shipped shared rules"
OUT=$(node --input-type=module -e "
import { brokenRules } from '$HERE/text-rules.mjs';
import { readdirSync, readFileSync } from 'node:fs';
const D = '$HERE/../rules/', rules = readdirSync(D).flatMap((f) => JSON.parse(readFileSync(D + f)).text);
const say = (ok, label) => console.log((ok ? 'PASS ' : 'FAIL ') + label);
const broken = brokenRules(rules);
say(broken.length === 0, 'every shipped text rule catches its bad example and passes its good one ' + broken.join('; '));
const hits = (id, line) => new RegExp(rules.find((r) => r.id === id).pattern).test(line);
const cases = [
  ['error-hides-loaded-data', 'if (board.isError) return <LoadError what=\"x\" />;', true],
  ['error-hides-loaded-data', '{consent.isError && <p role=\"alert\">Try again</p>}', false],
  ['error-hides-loaded-data', '<DocGrid docs={list.isError ? [] : list.data} />', true],
  ['error-hides-loaded-data', '{board.isError && !board.data && <LoadError what=\"x\" />}', false],
  ['error-hides-loaded-data', ') : tickets.isError && !tickets.data ? (', false],
  ['no-mock-own-module', 'vi.mock(\"@/stores/session.ts\", () => ({', true],
  ['no-mock-own-module', 'jest.mock(\"../api/client\")', true],
  ['no-mock-own-module', 'vi.mock(\"@tanstack/react-router\")', false],
  ['no-hardcoded-localhost', 'url: \"http://localhost:7879/auth/signup\",', true],
  ['no-hardcoded-localhost', 'url: \"/auth/signup\",', false],
];
for (const [id, line, want] of cases) say(hits(id, line) === want, id + (want ? ' flags ' : ' passes ') + line);
" 2>&1)
while IFS= read -r line; do
  N=$((N+1))
  case "$line" in
    "PASS "*) PASS=$((PASS+1)); printf '  ok   %s\n' "${line#PASS }" ;;
    *) FAIL=$((FAIL+1)); printf '  FAIL %s\n' "${line#FAIL }" ;;
  esac
done <<< "$OUT"

SHIPPED=$(grep -o '"prepack": "[^"]*' "$HERE/../cli/package.json" | grep -o '\.\./scripts/[^ ]*' | sed 's|^\.\./scripts/||')
HEADERS=$(env -C "$HERE" node -e '
const fs = require("fs");
const rule = JSON.parse(fs.readFileSync("../rules/general.json", "utf8")).text.find((r) => r.id === "no-file-header");
const hits = process.argv.slice(1).filter((f) => new RegExp(rule.files).test(f) && new RegExp(rule.pattern).test(fs.readFileSync(f, "utf8")));
console.log(hits.join(" "));' $SHIPPED)
sl_ok "no shipped script opens with a header comment (${HEADERS:-none})" test -z "$HEADERS"
for s in ship-gate.sh gauntlet.sh; do
  sl_ok "$s --help prints its settings and runs nothing" bash -c "bash '$HERE/$s' --help < /dev/null | grep -q GAUNTLET_"
done
