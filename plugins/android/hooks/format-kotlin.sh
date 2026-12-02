#!/usr/bin/env bash
# PostToolUse: format the Kotlin file Claude just edited. Never blocks.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
[ -x ./gradlew ] || exit 0
[ "${ANDROID_FORMAT_ON_EDIT:-1}" = "1" ] || exit 0

f="$(gate_json .tool_input.file_path)"
case "$f" in *.kt|*.kts) ;; *) exit 0 ;; esac
[ -f "$f" ] || exit 0

if command -v ktlint >/dev/null 2>&1; then
  ktlint -F "$f" >/dev/null 2>&1           # fast path (~1s)
elif grep -qs "spotless" build.gradle.kts build.gradle gradle/libs.versions.toml; then
  ./gradlew -q spotlessApply -PspotlessIdeHook="$f" >/dev/null 2>&1
fi
exit 0
