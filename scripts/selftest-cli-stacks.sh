#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "cli: stack picker"
OUT=$(node --input-type=module -e "
import { makeLocalSource } from '$REPO/cli/lib/local.mjs';
import { STACKS, installedStacks, defaultSelection } from '$REPO/cli/lib/stacks.mjs';
import { withRequiredCommands } from '$REPO/cli/lib/install.mjs';
const src = makeLocalSource('$REPO');
const catalog = { skills: await src.fetchSkills(), commands: await src.fetchCommands() };
const say = (ok, label) => console.log((ok ? 'PASS ' : 'FAIL ') + label);
const stack = (n) => STACKS.find((s) => s.name === n);
const pick = (manifest, names) => {
  const sel = defaultSelection(catalog, manifest, names.map(stack));
  return { skills: sel.skills.map((s) => s.dirName), commands: sel.commands.map((c) => c.fileName),
    withDeps: withRequiredCommands(sel.commands, catalog.commands).map((c) => c.fileName) };
};
const skillIds = catalog.skills.map((s) => s.dirName);
const visible = catalog.commands.filter((c) => !c.picker).map((c) => c.fileName);

for (const s of STACKS) for (const n of s.skills) say(skillIds.includes(n), s.name + ' names ' + n + ', which exists');
say(!skillIds.includes('git-merge-conflicts'), 'git-merge-conflicts is gone from the catalog');
for (const s of catalog.skills) {
  const inStack = STACKS.some((st) => st.skills.includes(s.dirName));
  say(inStack || s.category === 'Foundations', s.dirName + ' is in a stack or is Foundations, so it never lands in every project by accident');
}

const bare = pick(null, ['Core only']);
say(['code-structure','debugging','research','security-practices','testing-best-practices','design-variants']
  .every((n) => bare.skills.includes(n)), 'Core only gets every foundation skill and design-variants');
say(!bare.skills.some((n) => ['react','sql','fastapi','typescript-best-practices'].includes(n)), 'and no stack skill');
say(visible.every((f) => bare.commands.includes(f)), 'and every visible command');
say(!bare.commands.includes('test-review.md'), 'test-review is not picked on its own');
say(bare.withDeps.includes('test-review.md'), 'but /optimize brings it in');
say(!bare.withDeps.includes('skill-report.md'), 'skill-report is off unless ticked');
const had = pick({ skills: [], commands: ['skill-report.md'], agents: [], known: null }, []);
say(had.commands.includes('skill-report.md'), 'and a project that ticked it keeps it');

const both = pick(null, ['FastAPI', 'React front end']);
say(['fastapi','sql','react','tanstack-query','tanstack-router','typescript-best-practices']
  .every((n) => both.skills.includes(n)), 'FastAPI + React brings both stacks');
say(!both.skills.includes('drf-best-practices'), 'and not Django');

const old = pick({ skills: ['react'], commands: ['deliver.md'], agents: [], known: null }, []);
say(old.skills.join() === 'react', 'an old manifest is not flooded with skills it never had: ' + old.skills.join());
say(old.commands.join() === 'deliver.md', 'nor with commands: ' + old.commands.join());

const dropped = pick({ skills: [], commands: [], agents: [], known: ['debugging', 'deliver.md'] }, []);
say(!dropped.skills.includes('debugging') && dropped.skills.includes('research'), 'a removed foundation skill stays out, a new one comes in');
say(!dropped.commands.includes('deliver.md') && dropped.commands.includes('discover.md'), 'same for commands');

const reactAndExpress = { skills: ['react','tanstack-query','tanstack-router','typescript-best-practices','express','drizzle-orm','sql'], commands: [], agents: [], known: null };
const untick = pick(reactAndExpress, ['Express API']);
say(!untick.skills.includes('react') && !untick.skills.includes('tanstack-query'), 'unticking an installed stack removes its skills: ' + untick.skills.join());
say(untick.skills.includes('typescript-best-practices') && untick.skills.includes('express'), 'but keeps the ones a ticked stack still needs');

const ticked = installedStacks({ skills: ['fastapi', 'sql', 'react'] }).map((s) => s.name);
say(ticked.join() === 'FastAPI', 'a re-run ticks only stacks fully installed: ' + ticked.join());
" 2>&1)
while IFS= read -r line; do
  N=$((N+1))
  case "$line" in
    "PASS "*) PASS=$((PASS+1)); printf '  ok   %s\n' "${line#PASS }" ;;
    *) FAIL=$((FAIL+1)); printf '  FAIL %s\n' "${line#FAIL }" ;;
  esac
done <<< "$OUT"

echo "cli --list"
CL="$TMP/cli_list"; rm -rf "$CL"; mkdir -p "$CL"
OUT=$(cli_run "$CL" --list </dev/null)  # no stdin: a broken flag falls into the picker and must fail, not hang
for id in react express fastapi django astro docker core; do
  cli_case "--list names the $id stack" "  $id " "$OUT"
done
cli_case "--list shows what a stack installs" "tanstack-query" "$OUT"
cli_case "--list shows what every project gets" "Always: " "$OUT"
cli_case "--list shows the commands" "deliver" "$OUT"
N=$((N+1))
if [ -z "$(ls -A "$CL")" ]; then PASS=$((PASS+1)); printf '  ok   %s\n' "--list writes nothing"
else FAIL=$((FAIL+1)); printf '  FAIL %s — found: %s\n' "--list writes nothing" "$(ls -A "$CL" | tr '\n' ' ')"; fi
