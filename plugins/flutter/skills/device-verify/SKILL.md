---
name: device-verify
description: Run Flutter integration tests and Maestro E2E flows on a real device or emulator, and diagnose failures with logcat. Use after completing any Flutter feature or bug fix, or when asked to test on a device.
---

# Flutter device verification

1. **Device.** Run `flutter devices --machine` and pick the first android/ios target.
   None → `flutter emulators`, then boot one headless (`emulator -avd <name> -no-window -no-audio &`) and
   wait for `adb shell getprop sys.boot_completed` = 1. No AVD → report how to create one and stop.
2. **Codegen** if annotated files changed: `dart run build_runner build --delete-conflicting-outputs`.
3. **Integration tests:** `scripts/device_test.sh` if present (with `DEVICE_ID`), otherwise
   `flutter test integration_test -d <id>` (add the flavor/defines from CLAUDE.md).
   - If the feature has no integration test, add `integration_test/<feature>_test.dart` covering the
     main flow + one error state. Use `find.byKey` / semantics rather than text where practical.
4. **Maestro:** build + install the debug APK (the flavor from CLAUDE.md), then
   `maestro test .maestro/<flow>.yaml` for the affected flows. Add a flow for new user-facing features;
   add `Semantics(identifier: 'x')` to widgets so flows can use `id: x`.
5. **On failure:** test output + `adb logcat -d -t 600 | grep -E "flutter|AndroidRuntime|FATAL"`. Classify the failure as
   product bug / test bug / flaky / environment, fix it, and retry (max 3). Fix flakiness with `pumpAndSettle`/
   explicit waits, not sleeps.
6. **Report** (short): device · integration pass/fail · flows run/added · crashes · fixes.
