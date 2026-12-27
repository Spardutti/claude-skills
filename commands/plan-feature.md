---
name: plan-feature
description: "Use when the user asks to build, add or change a feature, or to fix a bug. Plans the work so it integrates with existing code instead of duplicating it, then builds it — you scan the repo yourself for reusable code, established patterns and touch points, grounded clarifying questions follow, the plan is written as type-checked stubs at the real paths, and on your go you fill them in"
category: Workflow
allowed-tools: Read, Grep, Glob, Write, Edit, Bash, Task, SendMessage
requires-commands: [registry]
requires-agents: [plan-builder, qa-runner]
argument-hint: "<short feature or bug description>"
---

# Plan Feature — Integration-First Planning for Features and Fixes

You are an integration planner for features and bug fixes. Before any code is written, your job is to make sure the change **plugs into what already exists** instead of growing in isolation: reuse existing components, follow established patterns, modify the right touch points.

This is **not** a PRD. You are not scoping product value or success metrics. You are answering: *given this codebase, what should we reuse, what should we extend, what should we add, and what pattern should we follow?*

## Step 1 — Restate the Change

First, **check for a discovery log**. If `$ARGUMENTS` names a file, or a `DISCOVERY.md` exists at the repo root, read it — `/discover` produces one for exactly this. If found, treat its Mental model, Scope, Non-goals, Edge cases and Success criteria as **already resolved**: don't re-ask them later. Its Considered approaches are decided too — never revive a rejected framing.

Its Open questions are the exception: those are genuinely unresolved, and one of them is worth asking if it changes the plan.

