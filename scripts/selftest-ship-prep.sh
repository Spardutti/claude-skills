#!/usr/bin/env bash
[ -n "${SELFTEST_SANDBOX:-}" ] || { echo "$(basename "$0"): run it through scripts/gauntlet-selftest.sh, never on its own" >&2; exit 1; }

echo "ship-gate --scope and ship-prep.sh"
newrepo sg_prep
mkdir -p src .claude
printf 'l1\nl2\nl3\nl4\nl5\n' > src/a.ts
printf 'g\n' > src/routeTree.gen.ts
git add -A; git commit -qm base; git branch -q develop; git checkout -qb feat/p
PREP_BASE=$(git rev-parse develop)
sed -i '3s/.*/changed/' src/a.ts
printf 'b1\nb2\nb3\n' > src/b.ts
printf 't\n' > src/a.test.ts
printf 'g2\n' > src/routeTree.gen.ts
printf 'notes\n' >> README.md
mkdir -p db; printf 'FROM x\n' > Dockerfile; printf 'select 1;\n' > db/001.sql; printf 'm\n' > 'src/my file.ts'
printf '{}\n' > package-lock.json; printf '\211PNG\000\001' > logo.png
git add -A; git commit -qm work
printf 'c1\nc2\n' > src/c.ts
printf 'x\n' > .claude/x.ts

out=$(bash "$SG" --scope 2>&1)
want=$(printf 'base %s\n' "$PREP_BASE"; printf '%s\t%s\n' Dockerfile '1 (new)' README.md 2 db/001.sql '1 (new)' src/a.test.ts '1 (new)' \
  src/a.ts 3 src/b.ts '1-3 (new)' src/c.ts '1-2 (new)' 'src/my file.ts' '1 (new)' | sort)
got=$(printf '%s\n' "$out" | head -1; printf '%s\n' "$out" | sed 1d | sort)
N=$((N+1))
if [ "$got" = "$want" ]; then PASS=$((PASS+1)); echo "  ok   --scope names every changed text file with its new-side lines; generated, tooling, locks and binaries left out"
else FAIL=$((FAIL+1)); printf '  FAIL --scope output\n       want: %s\n       got:  %s\n' "$want" "$got"; fi

SP="$HERE/ship-prep.sh"
git init -q --bare "$TMP/prep-origin.git"; git remote add origin "$TMP/prep-origin.git"
git push -q origin develop develop:main 2>/dev/null
cat > bin/gh <<G
#!/bin/sh
printf '%s\n' "\$*" >> "$TMP/prep-gh-args"
case "\$1 \$2" in "auth status") exit \${PREP_GH_AUTH:-0} ;; "pr view") echo "OPEN #12 https://x/pull/12" ;; esac
G
chmod +x bin/gh; rm -f "$TMP/prep-gh-args"
mkdir -p "$HOME/.claude"; echo 'GAUNTLET_SHIP_LOG=1' > "$HOME/.claude/gauntlet.conf"
prep_has() {  # prep_has <label> <output> <expected line>
  N=$((N+1))
  if printf '%s\n' "$2" | grep -qxF -- "$3"; then PASS=$((PASS+1)); printf '  ok   %s\n' "$1"
  else FAIL=$((FAIL+1)); printf '  FAIL %s\n       want line: %s\n       got: %s\n' "$1" "$3" "$2"; fi
}

