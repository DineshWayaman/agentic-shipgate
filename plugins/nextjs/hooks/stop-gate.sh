#!/usr/bin/env bash
# Stop: (1) prisma generate if needed + tsc + eslint (changed files) + related unit tests, always;
#       (2) Playwright e2e when .claude/e2e-gate-on exists.
#
# gates.conf overrides:
#   NEXT_UNIT_CMD=""                 (replace step 1 entirely, e.g. "pnpm check")
#   NEXT_CODEGEN_CMD="node_modules/.bin/prisma generate"
#   NEXT_E2E_CMD=""                  (default: playwright test --project=chromium)
#   NEXT_APP_DIR="."                 (monorepo: path of the Next.js app)
#   NEXT_COVERAGE_CMD=""             (diff coverage with NEXT_UNIT_CMD; must write coverage/lcov.info)
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
cd "${NEXT_APP_DIR:-.}" 2>/dev/null || exit 0
grep -qs '"next"' package.json && gate_is_git || exit 0
BIN=node_modules/.bin
[ -d node_modules ] || gate_exit_message "⚠ Next.js gates skipped: node_modules missing (run your package manager's install)."

SRC=('*.ts' '*.tsx' '*.js' '*.jsx' '*.mjs' '*.cjs')
SPECS=("${SRC[@]}" '*.css' '*.scss' '*.prisma' 'package.json')
gate_has_changes "${SPECS[@]}" || exit 0

need_codegen=0; [ -f "$STATE_DIR/needs-codegen" ] && need_codegen=1
HASH="$(gate_hash "${SPECS[@]}")"
need_unit=1;   [ $need_codegen = 0 ] && gate_already_passed unit "$HASH" && need_unit=0
need_e2e=0;    gate_e2e_on && ! gate_already_passed e2e "$HASH" && need_e2e=1
[ $need_unit = 1 ] || [ $need_e2e = 1 ] || exit 0

gate_retry_guard nextjs
gate_begin_work
ran=""

# ---- 0. Codegen (Prisma) -------------------------------------------------------
if [ $need_codegen = 1 ]; then
  cmd="${NEXT_CODEGEN_CMD:-}"
  [ -z "$cmd" ] && [ -x "$BIN/prisma" ] && cmd="$BIN/prisma generate"
  if [ -n "$cmd" ]; then
    gate_run "$cmd" || gate_fail "Prisma codegen" 'Error|error'
    ran="codegen"
  fi
  rm -f "$STATE_DIR/needs-codegen"
fi

# ---- 1. Typecheck + lint + related tests ----------------------------------------
if [ $need_unit = 1 ]; then
  if [ -n "${NEXT_UNIT_CMD:-}" ]; then
    gate_run "$NEXT_UNIT_CMD" || gate_fail "$NEXT_UNIT_CMD" 'error|Error|FAIL|✗|×'
    if gate_cov_on; then
      if [ -n "${NEXT_COVERAGE_CMD:-}" ]; then gate_diff_coverage "$NEXT_COVERAGE_CMD" coverage/lcov.info
      else GATE_COV="⚠ diff coverage skipped: set NEXT_COVERAGE_CMD (NEXT_UNIT_CMD is custom)"; fi
    fi
  else
    mapfile -t changed < <(gate_changed_files "${SRC[@]}" | grep -Ev '(^|/)(node_modules|\.next|dist|coverage)/|next-env\.d\.ts$')
    if [ -f tsconfig.json ] && [ -x "$BIN/tsc" ]; then
      gate_run "$BIN/tsc --noEmit --pretty false" || gate_fail "TypeScript (tsc --noEmit)" 'error TS'
    fi
    if [ ${#changed[@]} -gt 0 ] && [ -x "$BIN/eslint" ] && gate_has_glob "eslint.config.*" ".eslintrc*"; then
      gate_run "$BIN/eslint --no-warn-ignored$(gate_quote "${changed[@]}")" || gate_fail "ESLint (changed files)" 'error'
    fi
    cov=""
    if gate_cov_on; then
      if [ -x "$BIN/vitest" ]; then
        if [ -d node_modules/@vitest/coverage-v8 ] || [ -d node_modules/@vitest/coverage-istanbul ]; then
          cov=" --coverage.enabled --coverage.reporter=lcov --coverage.reportsDirectory=coverage"; gate_cov_begin
        else GATE_COV="⚠ diff coverage skipped: install @vitest/coverage-v8"; fi
      elif [ -x "$BIN/jest" ]; then cov=" --coverage --coverageReporters=lcov --coverageDirectory=coverage"; gate_cov_begin
      fi
    fi
    if [ ${#changed[@]} -gt 0 ]; then
      if [ -x "$BIN/vitest" ]; then
        gate_run "$BIN/vitest related --run --passWithNoTests$cov$(gate_quote "${changed[@]}")" \
          || gate_fail "Vitest (tests related to changed files)" 'FAIL|AssertionError|Error:|expected|×'
      elif [ -x "$BIN/jest" ]; then
        gate_run "$BIN/jest --findRelatedTests --passWithNoTests$cov$(gate_quote "${changed[@]}")" \
          || gate_fail "Jest (tests related to changed files)" '●|FAIL|Expected|Received'
      fi
      [ -n "$cov" ] && gate_diff_coverage "" coverage/lcov.info
    fi
  fi
  gate_mark_passed unit "$HASH"
  ran="$ran${ran:+, }typecheck + lint + related tests"
fi

# ---- 2. Playwright (opt-in) -------------------------------------------------------
if [ $need_e2e = 1 ]; then
  if [ -n "${NEXT_E2E_CMD:-}" ]; then
    cmd="$NEXT_E2E_CMD"
  elif gate_has_glob "playwright.config.*" && [ -x "$BIN/playwright" ]; then
    cmd="$BIN/playwright test --reporter=line"
    grep -qs "chromium" playwright.config.* && cmd="$cmd --project=chromium"
  else
    gate_exit_message "✅ Next.js ${ran:-gates} passed. ⚠ E2E gate skipped: no playwright.config found."
  fi
  gate_run "$cmd" || gate_fail "Playwright E2E" '✘|Error:|expect\(|Timeout|failed'
  gate_mark_passed e2e "$HASH"
  ran="$ran${ran:+, }Playwright e2e"
fi

gate_notify "Finished - gates passed ($ran)"
gate_exit_message "✅ Next.js gates passed: $ran${GATE_COV:+ · $GATE_COV}"
