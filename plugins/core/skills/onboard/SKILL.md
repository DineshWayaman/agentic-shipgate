---
name: onboard
description: Onboarding guide for a new developer (run, test, map, decisions, first tasks).
argument-hint: "[write] [focus area, e.g. payments]"
disable-model-invocation: true
---

# Onboard a new developer

Build a practical guide to this project for someone who has never seen it. Arguments: `$ARGUMENTS`.
`write` saves the guide to `docs/ONBOARDING.md`; otherwise show it in the chat. Any other text is a focus
area to cover in more depth.

## Rules
- **Every command and path you write must come from the repo** (Makefile, package.json scripts, build files,
  CLAUDE.md, README, CI config). Never invent one. If you can't find how to do something, write "Not found".
- Prefer `project_context.md` for history and decisions; check it against the code when they disagree and
  point out the difference.
- Keep it short: someone should read it in 10 minutes. Link to files instead of copying them.
- Don't run anything that changes state (installs, migrations, builds that write outside build dirs).

## 1. Read (in this order, skipping what doesn't exist)
`project_context.md` (whole file), `CLAUDE.md`, `README*`, `docs/` index, `docs/specs/` titles, the build/
dependency files (`package.json`, `pubspec.yaml`, `build.gradle*`, `pyproject.toml`, `go.mod`, `Makefile`, …),
`.github/workflows/`, `.claude/settings.json` (enabled plugins), `.claude/gates.conf`, `.githooks/`,
`git log --oneline -20`, and the directory tree two levels deep (ignore build/dependency folders).
For a focus area, also read its main files.

## 2. Write the guide with these sections
```
# Onboarding: <project name>
## What this is            2–3 lines: purpose, users, stack and main libraries
## Get it running          prerequisites (versions), install, run, env vars needed (names only, never values)
## Test it                 unit / device or browser / integration commands; where tests live
## Project map             table: folder → what's in it (8–12 rows max)
## How work gets done here quality gates that run automatically, pre-commit hook, branch/PR flow, CI,
                           commands like /core:new-feature, /core:fix-issue, /core:ship (only those that exist)
## Key decisions           the decisions that still matter, with the reason (from project_context.md)
## Known issues & traps    bugs, tech debt, surprising behaviour
## Good first tasks        3 small, real tasks (from Next / Known issues / TODOs in code), each with the files to start in
## Who / where to ask      only if the repo names owners (CODEOWNERS, README); else leave out
```

## 3. Finish
- With `write`: save `docs/ONBOARDING.md` and add one log entry to `project_context.md`.
- Without: show the guide and offer to save it with `/core:onboard write`.
- List anything you couldn't determine (e.g. "no run command found") so the team can fill it in.
