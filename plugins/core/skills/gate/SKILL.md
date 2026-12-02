---
name: gate
description: Turn gates, device tests, coverage or the memory log on/off; show status.
argument-hint: "e2e-on | e2e-off | context-on | context-off | coverage <percent> | coverage-off | off | on | status | reset"
disable-model-invocation: true
---

# Quality gate switches

The stack plugins (android, flutter, nextjs, backend) run quality gates as hooks. These files in the project control them:

| File | Effect |
|---|---|
| `.claude/e2e-gate-on` | Turns ON the slow gate (device tests, Playwright, Docker integration tests) on every stop |
| `.claude/context-off` | Stops asking Claude to log work in `project_context.md` (the file is still loaded at session start) |
| `.claude/gates-off` | Kill switch: skips ALL gates (formatting, unit, e2e, context log) |
| `.claude/gates.conf` | Per-project overrides as plain `KEY="value"` lines (read as data, never executed) |
| `.claude/.gate-state/` | Hook state: pass hashes, retry counters (self-gitignored) |

Do what the argument `$ARGUMENTS` asks:

- `e2e-on`: create `.claude/e2e-gate-on` (empty file).
- `e2e-off`: delete `.claude/e2e-gate-on`.
- `context-off`: create `.claude/context-off`. `context-on`: delete it.
- `coverage <percent>` (e.g. `coverage 70`): set `GATE_DIFF_COVERAGE=<percent>` in `.claude/gates.conf` (create the
  file or replace the existing line). From then on, the gate fails when fewer than that % of the changed lines
  run in tests. Say what the stack needs: Android: Kover (or JaCoCo) Gradle plugin; Next.js: `@vitest/coverage-v8`;
  Python: `pytest-cov`; Flutter and Go need nothing. `coverage-off`: set `GATE_DIFF_COVERAGE=0`.
  This is a team setting (gates.conf is committed), so mention that.
- `off`: create `.claude/gates-off`. Warn that no gates will run until `/core:gate on`.
- `on`: delete `.claude/gates-off`.
- `reset`: delete `.claude/.gate-state/*.pass` and `*.retries`, so every gate re-runs on the next stop.
- `status` or empty: report which switch files exist, print `.claude/gates.conf` if present, list the
  `.pass` files with modification times, and list which stack plugins are enabled in
  `.claude/settings.json` (`enabledPlugins`).

Make sure `.claude/e2e-gate-on`, `.claude/gates-off` and `.claude/context-off` are listed in `.gitignore` (add them if missing).
These are personal switches. Reply in one or two lines.
