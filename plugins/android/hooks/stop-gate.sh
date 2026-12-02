#!/usr/bin/env bash
# Stop: (1) unit tests + lint, always; (2) device tests when .claude/e2e-gate-on exists.
# Blocks Claude (exit 2) until they pass, at most GATE_MAX_RETRIES rounds.
#
# gates.conf overrides:
#   ANDROID_UNIT_TASKS="testDebugUnitTest lintDebug"
#   ANDROID_CONNECTED_TASK="connectedDebugAndroidTest"
#   ANDROID_MANAGED_DEVICE_TASK="pixel6api34DebugAndroidTest"
#   ANDROID_INSTALL_TASK="installDebug"
#   ANDROID_MAESTRO=1            (run .maestro/ flows on a connected device)
#   ANDROID_COVERAGE_TASK=""     (diff coverage, when GATE_DIFF_COVERAGE is set; default: Kover/JaCoCo XML task)
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
[ -x ./gradlew ] && gate_is_git || exit 0

SPECS=('*.kt' '*.kts' '*.java' '*.xml' '*.gradle' '*.toml' '*.pro' '*.properties')
gate_has_changes "${SPECS[@]}" || exit 0
HASH="$(gate_hash "${SPECS[@]}")"

need_unit=1;   gate_already_passed unit "$HASH" && need_unit=0
need_device=0; gate_e2e_on && ! gate_already_passed device "$HASH" && need_device=1
[ $need_unit = 1 ] || [ $need_device = 1 ] || exit 0

gate_retry_guard android
gate_begin_work
ran=""

# Gradle prints a line per task; drop the up-to-date noise so failures stay visible.
GRADLE_QUIET="2>&1 | grep -vE '^> Task .*( UP-TO-DATE| SKIPPED| NO-SOURCE| FROM-CACHE)?\$' ; exit \${PIPESTATUS[0]}"

# ---- 1. Unit tests + lint ---------------------------------------------------
if [ $need_unit = 1 ]; then
  gate_run "./gradlew ${ANDROID_UNIT_TASKS:-testDebugUnitTest lintDebug} --console=plain --continue $GRADLE_QUIET" \
    || gate_fail "Android unit tests / lint" 'FAILED|^e: |error:|Exception|expected|Lint found|What went wrong'
  if gate_cov_on; then
    task="${ANDROID_COVERAGE_TASK:-}"
    if [ -z "$task" ]; then
      if grep -qs "kover" ./*/build.gradle* build.gradle* gradle/libs.versions.toml; then task="koverXmlReportDebug"
      elif grep -qs "jacoco" ./*/build.gradle* build.gradle*; then task="jacocoTestReport"; fi
    fi
    if [ -n "$task" ]; then
      gate_diff_coverage "./gradlew $task --console=plain $GRADLE_QUIET" "*/build/reports/kover/*.xml" "build/reports/kover/*.xml" "*/build/reports/jacoco/*/*.xml" "*/build/reports/jacoco/*.xml"
    else
      GATE_COV="⚠ diff coverage skipped: add the Kover Gradle plugin (or set ANDROID_COVERAGE_TASK)"
    fi
  fi
  gate_mark_passed unit "$HASH"
  ran="unit tests + lint"
fi

# ---- 2. Device tests (opt-in) ------------------------------------------------
if [ $need_device = 1 ]; then
  dev="$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device" {print $1; exit}')"
  logcat() { [ -n "$dev" ] && GATE_EXTRA="--- logcat (errors) ---
$(adb -s "$dev" logcat -d -t 400 '*:E' 2>/dev/null | grep -Ev 'chatty|^-----' | tail -n 50)"; }

  if [ -n "$dev" ]; then
    export ANDROID_SERIAL="$dev"
    gate_run "./gradlew ${ANDROID_CONNECTED_TASK:-connectedDebugAndroidTest} --console=plain $GRADLE_QUIET" \
      || { logcat; gate_fail "Instrumented tests on $dev" 'FAILED|Exception|expected|What went wrong'; }
    if [ "${ANDROID_MAESTRO:-1}" = "1" ] && [ -d .maestro ] && command -v maestro >/dev/null 2>&1; then
      gate_run "./gradlew -q ${ANDROID_INSTALL_TASK:-installDebug} && maestro --device $dev test .maestro/" \
        || { logcat; gate_fail "Maestro E2E flows on $dev" 'FAIL|Assertion|not visible|not found|Error'; }
      ran="$ran${ran:+, }device tests + Maestro"
    else
      ran="$ran${ran:+, }device tests"
    fi
  elif grep -qs "managedDevices" ./*/build.gradle* build.gradle*; then
    gate_run "./gradlew ${ANDROID_MANAGED_DEVICE_TASK:-pixel6api34DebugAndroidTest} --console=plain $GRADLE_QUIET" \
      || gate_fail "Managed-device instrumented tests" 'FAILED|Exception|expected|What went wrong'
    ran="$ran${ran:+, }managed-device tests"
  else
    gate_exit_message "✅ Android ${ran:-gates} passed. ⚠ Device gate skipped: no device connected and no Gradle Managed Device configured."
  fi
  gate_mark_passed device "$HASH"
fi

gate_notify "Finished - gates passed ($ran)"
gate_exit_message "✅ Android gates passed: $ran${GATE_COV:+ · $GATE_COV}"
