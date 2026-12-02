---
name: device-verify
description: Build, install and test an Android app on a device or emulator. Runs instrumented tests and Maestro E2E flows, and diagnoses failures with logcat. Use after completing any Android feature or bug fix, or when asked to test on a device.
---

# Android device verification

1. **Device.** Run `adb devices`.
   - A device/emulator is listed → use it (`ANDROID_SERIAL=<id>`).
   - None, but a Gradle Managed Device is configured → use `./gradlew <device>DebugAndroidTest` (headless).
   - None at all → `emulator -list-avds`, boot the first one headless
     (`emulator -avd <name> -no-window -no-audio &`), wait for `adb shell getprop sys.boot_completed` = 1.
     If there's no AVD, report that and stop.
2. **Instrumented tests:** `./gradlew connectedDebugAndroidTest` (use the CLAUDE.md variant if flavored).
   Run only the affected test classes first
   (`-Pandroid.testInstrumentationRunnerArguments.class=<fqcn>`), then the full suite.
3. **E2E:** `./gradlew installDebug`, then `maestro test .maestro/<flow>.yaml` for flows touching the change.
   - If the changed feature has no flow, write `.maestro/<feature>.yaml`: use `id:` (testTag/resource-id)
     selectors where they exist, otherwise visible text. Cover the main path + one error path.
   - For Compose, make sure the tested nodes have `Modifier.testTag(...)` and that
     `testTagsAsResourceId = true` is set on the root, so Maestro can see them.
4. **On failure:** read the report (`app/build/reports/androidTests/connected/**/index.html`) and
   `adb logcat -d -t 500 '*:E'`. Classify the failure as product bug / test bug / flaky / environment, fix it, and
   re-run. Max 3 attempts, then stop and report.
5. **Report** (short): device used · instrumented pass/fail · flows run/added · crashes (top stack frames)
   · fixes applied.
