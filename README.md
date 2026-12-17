# Claude Skills

Guardrails for Claude Code — best-practice skills, planning commands, and delivery gates.

[![npm version](https://img.shields.io/npm/v/@spardutti/claude-skills)](https://www.npmjs.com/package/@spardutti/claude-skills)
[![npm downloads](https://img.shields.io/npm/dm/@spardutti/claude-skills)](https://www.npmjs.com/package/@spardutti/claude-skills)
[![license](https://img.shields.io/npm/l/@spardutti/claude-skills)](./LICENSE)

Coding agents are good at writing code. They are much worse at holding to
engineering discipline — reading the codebase before changing it, keeping to
current idioms, proving a test would actually catch a break.

This installs both halves into your project: **current technical guidance**, and
**the enforcement that makes it stick**. Guidance your agent can skip is a
suggestion. Every skill here loads behind a hook that requires it to be applied,
and nothing reaches a PR without passing a gate that ran for real.

## Contents

- [Quick Start](#quick-start)
- [Why This Exists](#why-this-exists)
- [Skill Catalog](#skill-catalog)
- [Commands](#commands)
- [How It Works](#how-it-works)
- [Hooks & Internals](./HOOKS.md)
- [Repository Layout](#repository-layout)
- [Getting Help](#getting-help)
- [Contributing](#contributing)

## Quick Start

Run from any project directory:

```bash
npx @spardutti/claude-skills
```

```text
  Always included: Code Structure, Debugging, Design Variants, Research, Security Practices,
  Testing Best Practices, and the commands.

? What are you building?
  ◉ React front end  a web UI in React
  ◯ Express API      a Node back end on Express
  ◉ FastAPI          a Python API on FastAPI
  ◯ Django           a Python back end on Django REST
  ◯ Astro site       a content site in Astro
  ◯ Docker           the app runs in containers
  ◯ Core only        no framework: scripts, CLIs, tooling
```

Pick what you are building, not which skills:

| Stack | Brings |
|-------|--------|
| React front end | `react`, `tanstack-query`, `tanstack-router`, `typescript-best-practices` |
| Express API | `express`, `drizzle-orm`, `sql`, `typescript-best-practices` |
| FastAPI | `fastapi`, `sql` |
| Django | `drf-best-practices`, `sql` |
| Astro site | `astro`, `web-seo`, `typescript-best-practices` |
| Docker | `docker-best-practices` |
| Core only | nothing extra — the always-included skills and commands |

### Or ask Claude

Install the plugin once per machine:

```bash
claude plugin marketplace add Spardutti/claude-skills
claude plugin install spardutti-skills@spardutti
```

Then, in any project, say "install the skills" or "update the skills". Claude reads the project, proposes stacks, and runs the installer after you agree.

Then the CLI shows everything it will install. Pick **Install**, or **Change the list** to tick and untick single skills and commands. It also installs the subagents the commands need and the **hooks**, and writes `.claude/gauntlet.conf` with the defaults (200 lines per file). Change them there, or once for every project in `~/.claude/gauntlet.conf`. Run it again in the same project to add a stack: what you have stays ticked.

## Why This Exists

**A model's knowledge is frozen and averaged.** Ask for React and it reaches for
`useEffect` and manual `useMemo`. Ask for TypeScript and it assumes 5.x. The code
compiles, passes review, and is two years out of date. Skills fix that: tight,
opinionated playbooks pinned to current practice for one tool each — React 19.2 and
the Compiler, TypeScript 7.0, TanStack Query v5, Drizzle, FastAPI, SQL. Each one
names the versions it covers, and a release fails when one is a major version behind.

**But guidance nobody checks is a suggestion.** An agent under deadline pressure
skips the playbook, writes the test after the code, and reports a pass. So the same
install adds three checks:

- A gate that blocks the first edit until your skills have been applied to the file
  being written — not just read.
- A `Stop` hook that runs your typecheck and tests on the changed files every turn,
  and refuses to let the turn end red.
- A delivery gate that **changes your code on purpose and checks whether any test
  notices.** When none do, the PR does not open. The same gate runs one
  `/code-review` round for logic bugs and fixes what it finds.

The last one is what a green test run alone does not tell you: whether the tests would catch a break.

## Skill Catalog

**18 skills**, grouped the same way the installer presents them.

Skills marked **(bundle)** load a short entry point every time and reference files only when a task needs them.

### Frontend

| Skill | What it covers |
|-------|----------------|
| `react` (bundle) | React 19.2 — `use`, Actions, `ref` as prop, Rules of Hooks, React Compiler v1.0, component splitting, `useEffect` avoidance, performance, loading/empty states, Zustand, Tailwind v4 tokens; bundle covers forms (React Hook Form + Zod) and shadcn/ui (Base UI vs Radix, `cva`, `cn()`) |
| `tanstack-query` (bundle) | TanStack Query v5 — queries, mutations (pessimistic & optimistic), `useInfiniteQuery`/`useSuspenseQuery`, query-key factories, v4→v5 migration |
| `tanstack-router` | File-based routing, type-safe navigation, loaders & caching, search params, `beforeLoad` auth guards, pending UI that prevents frozen-feeling navigation |
| `astro` (bundle) | Astro 7 — static-by-default rendering and on-demand pages, islands and every `client:*` directive, server-only frontmatter and serializable props, content collections and live collections, Actions, `astro:env`, `astro:assets` images, and the Node adapter as a standalone server |
| `web-seo` | Titles and descriptions, canonical URLs, hreflang with return links and `x-default`, sitemaps and robots.txt, structured data Google still shows, Core Web Vitals budgets (LCP, CLS, INP), the LCP hero image, and font loading |

### Backend

| Skill | What it covers |
|-------|----------------|
| `fastapi` (bundle) | FastAPI — async correctness, `Annotated` dependency injection, `lifespan`, response models, testing with dependency overrides; bundle covers Pydantic, Alembic, Celery, and list endpoints (pagination/filtering/search/sorting) |
| `express` (bundle) | Express 5 — automatic async error forwarding, the four-argument error handler, named wildcards, `req.query` as a getter, validation at the boundary, thin routes, the helmet/CORS/rate-limit baseline; bundle covers tRPC v11 and Better Auth on Express |
| `drf-best-practices` | Django REST Framework — thin serializers, service layer, queryset optimization, object-level permissions |
| `drizzle-orm` (bundle) | Drizzle ORM — identity columns, timestamptz, indexed foreign keys, working relations, safe writes and transactions; bundle covers migrations and the 1.0 upgrade, row-level security, connections and test databases |
| `docker-best-practices` (bundle) | Multi-stage builds, layer caching, security hardening, Compose Watch, health checks; bundle covers production Compose (restarts, limits, secrets, migrations, backups) |

### Database

| Skill | What it covers |
|-------|----------------|
| `sql` (bundle) | Schema design, data types, indexing & `EXPLAIN`, joins & subqueries, ORM patterns (N+1, transactions, locking), safe migrations |

### Foundations

Cross-cutting craft — applies to any stack, any language.

| Skill | What it covers |
|-------|----------------|
| `code-structure` (bundle) | Single Responsibility (when to split) + Avoid Hasty Abstractions (when *not* to extract) — hard size limits, separation of concerns, the Rule of Three |
| `debugging` | Root cause before patching — reproduce, trace the failure backward to its origin, one hypothesis at a time, the 3-attempts-then-question-the-design rule |
| `design-variants` (bundle) | Three blind designer agents sketch three fast, clearly different designs from one brief, side by side on one artifact page; you pick a base and the parts to steal, and one designer polishes it with every state (empty, full, long names, loading, error) to a shared UX floor |
| `research` | Open the source, don't recall it — route to the tool that owns the answer, primary sources only, pin the version you're actually on, run the validator instead of guessing, and mark every claim VERIFIED / INFERRED / UNVERIFIED |
| `typescript-best-practices` | TypeScript 7.x — type design, generics, type guards, `satisfies`, `using`, error handling, `tsconfig` |
| `testing-best-practices` (bundle) | Arrange-Act-Assert, assertions that fail when the code breaks — exact values, list ties and short pages, side effects, both sides of a limit — factory-based test data, isolation, mocking boundaries, a pyramid-balanced suite; bundle covers mutation testing — Stryker and mutmut setup, `ignoreStatic`, diff-scoped runs, the traps, and working score thresholds; and property tests — fast-check and Hypothesis with a fixed seed so mutation runs stay stable |
| `security-practices` | OWASP Top 10 prevention, input validation, auth, SQL injection, XSS, CSRF, secure defaults |

## Commands

Portable slash commands installed to `.claude/commands/`. Some orchestrate parallel subagents — those are pulled in automatically.

| Command | What it does |
|---------|--------------|
| `/deliver` | Unified delivery pipeline — commit → gate → PR → merge → release. The gate is the one enforcement moment: it checks the diff's file lengths, that new files sit in their kind folder and that the repo has no folder `index.ts` barrels, that no agent config (`.claude/settings.json`, `.cursor/rules/`, `.vscode/tasks.json`) runs a command when the folder opens, audits it against the skills installed in the project, mutation-tests the changed lines to prove the tests would catch a break, runs one `/code-review` round for logic bugs, and, when a screen changed, has a `qa-runner` agent that never sees the code click through what was asked in a real browser, with a screenshot and video per flow — **fixing what it finds** rather than handing you a list. It runs before the **PR**, not before every commit: its scope is the whole branch, so gating each commit re-mutated every file the branch had ever touched. `--force` skips it. No argument (or `/deliver pr`) runs through PR creation and stops; `/deliver release` runs the full pipeline |
| `/discover` | Find the right problem before deciding what to build — diverges first: generates competing framings through blind subagents under forced constraints, stress-tests the winner with a blind critic, and refuses to converge until every open question is answered or deferred, then drafts scope, non-goals, edge cases and success criteria for you to correct. Run before `/plan-feature` |
| `/plan-feature` | Integration-first feature planning, then building — one agent scans the repo for reusable code, patterns and touch points, grounded clarifying questions follow, the plan is written as type-checked stubs at the real paths, and on your go it fills them in. It reads every `*.registry.yaml` first and must mark each one reuse or skip |
| `/registry` | Record the project's reusable systems — aiming methods, a state machine, an effect pipeline — as a small `<name>.registry.yaml` next to their code, so `/plan-feature` extends them instead of rebuilding them. You name the system, it drafts the entry for your yes. `/registry eval` lists existing code that does an entry's job outside its folder, and `/registry update` redrafts every entry against today's code |
| `/optimize` | Make one measured job faster without changing what it proves — when the job runs tests, first runs `/test-review speed` and stops on any break the skill already names; then fixes a benchmark and a result that must not move (you confirm it before the first run), sends 4 read-only subagents to find suspects, then changes one thing per round with a prediction written first, keeping only what beats the noise and killing a round that runs past twice the baseline. Profiles after every wrong prediction, reruns before judging a result that flipped, and ends by writing the cause as a skill rule for you |
| `/test-review` | Check how the tests are set up against the installed `testing-best-practices` rules — every break with a file, a line and the fix, slow-test breaks first. Reads only: runs no test and changes nothing. `/test-review speed` checks only the slow-test rules. Not in the picker: it comes with `/optimize`, which runs it first |
| `/qa-setup` | Teach `/deliver`'s browser check how to reach the app — how to start it, its URL, local test users with a saved login, and how to reset its data — into `.claude/qa.md`, which must be gitignored. Proves the login in a fresh browser before writing. Comes with `/deliver`; run it once per project when `/deliver` says `qa setup missing` |
| `/handoff` | Write a handoff doc so a fresh session picks the work up — captures what auto-compaction loses: decisions made and rejected, dead ends already ruled out, why the tree is dirty, and the one next step |
| `/dream` | Clean up the project's auto memory — checks each note against the session transcripts and the repo, finds corrections no note covers yet, proposes adds, deletes, fixes and merges with a quoted proof for each, and changes nothing until you approve. Backs up the memory folder first |
| `/lockdown` | Per-repo supply-chain hardening — detects the package managers, Dockerfiles, and CI in use, then guides you through and applies install-time, deploy, and pipeline hardening for npm/pnpm, pip/uv, Docker, and GitHub Actions |
| `/add-rule` | Turn a mistake Claude keeps making into a check on every edit — a text rule with a bad and a good example from real code when a pattern can catch it, or a lesson shown only on the files it names when it needs judgment. Old hits go into a baseline and come back as "fix it if you can" notes; nothing is added to CLAUDE.md |
| `/skill-report` (off by default) | Which installed skills earn their place in this repo — every `/deliver` skills audit is logged by a hook, and this tallies it: how often each skill applied, how often it caught a violation, and the rule it catches most. Names rules that break often enough to become a script check, and skills that never flag and may be dead weight. Also ranks the rules the edit hook blocks most, by how many branches they hit — a rule Claude keeps writing wrong first is one its skill should state earlier |

## How It Works

The CLI installs three kinds of artifact into your project's `.claude/` directory:

- **Skills** → `.claude/skills/` — playbooks Claude loads while coding.
- **Commands** → `.claude/commands/` — slash commands you invoke directly.
- **Subagents** → `.claude/agents/` — declared by commands via `requires-agents`, installed for you.
  A command that needs another names it in `requires-commands`, and that one is installed too.

It then installs the hooks. Two guard the **front**: nothing is written
until your skills have been evaluated *and* applied to the file being written.
Two guard the **back**: a `Stop` hook runs your typecheck and tests on the changed
files every turn, and a `PreToolUse` gate refuses to open or merge a PR without a
receipt proving the delivery gate passed on exactly that code.

Full details — every hook, every marker, every config key, and what to do when one
blocks something it shouldn't — are in **[HOOKS.md](./HOOKS.md)**.

### The registry: systems a plan must reuse

Grep only finds the words a request uses. Ask for "a skill that fires at the nearby
enemy" and nothing matches the aiming code, so Claude writes new aiming code. A
registry entry is a small file beside the system that names it once:

```yaml
# sim/aim.registry.yaml
name: aim-rules
summary: how a skill picks which enemy to hit
location: sim/aim.gd
extend_by: add a value to `Aim.Rule` and its branch in `Aim.pick`
never: sort or filter enemies inside a skill
```

`/plan-feature` reads every entry and must mark each one `reuse` or `skip`. A plan
fails if it says `reuse` while its stubs never use the names in `extend_by`, and an
entry whose names left the code is flagged as stale. An entry can also list the calls
that do its job, `does: [insert(events)]`, and `/registry eval` names every file outside
its folder that makes one — the second way to save an event that nobody planned.
`/registry aim` drafts an entry for your yes. Replayed on a real game feature, the
targeting rule went inside the skill without an entry, and into `Aim` with one, 5 runs of 5.

### Tracking & Updates

Every install writes a manifest at `.claude/.claude-skills.json` recording what the CLI installed and the catalog version. On the next run it uses the manifest to:

- **Keep what you have ticked** — re-running doubles as an update screen: your stacks come back ticked, and **Change the list** adds or removes single items.
- **Detect stale items** — skills/commands renamed or removed from the catalog upstream are flagged, and the CLI offers to delete them.
- **Never touch what it didn't install** — the manifest is the CLI's own record; hand-written skills are invisible to it and always safe.
- **Gate your own skills** — list a hand-written skill under `"custom"` (`"custom": ["brand"]`) and the skill gate enforces its `gate-paths` like an installed one. The CLI keeps `"custom"` as written and never deletes those skills. Never add your own skill to `"skills"`: a sync deletes anything there that is not in the catalog.

```bash
npx @spardutti/claude-skills --sync
```

`--sync` refreshes every tracked item, and any hooks the project already has, to the latest catalog and prunes stale ones in one shot — no menu. It adds any command a tracked command requires, and names each skill or command new to the catalog once, so you can pick it. For a project that predates the manifest, the first normal run offers a one-time cleanup of `.claude/` content no longer in the catalog.

`--sync-all[=dir]` does the same for every project under `dir` (default: your home folder) that has a manifest, fetching the catalog once:

```bash
npx @spardutti/claude-skills --sync-all
```

`--list` prints each stack's id and what it installs. `--stacks=<ids>` picks stacks without the menu, adding to the ones already there, and `--yes` takes every default answer except the auto mode rule in your own settings:

```bash
npx @spardutti/claude-skills --stacks=fastapi,react --yes
```

`--local[=path]` reads the catalog from a working copy instead of GitHub, so an unreleased change can be installed and tried without publishing it first:

```bash
node ~/projects/claude-skills/cli/bin/cli.mjs --local
```

## Repository Layout

```text
skills/        Skill playbooks — some are bundles (SKILL.md + on-demand reference files)
commands/      Slash commands installed to .claude/commands/
agents/        Subagent definitions — commands declare which they need via requires-agents
scripts/       validate-skills.mjs — checks skill length caps and reference integrity
               gauntlet.sh — the Stop-hook verification gates, embedded by the CLI
               ship-gate.sh — /deliver's file-length, folder-structure and mutation checks, behind an exit code
               ship-gate-hook.sh — refuses gh pr create/merge without a ship-gate receipt
               version-check.sh — SessionStart nudge when a newer catalog is published
               skill-flags-record.sh — logs each /deliver skills audit and /code-review; skill-report.mjs tallies them
               edit-check.sh — PostToolUse check on each edited file: line-limit.sh, lint-ratchet.mjs, .edit-rules.json
               bash-check.sh — PostToolUse check on files a shell command changed: runs edit-check.sh on each
               lock-check.sh — PreToolUse block on edits to gauntlet.conf and the three baselines; the user changes them by hand
               diary-check.mjs — run at the end of /deliver; says when the diaries hold enough for /add-rule
               registry.mjs — the *.registry.yaml checks for /plan-feature and /registry
               line-limit.sh — the 200-line ratchet, shared by the edit check, the ship gate and preflight
               gauntlet-selftest.sh — behavioural tests for the hooks (runs in preflight)
               gauntlet-survey.sh — what the hook would do in every repo under a directory
               preflight.sh — everything that must pass before a release
               check-freshness.mjs — compares each skill's `tracks:` versions to the registries
cli/           The npm installer (npx @spardutti/claude-skills); version in cli/package.json
.husky/        pre-push hook running the skill validator
package.json   Private dev-tooling package (claude-skills-dev) — not the published one
```

## Getting Help

- **Something broken, or a skill teaching something stale?** [Open an issue](https://github.com/Spardutti/claude-skills/issues).
- **A hook not firing, or a gate blocking something it shouldn't?** [HOOKS.md](./HOOKS.md) covers the markers, the matchers, and the escape hatches — including the auto-mode permission rule the gates need.
- **Want a skill for a tool that isn't here?** Issues are the place; see [Contributing](#contributing) for what a good one looks like.

## Contributing

Skills live in `skills/<name>/SKILL.md`. Authoring conventions are in [CLAUDE.md](./CLAUDE.md) — the short version:

- BAD/GOOD code pairs are the primary teaching tool; end every skill with a **Rules** section.
- `SKILL.md` ≤ 350 lines; reference files ≤ 500 and need a `## Contents` TOC past 100 lines.
- References are one level deep — `SKILL.md` links them, they don't link each other.
- `npm run validate-skills` enforces this; it also runs on `pre-push`.
- Before any release, run `bash scripts/preflight.sh` — validator, self-tests, a check that the
  hook scripts embedded in the CLI still match `scripts/`, detection against every repo under
  `~/projects`, and that the version is ahead of the registry. Do not publish while it is red.
- Changing `scripts/gauntlet.sh`? Run `bash scripts/gauntlet-selftest.sh` (also in preflight),
  and run `bash scripts/gauntlet-survey.sh ~/projects` before releasing. Detection is where
  this hook keeps breaking, because real repos are shaped in ways invented test repos aren't —
  the survey is a dry run that reports what each of your repos would get without executing
  anything. Read the rows that say `nothing`.

To get the validator on **every turn** instead of only on push, drop this into
this repo's `.claude/gauntlet.conf`. It has to be the project file, not
`~/.claude/gauntlet.conf`: these settings are only right for a skills repo:

```bash
GAUNTLET_CODE_EXT='md|mjs|js|json|sh'   # markdown IS the product here
GAUNTLET_TYPECHECK=''
GAUNTLET_TEST='node scripts/validate-skills.mjs'
```

Without the `CODE_EXT` line the hook treats a skill edit as a docs-only change and skips.

## License

MIT
