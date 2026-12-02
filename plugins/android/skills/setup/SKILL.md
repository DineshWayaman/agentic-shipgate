---
name: setup
description: One-time agentic setup for a native Android project (new or existing). Analyze, add Gradle tooling, write CLAUDE.md, permissions, gates.conf, and a Maestro smoke flow. Usage /android:setup
disable-model-invocation: true
---

# Android agentic setup

The hooks (formatting, unit/lint gate, device gate) come from this plugin. This skill prepares the
**project** so those hooks have something to run. Work in phases and stop at each ✋ checkpoint.

## Phase 1: Analyze (read-only)
Report: Kotlin/AGP/Gradle versions, modules, UI (Compose/XML), architecture, DI, minSdk/targetSdk,
build variants/flavors, existing tests (unit/instrumented counts, libraries), lint/format tools
(ktlint/detekt/spotless), coverage tool, CI, git status, and risks (signing configs, keystores,
secrets in `local.properties`/code). Also check the tools on PATH: `adb`, `emulator`, `maestro`, `ktlint`, `jq`.
✋ Propose the exact Gradle changes for Phase 2 and wait for approval.

## Phase 2: Tooling (use the version catalog)
1. Spotless + ktlint (`spotlessApply`/`spotlessCheck`). Ask before formatting the whole codebase.
2. Kover (or keep jacoco) with an HTML report task.
3. A Gradle Managed Device `pixel6api34` (Pixel 6, API 34, `aosp-atd`), so `pixel6api34DebugAndroidTest`
   runs headless.
4. Test deps, keeping what exists: JUnit (4 or 5), MockK, Turbine, kotlinx-coroutines-test, Compose UI test,
   Espresso, AndroidX test runner/rules.
5. OWASP dependency-check plugin.
Run each new task once and fix failures.

## Phase 3: Project files
1. **CLAUDE.md** (under ~80 lines): stack summary; exact commands (build, unit, single test, lint,
   format, connected + managed-device tests, maestro, coverage); workflow rules:
   plan first · bug fix = failing test first · new ViewModel/repository/use-case logic needs unit tests ·
   after a feature/bug fix use the `android:device-verify` skill · at the end of a phase use `/core:phase-complete` ·
   never read or modify keystores, signing configs, `local.properties`. Conventions: describe the REAL
   patterns found in the code.
2. **`.claude/settings.json`**: merge, don't overwrite:
   - `permissions.allow`: `Bash(./gradlew *)`, `Bash(adb devices)`, `Bash(adb logcat *)`, `Bash(adb shell *)`,
     `Bash(adb install *)`, `Bash(maestro *)`, `Bash(ktlint *)`, `Bash(git status)`, `Bash(git diff *)`, `Bash(git log *)`
   - `permissions.deny`: `Read(./**/*.jks)`, `Read(./**/*.keystore)`, `Read(./keystore.properties)`,
     `Read(./local.properties)`, `Bash(git push *)`
   - `enabledPlugins`: `"android@agentic-shipgate": true`, `"core@agentic-shipgate": true`
   - `extraKnownMarketplaces`: `{"agentic-shipgate": {"source": {"source": "github", "repo": "DineshWayaman/agentic-shipgate"}}}`
     (so teammates are prompted to install the same plugins)
3. **`.claude/gates.conf`**: only the overrides this project needs, e.g. a flavored project:
   `ANDROID_UNIT_TASKS="testDevDebugUnitTest lintDevDebug"`, `ANDROID_CONNECTED_TASK="connectedDevDebugAndroidTest"`,
   `ANDROID_INSTALL_TASK="installDevDebug"`. Add a comment header explaining the file.
4. **`.gitignore`**: add `.claude/settings.local.json`, `.claude/e2e-gate-on`, `.claude/gates-off`.
5. **`.maestro/smoke.yaml`**: `appId` = the real applicationId → `launchApp` → `assertVisible` with real
   text from the first screen.

## Phase 4: Verify
1. Make a harmless change to a Kotlin file, then confirm the unit gate runs when you finish (you will see
   "✅ Android gates passed" or a failure). Revert the change.
2. If a device/emulator or the managed device is available: run `android:device-verify` once.
3. Run the `android-security-auditor` agent for a baseline. Save it to `docs/phase-reports/baseline-security.md`.
4. Summary: what runs automatically (format on edit; unit tests + lint on every stop; device tests on every
   stop after `/core:gate e2e-on`), what the user triggers (`/core:phase-complete`, `/core:new-feature`,
   `/core:fix-issue`), and missing tools with their install commands.
