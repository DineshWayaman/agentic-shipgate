# agentic-shipgate

[![CI](https://github.com/DineshWayaman/agentic-shipgate/actions/workflows/ci.yml/badge.svg)](https://github.com/DineshWayaman/agentic-shipgate/actions/workflows/ci.yml)

A plugin marketplace for [Claude Code](https://claude.com/claude-code).

Reusable agentic-coding setups for **Android, Flutter, Next.js and backend** projects:
- quality gates that run automatically,
- device, browser and integration testing,
- end-of-phase security reviews.

Install it once. Then each new project needs only `/<stack>:setup`.

📘 **New here? Read the [simple illustrated guide (PDF)](docs/agentic-shipgate-guide.pdf).**

## Plugins

| Plugin | Hooks (run automatically) | Skills (you or Claude invoke) | Agents |
|---|---|---|---|
| **core** | **Project memory:** loads `project_context.md` at session start and asks Claude to log every change · desktop notification when Claude needs input or finishes | `/core:context` · `/core:new-feature` · `/core:fix-issue` · `/core:ship` · `/core:phase-complete` · `/core:onboard` · `/core:precommit` · `/core:gate` · `/core:retro` | `security-auditor` |
| **android** | ktlint on edit · unit tests + lint on stop · device tests + Maestro on stop (opt-in) | `/android:setup` · `android:device-verify` | `android-test-runner`, `android-security-auditor` |
| **flutter** | dart format on edit · build_runner + analyze + test on stop · integration_test + Maestro (opt-in) | `/flutter:setup` · `flutter:device-verify` | `flutter-test-runner`, `flutter-security-auditor` |
| **nextjs** | prettier/biome + eslint --fix on edit · tsc + eslint + *related* tests on stop · Playwright (opt-in) | `/nextjs:setup` · `nextjs:e2e-verify` | `web-test-runner`, `nextjs-security-auditor` |
| **backend** | format by language on edit · typecheck + lint + unit + migration drift on stop · Docker integration/contract (opt-in) | `/backend:setup` · `backend:integration-verify` | `backend-test-runner`, `backend-security-auditor` |

## Install

```bash
# 1. Register the marketplace (once per machine)
claude plugin marketplace add DineshWayaman/agentic-shipgate

# 2. core everywhere (user scope)
claude plugin install core@agentic-shipgate

# 3. Stack plugin per project, from inside the project folder
#    (project scope writes enabledPlugins into .claude/settings.json, so teammates get it too)
cd ~/code/my-android-app && claude plugin install android@agentic-shipgate --scope project
```

Or inside Claude Code: `/plugin marketplace add DineshWayaman/agentic-shipgate`, then `/plugin` to browse and install.

**For teams:** commit this to the project's `.claude/settings.json`. Teammates who trust the folder are then
prompted to install the marketplace and plugins automatically:

```json
{
  "extraKnownMarketplaces": {
    "agentic-shipgate": { "source": { "source": "github", "repo": "DineshWayaman/agentic-shipgate" } }
  },
  "enabledPlugins": { "core@agentic-shipgate": true, "android@agentic-shipgate": true }
}
```

Then, inside Claude Code in that project:

```
/android:setup        (or /flutter:setup, /nextjs:setup, /backend:setup)
```

The setup skill:
1. analyzes the project,
2. adds the missing tooling (asking for approval first),
3. writes `CLAUDE.md`, the permissions in `.claude/settings.json`, and `.claude/gates.conf`,
4. checks that the gates fire.

## How the gates work

```
Edit a file  ──► PostToolUse hook: format / autofix that file           (never blocks)
Claude done  ──► Stop hook:
                   1. codegen if needed (build_runner / prisma / sqlc …)
                   2. fast gate: typecheck + lint + unit tests          ── fail ─► exit 2: Claude keeps fixing
                   3. slow gate (only if .claude/e2e-gate-on exists):
                      device / Playwright / Docker integration tests    ── fail ─► exit 2
                   pass ─► "✅ … gates passed" + desktop notification
```

- **Only runs when relevant.** The gate exits immediately if the stack's files are unchanged vs `HEAD`.
  It also exits if the current change set already passed: a hash is kept in `.claude/.gate-state/`.
- **Retry cap.** After 3 consecutive failed fix rounds, Claude is allowed to stop and you get a warning
  plus a notification. Change the cap with `GATE_MAX_RETRIES`.
- **Safe no-op elsewhere.** Each stack's hooks check for their own project markers (`gradlew`, `pubspec.yaml`,
  `"next"` in package.json, …) and do nothing in other projects.
- **Requires** `git` and `jq`. Without `jq` the gates skip with a warning.

### Project memory: `project_context.md`

Claude forgets everything when a session ends. The core plugin keeps a memory file at the project root:

- **Session start:** the file's `## Current state` and the latest log titles are given to Claude automatically.
- **During work:** the `core:context` skill tells Claude to check past decisions before changing an area,
  and to answer "what did we do / why" questions from the file.
- **After work:** if project files changed and the file wasn't updated, the Stop hook asks Claude **once**
  to add a short entry (what · why · files · decisions · next) and refresh `Current state`.
- The file is meant to be committed, so teammates and future sessions share the same memory.
- **No secrets:** if the file looks like it contains a key, token, password or connection string, the Stop
  hook blocks and asks Claude to replace it with a placeholder (the hook names the line, never the value).
- **Stays small:** only `Current state` (cut at 1500 characters) and the 3 newest log titles are loaded into a
  session. When the log passes 30 entries, Claude is asked once to move old entries to
  `docs/context-archive.md`, which is never loaded, and keep a short summary of the decisions that still matter.

Turn it off with `/core:gate context-off`, or set `CONTEXT_LOG=0` in `.claude/gates.conf`.

Tested in live headless Claude Code sessions on all four project types:

| Project | Session 1: task with a product decision | Session 2: fresh chat asks "what was done, any decisions?" |
|---|---|---|
| Android (Kotlin/Gradle) | File created and "invalid index = no-op, never throw" recorded. Claude forgot to log; the hook reminded it once | Answered from memory, with the decision |
| Flutter | File created and "money is int cents, never double" recorded | Answered from memory, and flagged code that breaks the rule |
| Next.js | File created and "unknown coupon returns the total unchanged" recorded | Answered from memory, with the decision |
| Backend (FastAPI) | File created and "another user's order: 404, never 403" recorded | Answered from memory. A third session built DELETE following the rule and logged it |

In every run the memory was loaded at session start, the file used the defined format, and the stack's
quality gates passed. On a tiny task where Claude declined to log, the hook asked once and then stepped aside.

### Switches (per project)

| Command | Effect |
|---|---|
| `/core:gate e2e-on` / `e2e-off` | Turn the slow device / browser / integration gate on or off (`.claude/e2e-gate-on`) |
| `/core:gate context-off` / `context-on` | Stop or restart asking Claude to log work in `project_context.md` |
| `/core:gate coverage 70` / `coverage-off` | Require 70% diff coverage in the gate (team setting in `gates.conf`) |
| `/core:gate off` / `on` | Kill switch for all gates (`.claude/gates-off`) |
| `/core:gate reset` | Forget pass hashes, so every gate re-runs |
| `/core:gate status` | Show the current state |

### Diff coverage: new code must be tested

Total coverage hides untested new code. Diff coverage looks only at the lines you (or Claude) changed:
how many of them actually run in tests? Turn it on per project with `/core:gate coverage 70`
(`GATE_DIFF_COVERAGE=70` in `.claude/gates.conf`). Then the gate:
- runs the tests with coverage, reads the report (lcov, Cobertura XML, JaCoCo/Kover XML or Go cover profile),
- fails when fewer than 70% of the changed executable lines ran, and lists the exact lines, so Claude
  writes the missing tests. Test files, generated files, blank lines and comments don't count.

| Stack | Needs |
|---|---|
| Flutter, Go | nothing extra |
| Next.js | `@vitest/coverage-v8` (or Jest) |
| Python | `pytest-cov` (or a `make coverage` target) |
| Android | the Kover Gradle plugin (or JaCoCo) |

`/core:phase-complete` always reports diff coverage for the whole phase (against the main branch).
Known limit: Flutter's report only includes files that some test imports, so a brand-new file that no test
imports is listed as "no coverage data" rather than counted.

### Pre-commit hook: the same checks for people

The gates only run when Claude works. `/core:precommit install` adds a small git hook (committed at
`.githooks/pre-commit`) that runs the **same fast checks** when anyone commits: tests, lint, typecheck and
diff coverage if enabled. It finds them in the installed plugins, so it needs Claude Code with the plugins
on that machine. Without them it does nothing. Device/browser/integration tests never run in it.
- Teammates turn it on once after cloning: `git config core.hooksPath .githooks`
  (with Husky, Lefthook or the pre-commit framework, the skill adds it there instead).
- Skip once: `git commit --no-verify`. Turn off: `SHIPGATE_PRECOMMIT=0`.
- When Claude's gate already passed the same changes, the commit check is instant (shared pass cache).

### Configuration

Copy [`shared/gates.conf.example`](shared/gates.conf.example) to `<project>/.claude/gates.conf` and uncomment
what you need: build variants/flavors, custom commands, monorepo app dir, notifications.

`gates.conf` is plain `KEY="value"` lines and is **read as data, never executed**: only keys starting with
`GATE_ ANDROID_ FLUTTER_ DART_ NEXT_ BACKEND_ CONTEXT_` are used, and anything else (`$(...)`, functions,
other commands) is ignored. So opening a cloned repo can't run code through its `gates.conf`.
Values that *are* commands (like `BACKEND_UNIT_CMD`) run only at the test step, which runs the
project's own test code anyway: review a stranger's repo before letting Claude work in it.

### Context cost

The plugins are designed to use little of Claude's context:
- Always loaded: core ~400 tokens, one stack plugin ~175–230 tokens (skill and agent descriptions).
  Commands that only run when you type them (`/core:ship`, `/core:onboard`, …) add only a short description.
  Install stack plugins with `--scope project` so each project loads only its own stack.
- Project memory: `Current state` capped at 1500 characters, plus 3 log titles.
- Gate failures: at most 40 lines (`GATE_MAX_LINES`), duplicate lines removed. Passing gates add one short line.
- Device, browser and integration test runs go to subagents, so their logs stay out of the main conversation.
- Check what a plugin costs with `claude plugin details <name>`.

## Daily workflow

| You type | What happens |
|---|---|
| `/core:new-feature add biometric login` | Interview → spec in `docs/specs/` → plan (you approve) → test-first build → device/e2e verify |
| `/core:fix-issue #42` or `PROJ-123` | Read the issue → failing test reproduces it → root-cause fix → verify |
| `/core:ship` | New branch → checks → commit → push → pull request with a written description → watch CI and fix failures (max 3 rounds). Never merges |
| *(just chat)* | Hooks still format on every edit and run the gates whenever Claude finishes |
| `/core:phase-complete sprint-3` | Full suites + coverage + device/e2e + prod build + `/security-review` + stack audit + `/code-review` → report in `docs/phase-reports/` |
| `/core:retro` (weekly) | Proposes CLAUDE.md, gate and permission improvements from the week's work |
| `/core:onboard` | A 10-minute onboarding guide for a new developer: run, test, project map, key decisions, first tasks. `write` saves `docs/ONBOARDING.md` |
| `/core:precommit install` | Same fast checks on every `git commit`, for people too |

## Tested on real projects

v1.0.1 was also checked against real Android (Gradle 8.14 / AGP 8.13), Flutter 3.44, Next.js 15 + Vitest,
and FastAPI + uv + ruff + pytest sample projects:
- real bugs, type errors, lint errors and a removed ownership check (BOLA) were all blocked, with the
  actual compiler or test output fed back to Claude;
- fixes passed, and unchanged code was skipped in under 1s.

v1.3.0 was checked the same way:
- **Diff coverage** with real Flutter (lcov), Vitest v8, pytest-cov (Cobertura) and Kover (Android): untested new
  code was blocked with the exact lines listed; adding a test made the gate pass (8/8).
- **Pre-commit** with real tools: a commit with a type error (tsc) or a failing test (pytest) was refused; the
  fixed commit went through (4/4).
- Live Claude Code sessions: `/core:precommit install` set up the hook (and a real buggy commit was then refused);
  `/core:ship` created a branch, committed, pushed, left `main` alone and explained how to open the PR on a non-GitHub
  remote; `/core:onboard` wrote a guide with real commands and the project's key decision. With coverage on, Claude
  wrote the missing tests by itself in both sessions, so the gate didn't need to block.

In a live headless Claude Code session, the backend gate caught a business-rule change that broke an
existing test. Claude then fixed the test by itself and the gate passed. When the prompt forbade touching
tests, the retry cap released Claude after 3 rounds with a warning.

## Developing the marketplace

```
shared/gate-lib.sh          helpers for every gate (single source of truth)
shared/diff-coverage.py     changed-lines coverage checker (lcov, Cobertura, JaCoCo/Kover, Go)
shared/gates.conf.example   per-project config template
scripts/sync-lib.sh         copies both into each plugin (plugins can't share files)
tests/run-tests.sh          94 hook tests against fake projects with stubbed tools (no SDKs needed)
.github/workflows/ci.yml    runs the hook tests + plugin validation on every PR and push
scripts/make-icons.py       regenerates plugins/*/.claude-plugin/icon.png (Pillow)
plugins/<name>/             .claude-plugin/plugin.json · hooks/ · skills/ · agents/
```

After changing anything:

```bash
scripts/sync-lib.sh && tests/run-tests.sh
claude plugin validate . && for p in plugins/*; do claude plugin validate "$p"; done
claude plugin marketplace update agentic-shipgate     # pick up changes in installed copies
```

Bump `version` in the plugin's `plugin.json` and in `.claude-plugin/marketplace.json` when you publish changes.

**Contributing:** open a pull request. CI runs the hook tests and plugin validation on it, and
`main` only accepts changes through a reviewed pull request.
