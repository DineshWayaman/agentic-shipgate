#!/usr/bin/env bash
# Stop: (1) build_runner if needed + flutter analyze + flutter test, always;
#       (2) integration tests + Maestro on a device when .claude/e2e-gate-on exists.
#
# gates.conf overrides:
#   FLUTTER_ANALYZE_ARGS="--no-fatal-infos"
#   FLUTTER_TEST_ARGS=""
#   FLUTTER_DEVICE_TEST_CMD=""          (default: scripts/device_test.sh, else flutter test integration_test)
#   FLUTTER_AUTO_EMULATOR=1             (boot first AVD headless when no device is connected)
#   FLUTTER_AVD=""                      (AVD name to boot)
#   FLUTTER_MAESTRO=1
#   FLUTTER_MAESTRO_PREP_CMD=""         (default: build debug APK + adb install)
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/flutter-env.sh"
is_flutter_project && gate_is_git || exit 0

SPECS=('*.dart' 'pubspec.yaml' 'pubspec.lock' 'analysis_options.yaml' '*.arb' 'build.yaml')
gate_has_changes "${SPECS[@]}" || exit 0

need_codegen=0; [ -f "$STATE_DIR/needs-codegen" ] && grep -qs build_runner pubspec.yaml && need_codegen=1
HASH="$(gate_hash "${SPECS[@]}")"
need_unit=1;   [ $need_codegen = 0 ] && gate_already_passed unit "$HASH" && need_unit=0
need_device=0; gate_e2e_on && ! gate_already_passed device "$HASH" && need_device=1
[ $need_unit = 1 ] || [ $need_device = 1 ] || exit 0

gate_retry_guard flutter
gate_begin_work
ran=""

# ---- 0. Code generation --------------------------------------------------------
if [ $need_codegen = 1 ]; then
  gate_run "$DART run build_runner build --delete-conflicting-outputs" \
    || gate_fail "build_runner code generation" '\[SEVERE\]|error|Error'
  rm -f "$STATE_DIR/needs-codegen"
  HASH="$(gate_hash "${SPECS[@]}")"     # generated files changed the tree
  ran="codegen"
fi

# ---- 1. Analyze + unit/widget tests ---------------------------------------------
if [ $need_unit = 1 ]; then
  gate_run "$FL analyze ${FLUTTER_ANALYZE_ARGS:---no-fatal-infos}" \
    || gate_fail "flutter analyze" ' error | warning |error •|warning •'
  if [ -d test ]; then
    cov=""; gate_cov_on && { cov=" --coverage"; gate_cov_begin; }
    gate_run "$FL test ${FLUTTER_TEST_ARGS:-}$cov --reporter expanded" \
      || gate_fail "flutter test" '\[E\]|Expected|Actual|Exception|Error:|FAILED|Some tests failed'
    gate_diff_coverage "" coverage/lcov.info
  fi
  gate_mark_passed unit "$HASH"
  ran="$ran${ran:+, }analyze + tests"
fi

# ---- 2. Device: integration tests + Maestro (opt-in) ----------------------------
if [ $need_device = 1 ]; then
  pick_device() {
    $FL devices --machine 2>/dev/null \
      | jq -r '[.[] | select(.targetPlatform | test("^(android|ios)"))][0].id // empty' 2>/dev/null
  }
  dev="$(pick_device)"
  if [ -z "$dev" ] && [ "${FLUTTER_AUTO_EMULATOR:-1}" = "1" ] && command -v emulator >/dev/null 2>&1; then
    avd="${FLUTTER_AVD:-$(emulator -list-avds 2>/dev/null | head -n1)}"
    if [ -n "$avd" ]; then
      nohup emulator -avd "$avd" -no-window -no-audio -no-boot-anim >/dev/null 2>&1 &
      timeout 60 adb wait-for-device >/dev/null 2>&1
      for _ in $(seq 1 90); do
        [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
        sleep 2
      done
      dev="$(pick_device)"
    fi
  fi
  [ -n "$dev" ] || gate_exit_message "✅ Flutter ${ran:-gates} passed. ⚠ Device gate skipped: no device/emulator available (create an AVD or connect a phone)."

  logcat() { GATE_EXTRA="--- logcat (flutter / crashes) ---
$(adb -s "$dev" logcat -d -t 600 2>/dev/null | grep -E 'flutter|AndroidRuntime|FATAL' | tail -n 50)"; }

  if [ -n "${FLUTTER_DEVICE_TEST_CMD:-}" ]; then
    gate_run "$FLUTTER_DEVICE_TEST_CMD" || { logcat; gate_fail "Device tests" 'FAIL|Expected|Exception|Error'; }
  elif [ -x scripts/device_test.sh ]; then
    gate_run "DEVICE_ID=$dev scripts/device_test.sh" || { logcat; gate_fail "scripts/device_test.sh" 'FAIL|Expected|Exception|Error'; }
  elif [ -d integration_test ]; then
    gate_run "$FL test integration_test -d $dev" || { logcat; gate_fail "Integration tests on $dev" '\[E\]|Expected|Exception|Error|FAILED'; }
  fi
  ran="$ran${ran:+, }integration tests"

  if [ "${FLUTTER_MAESTRO:-1}" = "1" ] && [ -d .maestro ] && command -v maestro >/dev/null 2>&1; then
    prep="${FLUTTER_MAESTRO_PREP_CMD:-$FL build apk --debug && adb -s $dev install -r build/app/outputs/flutter-apk/app-debug.apk}"
    gate_run "$prep && maestro --device $dev test .maestro/" \
      || { logcat; gate_fail "Maestro E2E flows on $dev" 'FAIL|Assertion|not visible|not found|Error'; }
    ran="$ran + Maestro"
  fi
  gate_mark_passed device "$HASH"
fi

gate_notify "Finished - gates passed ($ran)"
gate_exit_message "✅ Flutter gates passed: $ran${GATE_COV:+ · $GATE_COV}"