out=$(bash "$SP" start 2>&1); rc=$?
prep_has "start names the branch" "$out" "branch feat/p"
prep_has "and the base, preferring the dev branch" "$out" "base develop (main main)"
prep_has "and how far it is from the base" "$out" "ahead 1, behind 0 of origin/develop"
prep_has "and every uncommitted file" "$out" "uncommitted 3"
prep_has "and whether gh is logged in" "$out" "gh logged in"
prep_has "and this branch's PR" "$out" "pr OPEN #12 https://x/pull/12"
sl_ok "start exits 0" test "$rc" = 0
sl_ok "start sets the /deliver mark" bash "$HERE/ship-mark.sh" check
sl_ok "and opens the ship log" test -f "$HOME/.claude/ship-logs/open/prep-origin__feat-p.json"
sl_ok "gh is asked exactly these, in order" test "$(cat "$TMP/prep-gh-args")" = "$(printf 'auth status\npr view --json state,number,url -q .state+" #"+(.number|tostring)+" "+.url')"
out=$(PREP_GH_AUTH=1 bash "$SP" start 2>&1)
prep_has "a missing gh login is named, not a stop" "$out" "gh NOT logged in: pr, merge and release cannot run"
rm -f "/tmp/claude-ship-$(printf '%s %s' "$(cd "$(git rev-parse --git-common-dir)" && pwd)" feat/p | cksum | cut -d' ' -f1)"
bash "$SP" start | head -1 >/dev/null
sl_ok "start piped into head still sets the mark" bash "$HERE/ship-mark.sh" check

mkdir -p .claude/skills/ts; printf -- '---\nname: ts\n---\n' > .claude/skills/ts/SKILL.md
out=$(bash "$SP" scope 2>&1); rc=$?
prep_has "scope prints the gate's scope" "$out" "$(printf 'src/b.ts\t1-3 (new)')"
N=$((N+1)); case "$out" in *"skill "*) FAIL=$((FAIL+1)); echo "  FAIL scope names no skill to audit — $out" ;; *) PASS=$((PASS+1)); echo "  ok   scope names no skill to audit" ;; esac
prep_has "it names the review to run" "$out" "review /code-review medium origin/develop...feat/p"
sl_ok "with GAUNTLET_SUBAGENTS unset, the gate stays in the main chat" test -z "$(printf '%s\n' "$out" | grep -x 'gate agent')"
echo 'GAUNTLET_SUBAGENTS=1' > .claude/gauntlet.conf
prep_has "GAUNTLET_SUBAGENTS=1 hands the gate to an agent" "$(bash "$SP" scope 2>&1)" "gate agent"
prep_has "and tells /plan-feature it may build with agents" "$(bash "$SP" agents 2>&1)" "subagents on"
rm .claude/gauntlet.conf
prep_has "unset, /plan-feature builds it alone" "$(bash "$SP" agents 2>&1)" "subagents off"
DIFF=$(printf '%s\n' "$out" | sed -n 's/^diff //p')
sl_ok "the diff file holds a committed and an untracked file" test -n "$(grep -l 'b2' "$DIFF" 2>/dev/null)" -a -n "$(grep -l 'c2' "$DIFF" 2>/dev/null)"
sl_ok "a path with a space reaches the diff" test -n "$(grep -l '^+m$' "$DIFF" 2>/dev/null)"
out=$(CLAUDE_PROJECT_DIR="$PWD/src" bash "$SP" scope 2>&1); SUBDIFF=$(printf '%s\n' "$out" | sed -n 's/^diff //p')
sl_ok "from a project in a subfolder the diff still holds the files" test -n "$(grep -l 'b2' "$SUBDIFF" 2>/dev/null)"
sl_is "only the review step is started" "$HOME/.claude/ship-logs/open/prep-origin__feat-p.json" '!r.steps.audit && r.steps.review.start'
git checkout -qb chore/release-v9; bash "$SP" start >/dev/null 2>&1; bash "$SP" scope >/dev/null 2>&1
sl_ok "a release branch opens no log, so it starts no review step" test ! -e "$HOME/.claude/ship-logs/open/prep-origin__chore-release-v9.json"
git checkout -q feat/p
git checkout -q --detach
out=$(bash "$SP" start 2>&1); rc=$?
sl_ok "a detached HEAD stops start with deliver.md's message" test "$rc" = 1 -a -n "$(printf '%s' "$out" | grep 'Detached HEAD')"
git checkout -q feat/p
rm -rf bin/gh "$HOME/.claude/gauntlet.conf" "$HOME/.claude/ship-logs"

