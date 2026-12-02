#!/usr/bin/env bash
# Hook test suite: runs every hook script against throwaway fake projects with stubbed tools
# (gradlew, flutter, dart, tsc, eslint, vitest, make, adb, docker, notify-send...).
# No real SDKs needed. Usage: tests/run-tests.sh
set -u
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PL="$ROOT/plugins"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/gate-tests.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
PASS=0; FAIL=0

ok()   { PASS=$((PASS+1)); printf '  \033[32m✔\033[0m %s\n' "$1"; }
bad()  { FAIL=$((FAIL+1)); printf '  \033[31m✘ %s\033[0m\n' "$1"; [ -n "${2:-}" ] && printf '%s\n' "$2" | sed 's/^/      /' | head -20; }
section() { printf '\n\033[1m%s\033[0m\n' "$1"; }

# ---- stub toolbox ----------------------------------------------------------------
# Every stub logs "<name> <args>" to $CALLS and fails if $WORK/fail-<name> exists.
STUBS="$WORK/stubs"; mkdir -p "$STUBS"
CALLS="$WORK/calls.log"
mkstub() { # name [stdout-text]
  cat > "$STUBS/$1" <<EOF
#!/usr/bin/env bash
echo "$1 \$*" >> "$CALLS"
if [ -f "$WORK/fail-$1" ]; then echo "$1: FAILED: simulated failure (expected: 1, actual: 2)"; echo "error: boom in Thing.kt:12"; exit 1; fi
${2:-}
exit 0
EOF
  chmod +x "$STUBS/$1"
}
for s in ktlint notify-send make docker emulator maestro sqlc goimports gofmt; do mkstub "$s"; done
mkstub adb 'if [ "$1" = devices ]; then echo "List of devices attached"; [ -f "'"$WORK"'/adb-device" ] && printf "emulator-5554\tdevice\n"; fi'
mkstub flutter 'if [ "$1" = devices ]; then [ -f "'"$WORK"'/adb-device" ] && echo "[{\"id\":\"emulator-5554\",\"targetPlatform\":\"android-x64\"}]" || echo "[]"; fi'
mkstub dart
export PATH="$STUBS:$PATH"

# Run a hook: run_hook <script> <project> <json>  -> sets RC, OUT, ERR
run_hook() {
  local script="$1" proj="$2" json="$3"
  OUT="$(cd "$proj" && printf '%s' "$json" | CLAUDE_PROJECT_DIR="$proj" GATE_NOTIFY=1 bash "$script" 2>"$WORK/stderr")"
  RC=$?; ERR="$(cat "$WORK/stderr")"
}
new_repo() { # new_repo <name> -> echoes path; initial commit
  local d="$WORK/$1"; mkdir -p "$d"; (cd "$d" && git init -q && git config user.email t@t && git config user.name t \
    && git config commit.gpgsign false); echo "$d"
}
commit_all() { (cd "$1" && git add -A && git commit -qm init); }
STOP='{"hook_event_name":"Stop","stop_hook_active":false}'
STOP_ACTIVE='{"hook_event_name":"Stop","stop_hook_active":true}'
edit_json() { printf '{"hook_event_name":"PostToolUse","tool_name":"Edit","tool_input":{"file_path":"%s"}}' "$1"; }
reset_calls() { : > "$CALLS"; rm -f "$WORK"/fail-* "$WORK/adb-device"; }
called() { grep -q -- "$1" "$CALLS" 2>/dev/null; }

# =================================================================================
section "shared library"
for p in core android flutter nextjs backend; do
  if cmp -s "$ROOT/shared/gate-lib.sh" "$PL/$p/hooks/lib/gate-lib.sh"; then ok "$p lib in sync"
  else bad "$p/hooks/lib/gate-lib.sh differs from shared/ (run scripts/sync-lib.sh)"; fi
