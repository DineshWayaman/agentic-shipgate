---
name: setup
description: One-time agentic setup for a Flutter project (new or existing). Analyze, add lints/test tooling, integration_test, scripts, CLAUDE.md, permissions, gates.conf, and a Maestro smoke flow. Usage /flutter:setup
disable-model-invocation: true
---

# Flutter agentic setup

The hooks (dart format, codegen + analyze + test gate, device gate) come from this plugin. This skill
prepares the **project**. Work in phases and stop at each ✋ checkpoint.

## Phase 1: Analyze (read-only)
Report: Flutter/Dart versions (FVM? `.fvmrc`), platforms, state management, routing, DI, folder structure,
codegen (freezed/json_serializable/riverpod_generator/build_runner), flavors and `--dart-define` usage, tests
(unit/widget/golden/integration counts, packages), `analysis_options.yaml`, CI, git status, risks (secrets
in code/.env assets, `key.properties`, keystores, committed `google-services.json`/`firebase_options.dart`).
Check the tools on PATH: `flutter`, `fvm`, `adb`, `emulator` (and `flutter emulators`), `maestro`, `jq`.
✋ Propose the changes and wait for approval.

## Phase 2: Tooling
1. Lints: `very_good_analysis` (or a stricter `flutter_lints`). Exclude `**/*.g.dart`, `**/*.freezed.dart`.
2. dev_dependencies: `mocktail`, `integration_test` (sdk), `bloc_test` if Bloc. Add `patrol` only if native
   dialogs/permissions need testing.
3. `integration_test/app_test.dart`: a smoke test that launches the app and checks the first screen.
4. Coverage: `flutter test --coverage`, plus `scripts/coverage.sh` that strips generated files from lcov.
5. `scripts/check.sh` (format check, analyze, test). `scripts/device_test.sh` honours `$DEVICE_ID` and runs
   `flutter test integration_test -d "$DEVICE_ID"` (with flavor/defines if the project uses them).
Ask before running `dart format` on the whole codebase. Run each script once.

## Phase 3: Project files
1. **CLAUDE.md** (under ~80 lines): stack summary; exact commands (pub get, codegen, format, analyze, test,
   single test, coverage, device test, maestro, run with flavor); rules: plan first · bug fix = failing test
   first · notifier/bloc/repository logic needs unit tests, widgets with logic need widget tests · run
   build_runner after changing annotated files · never edit generated files · after a feature/bug fix use the
   `flutter:device-verify` skill · at the end of a phase use `/core:phase-complete` · never read keystores,
   `key.properties`, `.env`. Conventions: describe the REAL patterns found in the code. If FVM is used, every
   command uses `fvm flutter` / `fvm dart`.
2. **`.claude/settings.json`**: merge, don't overwrite:
   - allow: `Bash(flutter *)`, `Bash(dart *)`, `Bash(fvm *)`, `Bash(adb devices)`, `Bash(adb logcat *)`,
     `Bash(adb shell *)`, `Bash(adb install *)`, `Bash(emulator *)`, `Bash(maestro *)`, `Bash(./scripts/*)`,
     `Bash(git status)`, `Bash(git diff *)`, `Bash(git log *)`
   - deny: `Read(./**/*.jks)`, `Read(./**/*.keystore)`, `Read(./**/key.properties)`, `Read(./**/.env)`,
     `Read(./**/.env.*)`, `Bash(git push *)`, `Bash(flutter pub publish *)`, `Bash(dart pub publish *)`
   - `enabledPlugins`: `"flutter@agentic-shipgate": true`, `"core@agentic-shipgate": true`
   - `extraKnownMarketplaces`: `{"agentic-shipgate": {"source": {"source": "github", "repo": "DineshWayaman/agentic-shipgate"}}}`
     (so teammates are prompted to install the same plugins)
3. **`.claude/gates.conf`**: only the needed overrides, e.g. flavors:
   `FLUTTER_TEST_ARGS="--dart-define-from-file=env/test.json"`,
   `FLUTTER_MAESTRO_PREP_CMD="flutter build apk --debug --flavor dev && adb install -r build/app/outputs/flutter-apk/app-dev-debug.apk"`,
   `FLUTTER_AVD="Pixel_7_API_34"`.
4. **`.gitignore`**: `.claude/settings.local.json`, `.claude/e2e-gate-on`, `.claude/gates-off`.
5. **`.maestro/smoke.yaml`**: real `appId` (from `android/app/build.gradle(.kts)`) → `launchApp` → `assertVisible`
   using real text. Prefer `Semantics(identifier: ...)` ids for future flows.

## Phase 4: Verify
1. Harmless change to a .dart file → confirm "✅ Flutter gates passed" on finish → revert.
2. If the project uses freezed: touch a model, and confirm the gate runs build_runner.
3. If a device/AVD exists, run `flutter:device-verify` once.
4. Run `flutter-security-auditor` for a baseline → `docs/phase-reports/baseline-security.md`.
5. Summary: what runs automatically and what the user triggers (`/core:gate e2e-on`, `/core:phase-complete`,
   `/core:new-feature`, `/core:fix-issue`), plus missing tools with install commands.
