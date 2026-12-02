---
name: phase-complete
description: End-of-phase gate: full tests, coverage, device/e2e, build, security audit, code review, phase report. Use when a phase, milestone or sprint is done, or before a release.
argument-hint: "[phase name]"
---

# Phase-complete gate

Run every step and don't skip any. Fix nothing silently: this is a review gate, so findings go in the report.
Fix only trivial breakages (e.g. a test broken by this phase) and list every fix in the report.

## 0. Detect the stack
Look for the project markers and pick the matching agents (they come from the stack plugins; they may
appear namespaced, e.g. `android:android-test-runner`):

| Marker | Test-runner agent | Security agent |
|---|---|---|
| `gradlew` + `AndroidManifest.xml` | `android-test-runner` | `android-security-auditor` |
| `pubspec.yaml` with `sdk: flutter` | `flutter-test-runner` | `flutter-security-auditor` |
| `package.json` with `"next"` | `web-test-runner` | `nextjs-security-auditor` |
| other services (`go.mod`, `pyproject.toml`, `package.json`, `pom.xml`, `Cargo.toml`, …) | `backend-test-runner` | `backend-security-auditor` |

If the stack agent is not available, use `security-auditor` (core) and run the tests yourself.
Read CLAUDE.md for the project's exact commands; they take priority over the defaults below.

## 1. Static checks + full unit suite + coverage
Run the complete (not "related") suite with coverage:
- Android: `./gradlew clean testDebugUnitTest lintDebug koverHtmlReport` (or jacoco)
- Flutter: `dart format --set-exit-if-changed .`, `flutter analyze`, `flutter test --coverage`
- Next.js: format check, lint, `tsc --noEmit`, `vitest run --coverage`
- Backend: `make check` + `make coverage` (or the stack's equivalent)
Report coverage, and flag changed modules/features below 70% (75% for backend).

**Diff coverage of the whole phase** (are the lines this phase changed actually run by tests?):
`python3 <this skill's base directory>/../../hooks/lib/diff-coverage.py --report <report> --base $(git merge-base HEAD origin/<default branch>) --min 70`
Report files: Flutter/Vitest/Jest `coverage/lcov.info`, pytest-cov `coverage.xml`, Kover/JaCoCo XML under
`build/reports/`, Go `coverage.out` (`go test -coverprofile=coverage.out ./...`). Put the percentage and the
uncovered lines in the report. Below 70% is a **Blocker** unless the uncovered lines are trivial (say why).

## 2. Device / browser / integration suite
Delegate to the test-runner agent: the **full** suite (all instrumented/integration tests, all Maestro
flows, all Playwright projects including mobile viewports + axe, all integration + contract tests).

## 3. Production build
- Android: `./gradlew assembleRelease` (R8 on). Report the APK/AAB size change if measurable.
- Flutter: `flutter build apk --release --obfuscate --split-debug-info=build/symbols`
- Next.js: `next build`. Report route sizes.
- Backend: build the production Docker image. Report the image size.

## 4. Security
- Run the built-in `/security-review` on the branch's changes (if the skill is unavailable, review the
  diff against `main` yourself for vulnerabilities).
- Delegate a full-app audit to the stack's security agent.
- Backend only (optional, if Docker + ZAP available): ZAP API baseline scan against localhost.

## 5. Code review
Run `/code-review` on the phase's changes (or review the diff for correctness bugs yourself).

## 6. Report
Write `docs/phase-reports/YYYY-MM-DD-<phase>.md` (phase name: `$ARGUMENTS`, or infer it from the branch or commits):

```
# Phase report: <phase> (<date>)
## Verdict: ✅ READY / ❌ BLOCKED
## Blockers (Critical/High security findings, failing tests, build failures)
## Tests: unit x/y, device/e2e x/y, integration x/y; coverage n%
## Security findings (ranked)
## Code review findings
## Fixes applied during this gate
## Follow-ups (Medium/Low)
```

**Rule:** the verdict is BLOCKED while any Critical/High finding or failing test remains. Never mark
the phase complete in that case. End by telling the user the verdict and the report path.