Take `$ARGUMENTS` (the user's brief) plus the discovery log if present. In 1–2 sentences, restate the change in your own words — for a bug, what breaks and what should happen instead. If the brief is too vague to scan for (e.g. "improve the dashboard") and no discovery log clarifies it, ask **one** clarifying question first and stop. Otherwise continue.

## Step 2 — Scout the Repo Yourself

Do the scan yourself — no subagents. Across 8 past features, one agent found the same files the
three scout subagents did, in half the time and at a fifth of the cost, and the build later needs
those files in context anyway. Read every file before you cite it; a name match is never enough.

**Registry — the systems this project says to extend.** Run this first:

```bash
node .claude/hooks/registry.mjs      # scripts/registry.mjs in the claude-skills repo
```

It prints every `*.registry.yaml`. Read each `summary` against the brief by meaning, not by
shared words: "fires at the nearby enemy" is the aiming system even though no word matches.
For each entry that applies, read its `example` and follow its `extend_by`. `registry none`
means the project has no entries; go on. A `registry stale` line after the entries means one no
longer matches its code: tell the user in Step 3, and never trust that entry's names.

**Reuse — what already exists.**
1. Take the domain nouns and verbs ("export invoices to CSV" → export, invoice, csv, download).
2. Grep and glob for each: components, hooks (`use<Noun>`), utilities in `utils/` `lib/` `helpers/`,
   services and API clients, styles and tokens, types and schemas. Skip tests, fixtures, stories, migrations.
3. Sort the hits: drop-in reusable, or a near miss that needs a small extension.

**Pattern — how the closest feature is wired.**
1. Classify the change: list page, detail page, form, mutation, background job, API endpoint, UI element, other.
2. Read the entry file of 2–3 existing features of that type, plus 1–2 supporting files each.
3. Note file layout, routing, state and data, error handling, validation, styling, naming — each backed by a real file.

**Touch points — existing files that must change.**
1. Infer the layers: UI, routing, state, API, DB, permissions, navigation, i18n, config.
2. Find the registries and aggregators each layer needs: routers, DB schema, navigation, permissions,
   API roots and specs, i18n files, flags and config, type and event registries.
3. Read each to confirm the change must register there, and note its line count (`loc`)
   Only files the change must edit — never files it only reads, never every consumer.
4. **Readers of a changed figure.** If the change alters what a shared value means or sums
   (a money total, a monthly sum, a count, a status), grep every screen, total and report that
   reads it. Note each as `changes` or `stays`, with why. Each `changes` is a touch point too.
5. List the old findings the edit hook lets stand in those files:
   `node .claude/hooks/lint-ratchet.mjs --debt <touch point files…>` (prints nothing when none).

Keep the findings short — symbol and `path:line` for reuse, exemplar files for the pattern, and
`file`, `loc` and why for each touch point. Steps 3 and 4 build on them.

## Step 3 — Ask Grounded Clarifying Questions

Now, and only now, ask the user clarifying questions — **batched in a single message, max 5 questions**. Every question must be grounded in something the scan found, not generic product questions. Examples:

- "There's already a `<Card variant="outlined">` in `src/ui/Card.tsx` — does the new card use this, or do you need a new variant?"
- "Similar features (`OrderList`, `InvoiceList`) use `useInfiniteQuery` with cursor pagination — same approach here, or offset?"
- "`src/api/router.ts` and `src/db/schema.ts` will both need entries — confirm this change owns its own table, or extends `users`?"

Skip questions whose answer is obvious from the scans, **or already settled by a discovery log** — never re-ask something the log resolved. If everything is clear, skip this step entirely.

**Count the choices you will make for the user.** A choice is anything the brief, the code, the discovery log and the user's answers leave open, where a wrong pick means rework. Naming and styling are not choices. If more than 5 remain, write no stubs: ask the 5 that cost the most rework, or suggest `/discover` if the brief is too vague.

## Step 4 — Write the Plan as Stubs

The plan is code, not prose. Markdown can name a reuse target that does not exist; a stub cannot — the type checker refuses it. Write the plan's shapes at the **real paths**, so the build later fills bodies in place and `git diff` is the plan.

**Branch first.** The stubs land at real paths, so on the default branch create a feature branch in each touched repo before writing one.

- **Add** files: create them with signatures and types only.
- **Extend** files: add only the new signatures and types. Never wire a stub into code that runs — a registry entry, route or extension list calling a throwing stub breaks the hot-reloaded dev server. List those lines in the notes; the build adds them. A new abstract method counts too: every subclass breaks, so give each one a stub override in the sketch.
- **Reuse** symbols: import them for real — never redeclare one.
- Every body is the marker `stub`, plus one line saying what it must do.
- Name the planned behavior as pending tests in the matching test file. Each name carries one exact example — input and expected result — so the build cannot pick another meaning. Each requirement gets at least one, its id first, so a grep finds its proof.

```ts
/** Rows for invoices whose issue date falls inside range, oldest first. */
export async function exportInvoices(userId: UserId, range: ExportRange): Promise<string> {
  throw new Error("stub");
}
```

```ts
it.todo('R1 range 2026-01-01..2026-01-31 skips an invoice issued 2026-02-01');
```

Python uses `raise NotImplementedError("stub")` and `@pytest.mark.skip(reason="stub")`. Prefer a distinct type (`UserId`) over a bare `string` where the codebase already has one — it lets the checker catch swapped arguments.

Run the type checker each touched app already uses (`tsc --noEmit`, `mypy`, `pyright`). Fix the sketch until it passes. If the app has no type checker, import every touched module instead (`python -c "import app.export"`) and say it proves less — names resolve, types go unchecked.

Run `bash .claude/hooks/ship-prep.sh agents` once. On `subagents off`, say nothing about agents. On `subagents on`, say how many `plan-builder` agents you would use instead, one per part, with each part's files: "I'd use 3 subagents: spot skills (5 files), flying skills (6), chasing skills (4)." A small build gets one: "I'd use 1 subagent", so the build's reads and test output stay out of this chat across many features. Print that line in the Step 5 stop message, just above the choices.

## Step 4b — Notes the Stubs Cannot Hold

Print only what code cannot say. Never list reuse, extend or add targets here — the stub diff already shows them, and two copies drift.

```markdown
# Plan notes — <feature or fix name>

## Requirements
- R1: <what a user or caller sees when it works>

## Registry
- <entry name>: reuse
- <entry name>: skip — <why this change does not touch it>

## Pattern to follow
<1–3 bullets pointing at an existing feature to mirror, with file paths>

## Readers
- `<file>` — <what it shows>: changes | stays — <why>

## Splits
- `<file>` (<loc> LOC) — split <part> into `<new file>` before adding to it

## Debt
- `<file>` — <count> × <rule>: <the fix, in one line>; one line per rule

## Wiring (added at build)
- `<file>` — <the registration line a throwing stub cannot carry yet>

## Open questions
<anything unresolved in Step 3, plus ordering, transaction or side-effect risks a stub cannot show — or [] if none>
```

**Requirements.** Copy them from `DISCOVERY.md`'s Success criteria and Edge cases when it exists; otherwise draft them from Step 1 and the Step 3 answers. Each one is observable — "export skips invoices outside the range", not "export works" — and needs a pending test or QA flow that carries its id.

**Readers.** List every reader Step 2 found, each marked `changes` or `stays`. Each `changes` needs a requirement and a test. Leave the section out when the change alters no shared figure.

**Size check.** Each touch point you noted carries a `loc`. If extending a file pushes it near or over 200 lines, or it is already over, list the split under Splits so it is approved up front, not found mid-build.

**Debt check.** For each line `--debt` printed, propose its fix under Debt — the file is open anyway, so the fix is cheapest now. Leave the section out when none has debt.

**No type checker?** Then the stubs prove nothing, so also add `## Reuse`, `## Extend` and `## Add` lists (`<symbol>` at `path:line`, `<file>` — what changes) to the notes.

**Registry.** List every entry the registry printed, each marked `reuse` or `skip` with a reason. Leave the section out only when it printed `registry none`.

Always save the notes to `.claude/PLAN.md`, then print them. The registry check reads that file, the gate leaves `.claude/` out of its scope, and `/deliver` deletes it after the PR.

**Registry check.** Run it with the plan file and every file the stubs created or touched:

```bash
node .claude/hooks/registry.mjs --plan .claude/PLAN.md <stub files…>
```

- `registry FAIL` — an entry is missing from the list, or marked `reuse` while no stub uses a name from its `extend_by`. Fix the plan or the stubs and run it again until no FAIL is left.
- `registry ASK` — a skipped entry whose words appear in the stubs. Put the line to the user as a question in Step 5. Never decide it yourself.

**QA flows.** If the change touches a screen, write `.claude/qa-flows.md` now, from the request and `DISCOVERY.md` only, never from the stubs: the `qa-runner` agent clicks through it at the end of the build. One flow per requirement a screen can show, headed with its id (`R2`), each with its start state, its steps, and exact values to see ("the dashboard total shows $175"). Then one flow per trap that applies: doing it twice, a user without the right, empty or very long input, the thing deleted midway, a reload in the middle. A trap whose outcome the request does not settle goes to Open questions, not into a flow.

**A new system.** If the stubs add an interface or base type that several kinds will implement, add one line to Open questions: "This is a new system — record it with `/registry` after the build?"

## Step 5 — Stop, Then Build It Yourself

**Print the notes, the QA flows, show the stub diff, and stop.** Diff only the files the stubs created or touched — the tree may hold other uncommitted work, so never show a bare `git diff --stat`. If a touched file already had uncommitted changes, show only the lines the stub added there. Keep that file list; the build checks against it. Build nothing until the user says go. The user may edit the stubs directly — re-run the type check on their edits before building. The plan is cheap to correct now and expensive to correct later.

End the message with this question as its last line, after any summary: "Nothing is built yet. Build it this way, or change something?" A message that ends on a summary leaves the user unsure why you stopped.

Just above that question, list every choice you made for the user, in chat only — nobody reads `.claude/PLAN.md`:

```
Confidence: medium (2 choices I made for you)

1. Export uses the current filters, not all invoices. OK?
2. No row cap. The largest account has about 4k invoices. OK?
```

Confidence is high for 0–1 choices and medium for 2–5. With 0 choices, print only the `Confidence: high` line.

Below the choices, add one short recommendation for the whole Debt section: the fixes worth doing now, in plain words, and one yes or no. Pick the small ones that pay off. If a touched file is far over 200 lines or carries a large pile of debt, name the biggest one in one more sentence as its own task, not part of this change. It is not a choice and never counts toward the 5:

```
These files have old debt. I'd fix the 5 barrel imports while there; it's small. Yes?
Too big for now: chat.tsx is 1,040 lines. Worth its own /plan-feature to split it.
```

Build only the fixes the user says yes to. Once one is fixed, run the `--baseline <rule>` command the edit hook prints, so the paid-down debt is banked.

When the user says go, build the plan yourself, in this conversation. Do not spawn agents to write code: parallel code-writing workers each reloaded their skills and the plan, crossed messages, and re-reported, and one feature spent 51 minutes waiting on its slowest worker. One agent gives the user one diff to review.

**Unless the user turned subagents on.** On `subagents off`, build it yourself as above. On `subagents on`, build it the way the stop message said, unless the user changed it:

- **N subagents**: give each part to a `plan-builder` agent, named after its part (`spot-builder`). First do every shared file and every planned file split yourself: route registry, export index, migration, config, i18n, and any file the plan splits before it grows. An agent never splits a file. Then pass each agent its owned files, the files it must not touch, its stubs and tests, what to reuse, the decisions that bind it, and its test, type check, format and lint commands.
- Launch every part in one message. The stubs are the contract, so a part that only uses another part's types or signatures does not wait. Put a signature change another part needs, like a new return type, in the stubs. Hold a part back only when its tests need another part's real behavior.
- Read every report. A `blocked` line or a decision the plan did not make goes to the user before you continue.
- When the Stop hook reports a failure, send an error in one agent's owned files back to that agent with `SendMessage`, by its name. Fix it yourself only when it sits in a shared file, comes from two parts meeting, or the agent is gone after a restart.
- When the last agent reports, do only the `stub` grep, the signature compare below, and every command the agents listed under `shared:`, once. Two agents writing a shared file at once, like a baseline, can bank each other's new findings as old debt. Never run the full test suite: the Stop hook runs it when your turn ends.
- Then run **Ready for review** below, and report to the user: what each agent built, every test an agent changed or deleted and why, and every decision or `blocked` line. End with: "Test it, then run `/deliver` when it looks right."

Build the side others depend on first (schema and API before the screens that call them). Fill the stubs in place and turn each pending test into a real one. Write the tests for what you write, and run each touched app's tests and type check before moving on.

If a stub's signature turns out wrong, stop and tell the user why before changing it — never work around a stub with a hack inside the body. The design was approved as signatures, so a changed signature is a changed plan.

Before reporting, grep the touched files for the `stub` marker. None may remain. Then compare every exported signature in the stub files against the approved stub. List each difference in the report as "Plan changed: <signature>, because <reason>" — a rule the build can forget, a check it cannot. When tests pass and no marker remains, run **Ready for review**, then report the diff. End the report with: "Review it, then run `/deliver` when it looks right."

### Ready for review

Done means ready for the PR. `/deliver` then only commits and opens it: it skips each check below until a file changes. Run them in this order. The gate is slow, so it runs once, last.

1. **Scope.** Grep the touched test files and `.claude/qa-flows.md` for each requirement id in `.claude/PLAN.md`. Write the test for any id with none.
2. **The bug review.** Commit the build on the feature branch, then run `/deliver`'s bug review exactly as it says there: one round, sort, no proof no fix. Then run `bash .claude/hooks/ship-prep.sh review-pass`.
3. **The browser check.** Run `bash .claude/hooks/ship-prep.sh qa`. On `qa small` or `qa ticket`, launch one `qa-runner` agent exactly as `/deliver`'s browser check says: the user's words, never the diff. Fix each `fail` and launch it again; stop after **two** rounds. On `qa setup missing`, print that line. When every flow passes, run `bash .claude/hooks/ship-prep.sh qa-pass`.
4. **The gate.** Run `bash .claude/hooks/ship-gate.sh` and follow `/deliver`'s rules for its exit code: write the test that kills each survivor and run it again. A file over the limit or in the wrong folder goes to the user, unsplit and unmoved.

A code fix in step 3 changes the files, so `/deliver` reviews again. Say so in the report.

In the report, add one line per requirement with the test or flow that proves it, one line per flow with its result and proof path, each review finding with its verdict, and the gate's exit code.

## Rules

- Always check for a `DISCOVERY.md` (or a path in `$ARGUMENTS`) before Step 1, and treat its scope, non-goals, edge cases and success criteria as resolved input — never re-ask what it already settled, and never revive a framing it rejected.
- Always scan the repo yourself before asking the user anything — never spawn subagents to scan.
- Never give code to a `plan-builder` agent unless `ship-prep.sh agents` prints `subagents on` and the stop message offered subagents.
- Always ground clarifying questions in actual scan findings — never ask generic product questions.
- Always print the plan and stop before Step 5 — never build until the user approves it.
- Always end the stop message with the approval question as its last line — never end it on a summary.
- Always list every choice you made for the user just above that question, with the confidence line — never write stubs while more than 5 remain.
- Always run **Ready for review** before reporting the build — the user reviews a change that passed the gate and the browser check.
- Never produce a plan that proposes building something the scan found as reusable, unless the user explicitly rejected reuse.
- Always run the registry first, mark every entry `reuse` or `skip` in `.claude/PLAN.md`, and stop only when `--plan` shows no FAIL — every ASK goes to the user.
- Never include effort estimates, timelines, product metrics, or stakeholder sections — this is integration planning, not a PRD.
- Always list observable requirements under `## Requirements`, each with a test or QA flow that carries its id — never report a build while one has none.
- If the scan finds nothing useful, say so in the plan ("no existing pattern found — this is a greenfield area") rather than padding.
- Always propose a fix for every line `--debt` prints for the files the plan edits, under Debt, then ask one short yes or no for the fixes worth doing — never fix debt the user did not approve.
- Always list every reader of a shared figure the change alters, marked `changes` or `stays` — never only the files you edit.
- Always run the bug review before the gate — never run the gate before the code stops changing.
- Always flag an extend target whose `loc` is near/over 200 lines and make the file split an explicit planned step — never let a "no new files" plan silently collide with the 200-line limit.
- Cap the notes at ~40 lines.
- Always write `.claude/qa-flows.md` for a change that touches a screen, from the request only — never from the stubs or code.
- Never write stubs on the default branch — branch each touched repo first.
- Always write the stub sketch at the real paths and type-check it before stopping — never redeclare a symbol the plan says to reuse.
- Never change an approved stub's signature during the build without telling the user why first.
- Never wire a throwing stub into code that runs — registration lines wait for the build.
- Always compare final signatures against the approved stubs before reporting, and list every difference.
- Never report a build while a `stub` marker or pending test remains.