done
for f in "$PL"/*/hooks/*.sh "$ROOT"/shared/*.sh "$ROOT"/scripts/*.sh; do
  bash -n "$f" 2>/dev/null || bad "syntax error: $f"
done; ok "all scripts parse"
for f in "$PL"/*/hooks/hooks.json "$ROOT"/.claude-plugin/marketplace.json "$PL"/*/.claude-plugin/plugin.json; do
  jq empty "$f" 2>/dev/null || bad "invalid JSON: $f"
done; ok "all JSON parses"

# =================================================================================
section "android"
A="$(new_repo android)"; S="$PL/android/hooks"
mkdir -p "$A/app/src/main/java"
cat > "$A/gradlew" <<EOF
#!/usr/bin/env bash
echo "gradlew \$*" >> "$CALLS"
for t in "\$@"; do [ -f "$WORK/fail-gradle-\$t" ] && { echo "> Task :app:\$t FAILED"; echo "e: Foo.kt:3 Unresolved reference: bar"; exit 1; }; done
exit 0
EOF
chmod +x "$A/gradlew"; echo "class A" > "$A/app/src/main/java/A.kt"; commit_all "$A"
reset_calls

run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 0 ] && [ -z "$OUT" ] && ! called gradlew && ok "clean tree -> skipped" || bad "clean tree should skip" "$OUT $ERR"

echo "class A { val x = 1 }" > "$A/app/src/main/java/A.kt"
run_hook "$S/format-kotlin.sh" "$A" "$(edit_json "$A/app/src/main/java/A.kt")"
called "ktlint -F $A/app/src/main/java/A.kt" && ok "format hook runs ktlint on edited .kt" || bad "ktlint not called"
run_hook "$S/format-kotlin.sh" "$A" "$(edit_json "$A/README.md")"
[ "$(grep -c ktlint "$CALLS")" = 1 ] && ok "format hook ignores non-Kotlin files" || bad "ktlint called for README"

reset_calls; touch "$WORK/fail-gradle-testDebugUnitTest"
run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 2 ] && grep -q "QUALITY GATE FAILED" <<<"$ERR" && grep -q "Unresolved reference" <<<"$ERR" \
  && ok "failing unit tests -> exit 2 with errors on stderr" || bad "expected exit 2 (rc=$RC)" "$ERR"

for i in 1 2 3; do run_hook "$S/stop-gate.sh" "$A" "$STOP_ACTIVE"; done
[ $RC = 2 ] && ok "retries 1-3 still block" || bad "retry $i should block (rc=$RC)"
run_hook "$S/stop-gate.sh" "$A" "$STOP_ACTIVE"
[ $RC = 0 ] && grep -q "still failing after 3" <<<"$OUT" && called "notify-send" \
  && ok "4th consecutive failure -> released with warning + notification" || bad "retry cap not enforced (rc=$RC)" "$OUT"

reset_calls
run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 0 ] && grep -q "Android gates passed" <<<"$OUT" && called "gradlew testDebugUnitTest lintDebug" \
  && ok "fixed -> passes with systemMessage" || bad "should pass now (rc=$RC)" "$OUT $ERR"
[ ! -f "$A/.claude/.gate-state/gate-running" ] && ok "gate-running lock released" || bad "lock file left behind"
grep -qx '\*' "$A/.claude/.gate-state/.gitignore" && ok "state dir self-gitignored" || bad "state .gitignore missing"

reset_calls
run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 0 ] && [ -z "$OUT" ] && ! called gradlew && ok "unchanged since last pass -> skipped (hash cache)" || bad "should skip on same hash" "$OUT"

printf 'ANDROID_UNIT_TASKS="testDevDebugUnitTest"\n' > "$A/.claude/gates.conf"
echo "class A { val x = 2 }" > "$A/app/src/main/java/A.kt"
reset_calls; run_hook "$S/stop-gate.sh" "$A" "$STOP"
called "gradlew testDevDebugUnitTest" && ok "gates.conf overrides tasks" || bad "override ignored" "$(cat "$CALLS")"
rm "$A/.claude/gates.conf"

touch "$A/.claude/e2e-gate-on"; echo "class A { val x = 3 }" > "$A/app/src/main/java/A.kt"
reset_calls; run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 0 ] && grep -q "Device gate skipped" <<<"$OUT" && ok "e2e on, no device -> skipped with warning" || bad "no-device case" "$OUT $ERR"

reset_calls; touch "$WORK/adb-device"; mkdir -p "$A/.maestro"
run_hook "$S/stop-gate.sh" "$A" "$STOP"
called "gradlew connectedDebugAndroidTest" && called "maestro --device emulator-5554 test .maestro/" && [ $RC = 0 ] \
  && ok "e2e on + device -> instrumented + Maestro run" || bad "device path" "$OUT $ERR $(cat "$CALLS")"

echo "class A { val x = 4 }" > "$A/app/src/main/java/A.kt"
reset_calls; touch "$WORK/adb-device" "$WORK/fail-gradle-connectedDebugAndroidTest"
run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 2 ] && grep -q "Instrumented tests" <<<"$ERR" && grep -q "logcat" <<<"$ERR" \
  && ok "device test failure -> exit 2 with logcat" || bad "device failure" "$ERR"

touch "$A/.claude/gates-off"; reset_calls
run_hook "$S/stop-gate.sh" "$A" "$STOP"
[ $RC = 0 ] && ! called gradlew && ok "gates-off kill switch" || bad "kill switch ignored"
rm -f "$A/.claude/gates-off" "$A/.claude/e2e-gate-on"

P="$(new_repo not-android)"; echo x > "$P/a.kt"
run_hook "$S/stop-gate.sh" "$P" "$STOP"
[ $RC = 0 ] && [ -z "$OUT" ] && ok "non-Android project -> no-op" || bad "should no-op"

# =================================================================================
section "flutter"
F="$(new_repo flutter)"; S="$PL/flutter/hooks"
mkdir -p "$F/lib" "$F/test" "$F/integration_test"
printf 'name: app\ndependencies:\n  flutter:\n    sdk: flutter\ndev_dependencies:\n  build_runner: any\n' > "$F/pubspec.yaml"
echo "void main(){}" > "$F/lib/main.dart"; commit_all "$F"; reset_calls

printf "import 'package:freezed_annotation/freezed_annotation.dart';\npart 'user.freezed.dart';\n@freezed\nclass User {}\n" > "$F/lib/user.dart"
run_hook "$S/format-dart.sh" "$F" "$(edit_json "$F/lib/user.dart")"
called "dart format $F/lib/user.dart" && [ -f "$F/.claude/.gate-state/needs-codegen" ] \
  && ok "format hook: dart format + codegen marker for @freezed" || bad "format/marker" "$(cat "$CALLS")"
run_hook "$S/format-dart.sh" "$F" "$(edit_json "$F/lib/user.freezed.dart")"
[ "$(grep -c 'dart format' "$CALLS")" = 1 ] && ok "generated files are not formatted" || bad "formatted generated file"

reset_calls; run_hook "$S/stop-gate.sh" "$F" "$STOP"
called "dart run build_runner build --delete-conflicting-outputs" && called "flutter analyze" && called "flutter test" \
  && [ $RC = 0 ] && [ ! -f "$F/.claude/.gate-state/needs-codegen" ] \
  && ok "stop: build_runner -> analyze -> test, marker cleared" || bad "flutter stop" "$OUT $ERR $(cat "$CALLS")"

echo "void main(){ }" > "$F/lib/main.dart"; reset_calls; touch "$WORK/fail-flutter"
run_hook "$S/stop-gate.sh" "$F" "$STOP"
[ $RC = 2 ] && grep -q "flutter analyze" <<<"$ERR" && ok "analyze failure blocks" || bad "analyze failure" "$ERR"

reset_calls; touch "$F/.claude/e2e-gate-on" "$WORK/adb-device"
run_hook "$S/stop-gate.sh" "$F" "$STOP"
called "flutter test integration_test -d emulator-5554" && [ $RC = 0 ] \
  && ok "e2e on + device -> integration tests on device" || bad "flutter device path" "$OUT $ERR $(cat "$CALLS")"
rm -f "$F/.claude/e2e-gate-on"

printf '\n' > "$F/.fvmrc"; mkstub fvm; echo "void main(){  }" > "$F/lib/main.dart"; reset_calls
run_hook "$S/stop-gate.sh" "$F" "$STOP"
called "fvm flutter analyze" && ok "FVM detected -> fvm flutter" || bad "fvm not used" "$(cat "$CALLS")"
rm -f "$STUBS/fvm"

# =================================================================================
section "nextjs"
N="$(new_repo nextjs)"; S="$PL/nextjs/hooks"; B="$N/node_modules/.bin"
mkdir -p "$B" "$N/src"
echo '{"dependencies":{"next":"15.0.0"}}' > "$N/package.json"; echo '{}' > "$N/tsconfig.json"
echo 'export default []' > "$N/eslint.config.mjs"; printf 'node_modules\n' > "$N/.gitignore"
for t in tsc eslint vitest prettier prisma playwright; do
  cat > "$B/$t" <<EOF
#!/usr/bin/env bash
echo "$t \$*" >> "$CALLS"
[ -f "$WORK/fail-$t" ] && { echo "src/a.ts(1,7): error TS2322: Type 'string' is not assignable to type 'number'."; exit 1; }
exit 0
EOF
  chmod +x "$B/$t"
done
echo "export const a = 1" > "$N/src/a.ts"; echo "export const b = 1" > "$N/src/b.ts"; commit_all "$N"; reset_calls

echo "export const a = 2" > "$N/src/a.ts"
run_hook "$S/format-file.sh" "$N" "$(edit_json "$N/src/a.ts")"
called "prettier --write" && called "eslint --fix" && ok "format hook: prettier + eslint --fix" || bad "next format" "$(cat "$CALLS")"

reset_calls; run_hook "$S/stop-gate.sh" "$N" "$STOP"
called "tsc --noEmit" && called "eslint --no-warn-ignored src/a.ts" && called "vitest related --run --passWithNoTests src/a.ts" \
  && ! grep -q "src/b.ts" "$CALLS" && [ $RC = 0 ] \
  && ok "stop: tsc + eslint/vitest on CHANGED files only" || bad "next stop" "$OUT $ERR $(cat "$CALLS")"

echo "export const a = 3" > "$N/src/a.ts"; reset_calls; touch "$WORK/fail-tsc"
run_hook "$S/stop-gate.sh" "$N" "$STOP"
[ $RC = 2 ] && grep -q "error TS2322" <<<"$ERR" && ok "type error blocks with TS error text" || bad "tsc failure" "$ERR"

reset_calls; mkdir -p "$N/prisma"; echo "model U { id Int @id }" > "$N/prisma/schema.prisma"
run_hook "$S/format-file.sh" "$N" "$(edit_json "$N/prisma/schema.prisma")"
run_hook "$S/stop-gate.sh" "$N" "$STOP"
called "prisma generate" && ok "schema.prisma edit -> prisma generate" || bad "prisma codegen" "$(cat "$CALLS")"

echo "export default { projects: [{ name: 'chromium' }] }" > "$N/playwright.config.ts"
touch "$N/.claude/e2e-gate-on"; echo "export const a = 4" > "$N/src/a.ts"; reset_calls
run_hook "$S/stop-gate.sh" "$N" "$STOP"
called "playwright test --reporter=line --project=chromium" && [ $RC = 0 ] \
  && ok "e2e on -> playwright chromium" || bad "playwright" "$OUT $ERR $(cat "$CALLS")"
rm -f "$N/.claude/e2e-gate-on"

# =================================================================================
section "backend"
K="$(new_repo backend)"; S="$PL/backend/hooks"
printf 'module x\n\ngo 1.22\n' > "$K/go.mod"
cat > "$K/Makefile" <<'EOF'
typecheck:
	@true
lint:
	@true
test-unit:
	@true
migration-check:
	@true
test-integration:
	@true
EOF
echo "package main" > "$K/main.go"; commit_all "$K"; reset_calls

echo "package main // x" > "$K/main.go"
run_hook "$S/format-file.sh" "$K" "$(edit_json "$K/main.go")"
called "goimports -w $K/main.go" && ok "format hook: goimports for .go" || bad "go format" "$(cat "$CALLS")"

reset_calls; run_hook "$S/stop-gate.sh" "$K" "$STOP"
called "make typecheck" && called "make lint" && called "make test-unit" && called "make migration-check" && [ $RC = 0 ] \
  && ok "stop: Makefile targets typecheck/lint/test-unit + migration-check" || bad "backend make path" "$OUT $ERR $(cat "$CALLS")"

echo "package main // y" > "$K/main.go"; reset_calls; touch "$WORK/fail-make"
run_hook "$S/stop-gate.sh" "$K" "$STOP"
[ $RC = 2 ] && grep -q "make typecheck" <<<"$ERR" && ok "failing make target blocks" || bad "make failure" "$ERR"

reset_calls; touch "$K/.claude/e2e-gate-on"
run_hook "$S/stop-gate.sh" "$K" "$STOP"
called "docker info" && called "make test-integration" && [ $RC = 0 ] \
  && ok "e2e on -> docker check + make test-integration" || bad "integration" "$OUT $ERR $(cat "$CALLS")"

echo "package main // z" > "$K/main.go"; reset_calls; touch "$WORK/fail-docker"
run_hook "$S/stop-gate.sh" "$K" "$STOP"
[ $RC = 0 ] && grep -q "Docker is not running" <<<"$OUT" && ok "docker down -> integration skipped with warning" || bad "docker down" "$OUT"
rm -f "$K/.claude/e2e-gate-on"

printf 'BACKEND_UNIT_CMD="echo custom-unit-cmd >> %s"\n' "$CALLS" > "$K/.claude/gates.conf"
echo "package main // w" > "$K/main.go"; reset_calls
run_hook "$S/stop-gate.sh" "$K" "$STOP"
called "custom-unit-cmd" && ! called "make test-unit" && ok "BACKEND_UNIT_CMD overrides Makefile" || bad "override" "$(cat "$CALLS")"
rm "$K/.claude/gates.conf"

G="$(new_repo backend-go-auto)"; printf 'module y\n\ngo 1.22\n' > "$G/go.mod"; echo "package y" > "$G/y.go"; commit_all "$G"
mkstub go; echo "package y // c" > "$G/y.go"; reset_calls
run_hook "$S/stop-gate.sh" "$G" "$STOP"
called "go vet ./..." && called "go test -short ./..." && ok "no Makefile -> auto-detected Go: vet + test -short" || bad "go autodetect" "$(cat "$CALLS")"

# =================================================================================
section "core notifications"
C="$WORK/core"; mkdir -p "$C/.claude/.gate-state"; S="$PL/core/hooks"
reset_calls
OUT="$(cd "$C" && printf '%s' '{"message":"Claude needs your permission to use Bash"}' | CLAUDE_PROJECT_DIR="$C" bash "$S/notify.sh" notification)"
called "notify-send -a Claude Code -u critical" && grep -q "needs your permission" "$CALLS" \
  && ok "Notification -> desktop notification with message" || bad "notification" "$(cat "$CALLS")"
reset_calls; touch "$C/.claude/.gate-state/gate-running"
(cd "$C" && printf '%s' "$STOP" | CLAUDE_PROJECT_DIR="$C" bash "$S/notify.sh" stop)
! called notify-send && ok "Stop while a gate runs -> silent (gate notifies itself)" || bad "should be silent"
rm -f "$C/.claude/.gate-state/gate-running"; reset_calls
(cd "$C" && printf '%s' "$STOP" | CLAUDE_PROJECT_DIR="$C" bash "$S/notify.sh" stop)
called "notify-send" && grep -q "Finished" "$CALLS" && ok "Stop with no gate -> 'Finished'" || bad "stop notify"
reset_calls; echo "GATE_NOTIFY=0" > "$C/.claude/gates.conf"
(cd "$C" && printf '%s' "$STOP" | CLAUDE_PROJECT_DIR="$C" bash "$S/notify.sh" stop)
! called notify-send && ok "GATE_NOTIFY=0 disables notifications" || bad "notify not disabled"

# =================================================================================
section "core project context (project_context.md)"
X="$(new_repo ctx)"; S="$PL/core/hooks"
echo "print('a')" > "$X/app.py"; commit_all "$X"
START='{"hook_event_name":"SessionStart","source":"startup"}'

run_hook "$S/context-load.sh" "$X" "$START"
[ $RC = 0 ] && jq -e '.hookSpecificOutput.additionalContext | test("no project_context.md yet"; "i")' <<<"$OUT" >/dev/null \
  && [ -f "$X/.claude/.gate-state/context.fp" ] && ok "SessionStart without file: tells Claude + sets baseline" || bad "context-load (no file)" "$OUT $ERR"

run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "no changes -> no request to log" || bad "should not block without changes" "$ERR"

echo "print('b')" > "$X/app.py"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 2 ] && grep -q "create project_context.md" <<<"$ERR" && grep -q "app.py" <<<"$ERR" \
  && ok "change without log -> blocks, asks to CREATE the file, lists changed files" || bad "should block" "$RC $ERR"

printf '# Project context\n\n## Current state\n- **Project:** demo\n\n## Log\n\n### 2026-12-02: change print\n- **What:** b\n' > "$X/project_context.md"
run_hook "$S/context-gate.sh" "$X" "$STOP_ACTIVE"
[ $RC = 0 ] && ok "file created -> passes" || bad "should pass after logging" "$ERR"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "same state -> stays quiet" || bad "should stay quiet" "$ERR"

echo "print('c')" > "$X/app.py"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 2 ] && grep -q "TOP of '## Log'" <<<"$ERR" && ok "next change -> asks to ADD an entry" || bad "should ask for entry" "$ERR"
run_hook "$S/context-gate.sh" "$X" "$STOP_ACTIVE"
[ $RC = 0 ] && grep -q "was not logged" <<<"$OUT" && ok "asks only ONCE per change set, then releases with a note" || bad "ask-once" "$RC $OUT"
echo "print('c2')" > "$X/app.py"; run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 2 ] && ok "a NEW change -> asks again" || bad "should ask for new change" "$RC"

run_hook "$S/context-load.sh" "$X" "$START"
jq -e '.hookSpecificOutput.additionalContext | (test("Project:\\*\\* demo") and test("2026-12-02: change print"))' <<<"$OUT" >/dev/null \
  && ok "SessionStart loads Current state + recent entry titles" || bad "context-load content" "$OUT"
echo "print('d')" > "$X/app.py"; run_hook "$S/context-gate.sh" "$X" "$STOP"
touch "$X/.claude/context-off"; run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok ".claude/context-off disables the log request" || bad "context-off" "$ERR"
rm "$X/.claude/context-off"; echo "CONTEXT_LOG=0" > "$X/.claude/gates.conf"; run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "CONTEXT_LOG=0 disables it" || bad "CONTEXT_LOG=0" "$ERR"
rm "$X/.claude/gates.conf"
(cd "$X" && git add -A && git commit -qm "work")
run_hook "$S/context-load.sh" "$X" "$START"; echo "x" > "$X/.claude/notes"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "changes only inside .claude/ are ignored" || bad ".claude ignored" "$ERR"
P2="$WORK/nogit"; mkdir -p "$P2"; echo a > "$P2/a.txt"
run_hook "$S/context-gate.sh" "$P2" "$STOP"
[ $RC = 0 ] && ok "not a git repo -> no-op" || bad "nogit"

section "security: gates.conf is read as data, never executed"
X="$(new_repo conf)"; S="$PL/core/hooks"; echo a > "$X/a.txt"; commit_all "$X"; mkdir -p "$X/.claude"
PWN="$WORK/pwned"; rm -f "$PWN"
cat > "$X/.claude/gates.conf" <<CONF
touch "$PWN"
GATE_NOTIFY=\$(touch "$PWN")
export GATE_MAX_RETRIES="7"   # comment
CONTEXT_FILE='notes.md'
NEXT_APP_DIR=apps/web # trailing comment
PATH=/evil
gate_fail() { touch "$PWN"; }
CONF
( cd "$X"; PROJECT="$X"; . "$ROOT/shared/gate-lib.sh"; gate_load_conf "$X/.claude/gates.conf"
  printf '%s|%s|%s|%s|%s\n' "$GATE_MAX_RETRIES" "$CONTEXT_FILE" "$NEXT_APP_DIR" "$GATE_NOTIFY" "$(type -t gate_fail)" ) > "$WORK/conf.out"
[ ! -e "$PWN" ] && ok "commands, \$(...) and functions in gates.conf are NOT executed" || bad "gates.conf executed code!"
[ "$(cat "$WORK/conf.out")" = '7|notes.md|apps/web|$(touch "'"$PWN"'")|function' ] \
  && ok "KEY=value, export, quotes and comments parsed; PATH and other keys ignored" || bad "conf parse" "$(cat "$WORK/conf.out")"
for h in "$S/notify.sh" "$S/context-load.sh" "$S/context-gate.sh" "$PL/backend/hooks/stop-gate.sh" "$PL/android/hooks/format-kotlin.sh"; do
  run_hook "$h" "$X" '{"hook_event_name":"Stop","stop_hook_active":false,"message":"hi"}'
done
[ ! -e "$PWN" ] && ok "no hook executes code from a cloned repo's gates.conf" || bad "a hook executed gates.conf"

section "core project context: secrets, size limits"
X="$(new_repo ctx2)"; echo a > "$X/a.py"; commit_all "$X"
run_hook "$S/context-load.sh" "$X" "$START"; echo b > "$X/a.py"
printf '# Project context\n\n## Current state\n- **Key decisions:** API keys live in the secret manager; password hashing uses argon2.\n- Use <API_KEY> as placeholder.\n\n## Log\n\n### 2026-12-02: x\n- **What:** set DATABASE_URL in .env (not committed)\n' > "$X/project_context.md"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "normal words like 'password hashing' / 'API keys' / <API_KEY> are not flagged" || bad "false positive secret" "$ERR"
echo c > "$X/a.py"
printf -- '- db: postgres://admin:S3cretPass99@db.example.com/app\n' >> "$X/project_context.md"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 2 ] && grep -q "contains a secret" <<<"$ERR" && grep -q "line 11" <<<"$ERR" && ! grep -q "S3cretPass99" <<<"$ERR" \
  && ok "secret in project_context.md -> blocks, names the line, does not echo the secret" || bad "secret block" "$RC $ERR"
miss=""
for sec in 'AKIAIOSFODNN7EXAMPLE' 'ghp_aBcDeFgHiJkLmNoPqRsTuVwXyZ0123456789' 'API_KEY=abcd1234efgh5678' 'password: "hunter2hunter2"' '-----BEGIN RSA PRIVATE KEY-----' 'sk-proj-Ab3dEf6hIj9kLm2nOp5qRs8tUv1wXy4z0123'; do
  printf '%s\n' "$sec" > "$WORK/sec.md"
  ( cd "$WORK"; CONTEXT_FILE=sec.md; . "$S/context-lib.sh"; [ -n "$(context_secret_lines)" ] ) || miss="$miss ${sec:0:12}"
done
[ -z "$miss" ] && ok "detects AWS / GitHub / OpenAI-style keys, KEY=value, quoted passwords, private keys" || bad "secrets not detected:$miss"
sed -i 's#postgres://.*#see <DATABASE_URL> in .env#' "$X/project_context.md"; run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 0 ] && ok "secret replaced by a placeholder -> passes" || bad "after removing secret" "$ERR"

{ printf '# Project context\n\n## Current state\n'; for i in $(seq 1 80); do printf -- '- line %02d of a very long current state section that keeps going\n' "$i"; done
  printf '\n## Log\n\n'; for i in $(seq 1 35); do printf '### 2026-11-%02d: entry %d\n- **What:** w\n\n' "$((i%28+1))" "$i"; done; } > "$X/project_context.md"
run_hook "$S/context-load.sh" "$X" "$START"
C="$(jq -r .hookSpecificOutput.additionalContext <<<"$OUT")"
[ "${#C}" -lt 2100 ] && grep -q "cut to 1500 characters" <<<"$C" && [ "$(grep -c '^- 2026' <<<"$C")" = 3 ] && grep -q "35 entries" <<<"$C" \
  && ok "SessionStart memory is capped (${#C} chars), 3 newest titles, suggests tidy at 35 entries" || bad "load cap" "${#C} $C"
echo d > "$X/a.py"
printf '\n### 2026-12-03: entry 36\n' >> "$X/project_context.md"
run_hook "$S/context-gate.sh" "$X" "$STOP"
[ $RC = 2 ] && grep -q "docs/context-archive.md" <<<"$ERR" && ok "log over 30 entries -> asks to tidy into docs/context-archive.md" || bad "tidy ask" "$RC $ERR"
run_hook "$S/context-gate.sh" "$X" "$STOP_ACTIVE"
[ $RC = 0 ] && ok "tidy request is not repeated for the same file" || bad "tidy repeat" "$RC $ERR"
printf 'CONTEXT_FILE="../../etc/passwd"\n' > "$X/.claude/gates.conf"
( cd "$X"; PROJECT="$X"; . "$ROOT/shared/gate-lib.sh"; gate_load_conf "$X/.claude/gates.conf"; . "$S/context-lib.sh"; echo "$CONTEXT_FILE" ) | grep -qx "project_context.md" \
  && ok "CONTEXT_FILE cannot point outside the project" || bad "CONTEXT_FILE traversal"
rm -f "$X/.claude/gates.conf"

section "diff coverage (diff-coverage.py)"
DC="$ROOT/shared/diff-coverage.py"
for p in core android flutter nextjs backend; do
  cmp -s "$DC" "$PL/$p/hooks/lib/diff-coverage.py" || bad "$p diff-coverage.py out of sync (run scripts/sync-lib.sh)"
done; ok "diff-coverage.py in sync in all plugins"
C="$(new_repo cov)"
mkdir -p "$C/lib" "$C/test"
printf 'a\nb\nc\n' > "$C/lib/cart.dart"; printf 't\n' > "$C/test/cart_test.dart"; commit_all "$C"
printf 'a\nb\nc\nd\ne\nf\ng\n' > "$C/lib/cart.dart"            # lines 4-7 new
printf 't\nt2\n' > "$C/test/cart_test.dart"                       # test file: ignored
printf 'x\ny\n' > "$C/lib/new.dart"                               # untracked: all new
covrun() { (cd "$C" && python3 "$DC" "$@" 2>&1); }
# lcov: lines 4,5 covered; 6 not; 7 not executable; new.dart lines 1-2 covered
printf 'SF:%s/lib/cart.dart\nDA:1,1\nDA:4,3\nDA:5,1\nDA:6,0\nend_of_record\nSF:lib/new.dart\nDA:1,1\nDA:2,2\nend_of_record\n' "$C" > "$C/lcov.info"
OUTC="$(covrun --report lcov.info --min 70)"; rc=$?
[ $rc = 0 ] && grep -q "80% of changed lines run by tests (4/5)" <<<"$OUTC" && grep -q "lib/cart.dart: lines 6" <<<"$OUTC" && ! grep -q cart_test <<<"$OUTC" \
  && ok "lcov: 4/5 changed coverable lines -> 80%, names uncovered line, ignores test files" || bad "lcov" "$rc $OUTC"
OUTC="$(covrun --report lcov.info --min 90)"; rc=$?
[ $rc = 1 ] && grep -q "minimum 90%" <<<"$OUTC" && ok "below --min -> exit 1" || bad "min fail" "$rc $OUTC"
# cobertura (coverage.py style, absolute <source>)
cat > "$C/coverage.xml" <<XML
<?xml version="1.0" ?><coverage><sources><source>$C</source></sources><packages><package><classes>
<class filename="lib/cart.dart"><lines><line number="4" hits="0"/><line number="5" hits="0"/><line number="6" hits="1"/></lines></class>
</classes></package></packages></coverage>
XML
OUTC="$(covrun --report coverage.xml --min 50)"; rc=$?
[ $rc = 1 ] && grep -q "33% .* (1/3)" <<<"$OUTC" && grep -q "lines 4-5" <<<"$OUTC" && grep -q "no coverage data.*lib/new.dart" <<<"$OUTC" \
  && ok "Cobertura XML: 1/3 -> 33% fails min 50, groups ranges, lists files without data" || bad "cobertura" "$rc $OUTC"
# JaCoCo / Kover (package path + file name, matched by suffix)
D="$(new_repo jac)"; mkdir -p "$D/app/src/main/java/com/x"; printf 'a\n' > "$D/app/src/main/java/com/x/Cart.kt"; commit_all "$D"
printf 'a\nb\nc\n' > "$D/app/src/main/java/com/x/Cart.kt"
printf '<report name="r"><package name="com/x"><sourcefile name="Cart.kt"><line nr="2" mi="0" ci="4"/><line nr="3" mi="2" ci="0"/></sourcefile></package></report>' > "$D/k.xml"
OUTC="$(cd "$D" && python3 "$DC" --report k.xml --min 50 2>&1)"; rc=$?
[ $rc = 0 ] && grep -q "50% .* (1/2)" <<<"$OUTC" && ok "JaCoCo/Kover XML matched by package path suffix" || bad "jacoco" "$rc $OUTC"
# Go cover profile
G="$(new_repo gocov)"; printf 'package a\n' > "$G/a.go"; commit_all "$G"; printf 'package a\nfunc A() int {\n\treturn 1\n}\n' > "$G/a.go"
printf 'mode: set\nexample.com/m/a.go:2.14,4.2 1 0\n' > "$G/coverage.out"
OUTC="$(cd "$G" && python3 "$DC" --report coverage.out --min 1 2>&1)"; rc=$?
[ $rc = 1 ] && grep -q "0% .* (0/3)" <<<"$OUTC" && ok "Go cover profile parsed (module path suffix)" || bad "go profile" "$rc $OUTC"
(cd "$G" && git checkout -q -- a.go)
OUTC="$(cd "$G" && python3 "$DC" --report coverage.out --min 90 2>&1)"; rc=$?
[ $rc = 0 ] && grep -q "no changed lines" <<<"$OUTC" && ok "no changed coverable lines -> passes" || bad "no lines" "$rc $OUTC"

section "diff coverage in the gates (GATE_DIFF_COVERAGE)"
K="$(new_repo bcov)"; S="$PL/backend/hooks"
printf 'module x\n\ngo 1.22\n' > "$K/go.mod"; printf 'test-unit:\n\t@true\n' > "$K/Makefile"
printf 'package main\n' > "$K/main.go"; commit_all "$K"; mkdir -p "$K/.claude"
printf 'package main\nfunc A() int {\n\treturn 1\n}\n' > "$K/main.go"
printf 'mode: set\nx/main.go:2.14,4.2 1 0\n' > "$WORK/cov-bad.out"; printf 'mode: set\nx/main.go:2.14,4.2 1 1\n' > "$WORK/cov-good.out"
printf 'GATE_DIFF_COVERAGE=70\nBACKEND_COVERAGE_CMD="cp %s coverage.out"\n' "$WORK/cov-bad.out" > "$K/.claude/gates.conf"
reset_calls; run_hook "$S/stop-gate.sh" "$K" "$STOP"
[ $RC = 2 ] && grep -q "Diff coverage below 70%" <<<"$ERR" && grep -q "main.go: lines 2-4" <<<"$ERR" \
  && ok "gate blocks when changed lines are not covered, lists the lines for Claude" || bad "cov gate block" "$RC $ERR"
printf 'GATE_DIFF_COVERAGE=70\nBACKEND_COVERAGE_CMD="cp %s coverage.out"\n' "$WORK/cov-good.out" > "$K/.claude/gates.conf"
reset_calls; run_hook "$S/stop-gate.sh" "$K" "$STOP_ACTIVE"
[ $RC = 0 ] && grep -q "Diff coverage: 100%" <<<"$OUT" && ok "covered -> passes, result shown in the gate message" || bad "cov gate pass" "$RC $OUT $ERR"
printf 'GATE_DIFF_COVERAGE=70\nBACKEND_COVERAGE_CMD="true"\n' > "$K/.claude/gates.conf"; touch -d '2000-01-01' "$K/coverage.out"
echo "// z" >> "$K/main.go"; reset_calls; run_hook "$S/stop-gate.sh" "$K" "$STOP"
[ $RC = 0 ] && grep -q "no fresh coverage report" <<<"$OUT" && ok "stale report from an earlier run is never used" || bad "stale report" "$RC $OUT $ERR"
rm -f "$K/.claude/gates.conf"; echo "// w" >> "$K/main.go"; reset_calls; run_hook "$S/stop-gate.sh" "$K" "$STOP"
[ $RC = 0 ] && ! grep -q "Diff coverage" <<<"$OUT" && ok "off by default (no GATE_DIFF_COVERAGE)" || bad "cov default off" "$OUT"

section "pre-commit hook (/core:precommit)"
H="$(new_repo pc)"; LAUNCH="$PL/core/skills/precommit/pre-commit"
[ -x "$LAUNCH" ] && [ "$(git -C "$ROOT" ls-files -s plugins/core/skills/precommit/pre-commit 2>/dev/null | cut -c1-6)" != "100644" ] \
  && ok "launcher file is executable (git ignores non-executable hooks)" || bad "launcher is not executable"
printf 'module x\n\ngo 1.22\n' > "$H/go.mod"; printf 'test-unit:\n\t@true\ntest-integration:\n\t@true\n' > "$H/Makefile"
printf 'package main\n' > "$H/main.go"; mkdir -p "$H/.claude" "$H/.githooks"
printf '{"enabledPlugins":{"core@agentic-shipgate":true,"backend@agentic-shipgate":true,"other@elsewhere":true}}\n' > "$H/.claude/settings.json"
cp "$LAUNCH" "$H/.githooks/pre-commit"; chmod +x "$H/.githooks/pre-commit"; commit_all "$H"
(cd "$H" && git config core.hooksPath .githooks)
pcommit() { (cd "$H" && git add -A && env SHIPGATE_PLUGINS_DIR="$PL" "$@" git commit -qm "c$RANDOM" 2>&1); }
echo "// 1" >> "$H/main.go"; touch "$WORK/fail-make" "$H/.claude/e2e-gate-on"; reset_calls; touch "$WORK/fail-make"
before="$(git -C "$H" rev-parse HEAD)"; PCO="$(pcommit)"
[ "$(git -C "$H" rev-parse HEAD)" = "$before" ] && grep -q "pre-commit check failed: make test-unit" <<<"$PCO" && grep -q "no-verify" <<<"$PCO" \
  && ok "failing check blocks the commit with a plain message for people" || bad "precommit block" "$PCO"
! called "make test-integration" && ! called "docker" && ok "device/integration tests never run in pre-commit (even with e2e on)" || bad "e2e ran in precommit" "$(cat "$CALLS")"
for i in 1 2 3 4 5; do pcommit >/dev/null; done
[ "$(git -C "$H" rev-parse HEAD)" = "$before" ] && ok "no retry limit for people: still blocked after 6 tries" || bad "retry guard leaked into precommit"
rm -f "$WORK/fail-make"; reset_calls; PCO="$(pcommit)"
[ "$(git -C "$H" rev-parse HEAD)" != "$before" ] && grep -q "Backend gates passed" <<<"$PCO" && ! grep -q '"systemMessage"' <<<"$PCO" \
  && ok "passing checks -> commit goes through, readable summary" || bad "precommit pass" "$PCO"
echo "// 2" >> "$H/main.go"; touch "$WORK/fail-make"; before="$(git -C "$H" rev-parse HEAD)"
(cd "$H" && git add -A && SHIPGATE_PLUGINS_DIR="$PL" git commit -q --no-verify -m skip 2>&1) >/dev/null
[ "$(git -C "$H" rev-parse HEAD)" != "$before" ] && ok "git commit --no-verify skips it" || bad "no-verify"
echo "// 3" >> "$H/main.go"; before="$(git -C "$H" rev-parse HEAD)"; pcommit SHIPGATE_PRECOMMIT=0 >/dev/null
[ "$(git -C "$H" rev-parse HEAD)" != "$before" ] && ok "SHIPGATE_PRECOMMIT=0 turns it off" || bad "SHIPGATE_PRECOMMIT=0"
# real plugin lookup through Claude's registry (no SHIPGATE_PLUGINS_DIR)
FAKECFG="$WORK/claudecfg"; mkdir -p "$FAKECFG/plugins"
jq -n --arg p "$H" --arg d "$PL/backend" '{version:2,plugins:{"backend@agentic-shipgate":[{scope:"project",projectPath:$p,installPath:$d}]}}' > "$FAKECFG/plugins/installed_plugins.json"
echo "// 4" >> "$H/main.go"; touch "$WORK/fail-make"; before="$(git -C "$H" rev-parse HEAD)"
PCO="$(cd "$H" && git add -A && CLAUDE_CONFIG_DIR="$FAKECFG" git commit -qm reg 2>&1)"
[ "$(git -C "$H" rev-parse HEAD)" = "$before" ] && grep -q "running backend checks" <<<"$PCO" \
  && ok "finds the installed plugin through Claude's installed_plugins.json" || bad "registry lookup" "$PCO"
rm -f "$WORK/fail-make"
PCO="$(cd "$H" && CLAUDE_CONFIG_DIR="$WORK/empty" bash .githooks/pre-commit 2>&1)"; rc=$?
[ $rc = 0 ] && grep -q "not installed here" <<<"$PCO" && ok "plugin not installed on this machine -> warns and lets the commit through" || bad "missing plugin" "$rc $PCO"
printf '{}' > "$H/.claude/settings.json"
PCO="$(cd "$H" && CLAUDE_CONFIG_DIR="$WORK/empty" bash .githooks/pre-commit 2>&1)"; rc=$?
[ $rc = 0 ] && grep -q "no agentic-shipgate stack plugin enabled" <<<"$PCO" && ok "no stack plugin enabled -> does nothing" || bad "no stacks" "$rc $PCO"
rm -f "$H/.claude/e2e-gate-on"

section "new core commands"
for s in ship onboard precommit; do
  f="$PL/core/skills/$s/SKILL.md"
  [ -f "$f" ] && grep -q "^disable-model-invocation: true" "$f" && ok "/core:$s exists and only runs when you type it" || bad "/core:$s skill"
done
grep -q "Never merge" "$PL/core/skills/ship/SKILL.md" && grep -q "Never use \`--no-verify\`" "$PL/core/skills/ship/SKILL.md" \
  && grep -q "never push directly to the default branch\|Never push directly to the default branch" "$PL/core/skills/ship/SKILL.md" \
  && ok "/core:ship rules: never merge, never --no-verify, never push to the default branch" || bad "ship rules"

# =================================================================================
printf '\n\033[1mResult: %d passed, %d failed\033[0m\n' "$PASS" "$FAIL"
[ "$FAIL" = 0 ]
