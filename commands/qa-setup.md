---
name: qa-setup
description: "Teach the qa-runner agent how to reach this project's app: how to start it, its URL, a local test user and a saved login, and how to reset its data. Writes .claude/qa.md, which never gets committed, and proves it by logging in once. Run once per project, when /deliver says `qa setup missing`."
category: Workflow
allowed-tools: Bash, Read, Grep, Glob, Write
---

# QA Setup — Let the QA Agent Reach the App

`/deliver` hands every change that touches a screen to the `qa-runner` agent, which clicks
through it in a real browser. That agent never reads the code, so this file is everything it
knows about the project. Write it once; fix it when the app's start or login changes.

## Step 1 — Keep it out of git

```bash
git check-ignore -q .claude/qa.md && echo ignored || echo TRACKED
```

`TRACKED` → stop. The file names test users and the login file holds a live session. Ask the
user to ignore `.claude/` (or just `.claude/qa*`) in their global gitignore, not the project's:
their teammates may keep their own QA setup.

## Step 2 — Find it in the repo

Read, do not ask, what the repo already says:

- **start** — the command that brings the app up locally: compose file, `package.json` scripts, `Makefile`, the README.
- **url** — the address the screens load from, and a `ready` command that succeeds once it answers (`curl -sf <url>`).
- **login** — how a person signs in: the app's own form, or a login server such as Keycloak.
- **reset** — a seed or fixture command that puts the data in a known state. None is fine; say so.

Ask the user only what the repo cannot answer, in one message.

## Step 3 — Make the test users

Only against a local login server — the URL is `localhost` or a compose service. Never create a
user on a shared or remote environment; stop and ask instead.

- `qa-admin` with full rights, and `qa-limited` with the fewest rights a real user has.
- No second factor on either. If the project forces one even locally, store the user's code secret in `qa.md` so the agent makes the 6 digits itself.
- Create them the way the project already does: its seed script, its sign-up form, or the login server's admin API (Keycloak: `POST /admin/realms/<realm>/users`). Never edit a committed seed or realm file for this.

## Step 4 — Prove it

1. Pick the browser command. Pin the version so a release cannot change a run:
   `npx -y @playwright/cli@<latest> -s=<project>`. Install its browser once with `install-browser`.
2. Start the app, wait for `ready`, then `open <url>` and sign in as `qa-admin`.
3. `state-save .claude/qa-login.json`. Then sign in as `qa-limited` and save `.claude/qa-login-limited.json`.
4. `close`, open again, `state-load .claude/qa-login.json`, go to the URL and `snapshot`. Signed in → done.

A step that fails is fixed here, not left for the agent: it cannot read the code to work it out.

## Step 5 — Write `.claude/qa.md`

```
url: http://localhost:5173
ready: curl -sf http://localhost:5173
start: docker compose up -d && npm --prefix web run dev
cli: npx -y @playwright/cli@0.1.26 -s=shop
open: --browser=chromium
login: .claude/qa-login.json
login-limited: .claude/qa-login-limited.json
users: qa-admin / <password>, qa-limited / <password>
reset: npm --prefix api run seed:qa
out: .claude/qa-runs
```

`reset: none` when there is none. `open` holds only the flags Step 4 needed. Print the file and
say what you could not find.

## Rules

- Never write `qa.md` into a path git tracks — check first, every time.
- Never create a user outside a local environment.
- Never change a committed seed, realm or config file to make the setup work.
- Always prove the saved login by loading it in a fresh browser before writing the file.