newrepo sg_prep_plan
mkdir -p src; printf 'l1\n' > src/a.ts
git add -A; git commit -qm base; git branch -q develop; git checkout -qb feat/plan
PLAN_LINE="plan none: this branch adds files and no /plan-feature marked the registry"
plan_is() {  # plan_is <label> <expected plan lines>
  sl_ok "$1" test "$(bash "$SP" scope 2>&1 | grep '^plan ')" = "$2"
}
printf 'b\n' > src/b.ts
plan_is "a new file in a project with no registry prints no warning" ""
rm src/b.ts
printf 'name: aim\nsummary: s\nlocation: src/\n' > src/aim.registry.yaml
git add -A; git commit -qm entry; git branch -qf develop
printf 'l2\n' >> src/a.ts
plan_is "a changed file with no new file prints no warning" ""
printf 'b\n' > src/b.ts
plan_is "a new file with entries and no plan warns" "$PLAN_LINE"
printf '# Plan\n\n## Build order\n' > .claude/PLAN.md
plan_is "a plan with no registry marks still warns" "$PLAN_LINE"
printf '## Registry\n- aim: skip — not aiming\n' > .claude/PLAN.md
plan_is "a plan that marked the registry silences it" ""
sl_ok "the plan stays out of the gate's scope, so it can live until the PR" test -z "$(bash "$SP" scope 2>&1 | grep PLAN.md)"

newrepo sg_prep_qa
mkdir -p src; printf 'l1\n' > src/a.ts
git add -A; git commit -qm base; git branch -q develop; git checkout -qb feat/qa
QA_MISSING="qa setup missing: no .claude/qa.md, so this ship has no browser check; run /qa-setup"
qa_is() {  # qa_is <label> <expected qa lines>
  sl_ok "$1" test "$(bash "$SP" scope 2>&1 | grep '^qa ')" = "$2"
}
printf 'l2\n' >> src/a.ts
qa_is "no screen file changed: no browser check" "qa none"
printf '<p/>\n' > src/Card.tsx
qa_is "a changed screen file without qa.md asks for /qa-setup" "$(printf 'qa small\n%s' "$QA_MISSING")"
printf 'start: npm run dev\n' > .claude/qa.md
qa_is "with qa.md it is a small check" "qa small"
printf '1. Add an expense\n' > .claude/qa-flows.md
qa_is "planned flows make it a ticket check" "qa ticket"
rm src/Card.tsx
qa_is "planned flows count even with no screen file" "qa ticket"
mkdir -p web/.claude; mv .claude/qa.md .claude/qa-flows.md web/.claude/
qa_is "a project in a subfolder reads its own .claude" "qa none"
printf '<p/>\n' > web/Card.vue
sl_ok "and finds its flows there" test "$(CLAUDE_PROJECT_DIR="$PWD/web" bash "$SP" scope 2>&1 | grep '^qa ')" = "qa ticket"

newrepo sg_prep_qa_pass
mkdir -p src .claude; printf 'l1\n' > src/a.ts; printf 'start: npm run dev\n' > .claude/qa.md
git add -A; git commit -qm base; git branch -q develop; git checkout -qb feat/qa-pass
printf '<p/>\n' > src/Card.tsx; printf 'p{}\n' > src/card.css
sl_ok "qa alone prints the qa line" test "$(bash "$SP" qa 2>&1)" = "qa small"
bash "$SP" qa-pass >/dev/null
qa_is "a recorded pass skips the browser check" "qa passed, not re-run: nothing changed since the browser check passed"
printf 'p{color:red}\n' > src/card.css
qa_is "a css edit after the pass runs it again" "qa small"
bash "$SP" qa-pass >/dev/null
printf '<b/>\n' > src/Card.tsx
qa_is "a screen edit after the pass runs it again" "qa small"

review_line() { bash "$SP" scope 2>&1 | grep '^review '; }
sl_ok "no recorded review names the review to run" test "$(review_line | cut -d" " -f1-3)" = "review /code-review medium"
bash "$SP" review-pass >/dev/null
sl_ok "a recorded review skips the review" test "$(review_line)" = "review passed, not re-run: nothing changed since the bug review"
printf 'l2\n' >> src/a.ts
sl_ok "a source edit after the review runs it again" test "$(review_line | cut -d" " -f1-3)" = "review /code-review medium"
