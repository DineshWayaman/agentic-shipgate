---
name: precommit
description: Install/remove the git pre-commit hook that runs the gate checks for people.
argument-hint: "install | uninstall | status"
disable-model-invocation: true
---

# Pre-commit hook: the same checks for humans

Claude's quality gates only run when Claude works. This hook runs the **same fast checks** (unit tests,
lint, typecheck, diff coverage if `GATE_DIFF_COVERAGE` is set) when anyone commits, using the installed
agentic-shipgate plugins. Device, browser and integration tests never run in it.

The launcher script is the file `pre-commit` in this skill's base directory. Do what `$ARGUMENTS` asks:

## `install` (also the default when no argument is given)
1. Check this is a git repo (`git rev-parse --show-toplevel`) and see what hook setup already exists:
   `git config core.hooksPath`, `.husky/`, `lefthook.yml`, `.pre-commit-config.yaml`, a non-sample `.git/hooks/pre-commit`.
2. Copy the `pre-commit` file from this skill's base directory to `<repo>/.githooks/pre-commit` **unchanged**,
   and `chmod +x` it.
3. Enable it:
   - **No existing hook manager:** run `git config core.hooksPath .githooks`.
   - **Husky:** add the line `bash .githooks/pre-commit` to `.husky/pre-commit` (keep the existing lines).
   - **Lefthook:** add a `pre-commit` command `shipgate: { run: bash .githooks/pre-commit }`.
   - **pre-commit framework:** add a `local` repo hook: `id: shipgate`, `entry: bash .githooks/pre-commit`,
     `language: system`, `pass_filenames: false`, `always_run: true`.
   - **Existing `.git/hooks/pre-commit` or another `core.hooksPath`:** don't overwrite it. Show it to the user
     and ask whether to chain it (call `.githooks/pre-commit` from it).
4. Tell teammates how to turn it on: add a short note to `CLAUDE.md` (or `README.md` if the user prefers):
   "After cloning, run `git config core.hooksPath .githooks` once to get the pre-commit checks." Skip this
   when Husky, Lefthook or the pre-commit framework is used, since those enable themselves.
5. Prove it works: run `bash .githooks/pre-commit` once and show the result.
6. Summarise: what runs, how to skip once (`git commit --no-verify`), how to turn it off.
Do not commit anything. The user decides when to commit `.githooks/` and the note.

## `uninstall`
Undo exactly what `install` did: `git config --unset core.hooksPath` (only if it is `.githooks`), remove the
added line or entry from Husky / Lefthook / pre-commit config, delete `.githooks/pre-commit` (and `.githooks/`
if it is now empty), and remove the teammate note. Show what was removed.

## `status`
Report: whether `.githooks/pre-commit` exists and is identical to this skill's `pre-commit` file (if not,
offer to update it), the value of `core.hooksPath`, any hook manager found, and which stack plugins the hook
will run (the `enabledPlugins` entries ending in `@agentic-shipgate` in `.claude/settings.json`).
