---
name: gate
description: Turn the project's automatic quality gates on or off, or show their status. Usage /core:gate e2e-on | e2e-off | off | on | status | reset
argument-hint: "e2e-on | e2e-off | off | on | status | reset"
disable-model-invocation: true
---

# Quality gate switches

The stack plugins (android, flutter, nextjs, backend) run quality gates as hooks. These files in the project control them:

| File | Effect |
|---|---|
| `.claude/e2e-gate-on` | Turns ON the slow gate (device tests, Playwright, Docker integration tests) on every stop |
| `.claude/gates-off` | Kill switch: skips ALL gates (formatting, unit, e2e) |
| `.claude/gates.conf` | Per-project overrides (commands, retries, notifications) |
| `.claude/.gate-state/` | Hook state: pass hashes, retry counters (self-gitignored) |

Do what the argument `$ARGUMENTS` asks:

- `e2e-on`: create `.claude/e2e-gate-on` (empty file).
- `e2e-off`: delete `.claude/e2e-gate-on`.
- `off`: create `.claude/gates-off`. Warn that no gates will run until `/core:gate on`.
- `on`: delete `.claude/gates-off`.
- `reset`: delete `.claude/.gate-state/*.pass` and `*.retries`, so every gate re-runs on the next stop.
- `status` or empty: report which switch files exist, print `.claude/gates.conf` if present, list the
  `.pass` files with modification times, and list which stack plugins are enabled in
  `.claude/settings.json` (`enabledPlugins`).

Make sure `.claude/e2e-gate-on` and `.claude/gates-off` are listed in `.gitignore` (add them if missing).
These are personal switches. Reply in one or two lines.
