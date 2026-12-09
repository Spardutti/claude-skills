---
name: install
description: Install or update the claude-skills stacks (skills, commands, and the ship gate) in the current project with the @spardutti/claude-skills installer. Use when the user says "install the skills", "set up claude-skills", "add the react skills", or "update the skills".
---

# Install claude-skills

The installer does the work. This skill only picks the stacks and runs it.

## Install

1. Get the stacks. Never use a list from memory, it goes stale:

   ```bash
   npx -y @spardutti/claude-skills@latest --list
   ```

2. Read the project's files (`package.json`, `pyproject.toml`, `requirements.txt`, `Dockerfile`, `astro.config.*`). Match what you find to the stacks in the list.
3. If the project is empty, ask what they are building. Do not guess.
4. Show the stacks you picked, one line each with the reason, and what every project gets (the `Always:` line). Wait for a yes.
5. Install, with the ids from `--list`:

   ```bash
   npx -y @spardutti/claude-skills@latest --stacks=fastapi,react --yes
   ```

6. Report what it installed from its last line. Tell them to start a new session so the skills and hooks load.

A second run adds stacks. It never removes one. To remove a stack, tell the user to run the installer themselves and untick it.

## Update

```bash
npx -y @spardutti/claude-skills@latest --sync
```

If it says "Nothing to sync", the project never had an install: go to Install.

## Subagents

When the user asks to turn agents on, add this line to the project's `.claude/gauntlet.conf`
(or `~/.claude/gauntlet.conf` for every project):

```bash
GAUNTLET_SUBAGENTS=1
```

With it on, `/plan-feature` hands the build to `plan-builder` agents and `/deliver` runs its gate
in a `gauntlet-gate` agent, so the main chat stays small across many features. Delete the line to
turn it off. Tell them to start a new session.

## The auto mode rule

The output may say `--yes skipped the auto mode rule`. Only then, tell the user to run this once, by hand, on this machine:

```text
! npx @spardutti/claude-skills@latest
```

Never add the rule yourself, and never edit `~/.claude/settings.json`: it is the user's permission setting.

## Rules

- Always run `--list` first; never name a stack from memory.
- Always ask before installing; never pass a stack the user did not agree to.
- Never pick a stack you did not see in the project's files, unless the user named it.
- Never run the installer without `--yes` or `--sync`: its menu waits for keys you cannot press.
- Never touch `~/.claude/settings.json`.
