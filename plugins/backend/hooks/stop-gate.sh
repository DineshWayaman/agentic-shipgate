#!/usr/bin/env bash
# Stop: (1) codegen if needed + typecheck + lint + UNIT tests + migration drift check, always;
#       (2) integration + contract tests (real deps via Docker) when .claude/e2e-gate-on exists.
#
# Resolution order for step 1:
#   BACKEND_UNIT_CMD (gates.conf)  >  Makefile targets typecheck/lint/test-unit  >  auto-detect per stack
#
# gates.conf overrides:
#   BACKEND_UNIT_CMD=""             BACKEND_CODEGEN_CMD=""
#   BACKEND_MIGRATION_CHECK_CMD=""  (e.g. "uv run alembic check", "python manage.py makemigrations --check --dry-run")
#   BACKEND_INTEGRATION_CMD=""      (default: make test-integration [+ make test-contract])
#   BACKEND_COVERAGE_CMD=""         (diff coverage, when GATE_DIFF_COVERAGE is set; default: make coverage,
#                                    else pytest-cov / go test -coverprofile / vitest --coverage)
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/backend-env.sh"
is_backend_project && gate_is_git || exit 0

SPECS=('*.py' '*.go' '*.ts' '*.js' '*.mjs' '*.java' '*.kt' '*.kts' '*.rs' '*.sql' '*.prisma' '*.proto'
       'go.mod' 'go.sum' 'pyproject.toml' 'requirements*.txt' 'package.json' 'Cargo.toml' '*.gradle' 'pom.xml' 'Makefile')
gate_has_changes "${SPECS[@]}" || exit 0

need_codegen=0; [ -f "$STATE_DIR/needs-codegen" ] && need_codegen=1
HASH="$(gate_hash "${SPECS[@]}")"
need_unit=1;  [ $need_codegen = 0 ] && gate_already_passed unit "$HASH" && need_unit=0
need_int=0;   gate_e2e_on && ! gate_already_passed integration "$HASH" && need_int=1
[ $need_unit = 1 ] || [ $need_int = 1 ] || exit 0

gate_retry_guard backend
gate_begin_work
ran=""
ERR='error|Error|FAIL|FAILED|failed|panic:|Traceback|AssertionError|expected|E   '

# ---- 0. Codegen ----------------------------------------------------------------
if [ $need_codegen = 1 ]; then
  cmd="${BACKEND_CODEGEN_CMD:-}"
  if [ -z "$cmd" ]; then
    if gate_make_has generate; then cmd="make generate"
    elif [ -x node_modules/.bin/prisma ]; then cmd="node_modules/.bin/prisma generate"
    elif has_sqlc && command -v sqlc >/dev/null 2>&1; then cmd="sqlc generate"
    elif [ -f buf.gen.yaml ] && command -v buf >/dev/null 2>&1; then cmd="buf generate"
    fi
  fi
  if [ -n "$cmd" ]; then
    gate_run "$cmd" || gate_fail "Code generation ($cmd)" "$ERR"
    ran="codegen"
  fi
  rm -f "$STATE_DIR/needs-codegen"
  HASH="$(gate_hash "${SPECS[@]}")"
fi

# ---- 1. Typecheck + lint + unit tests -------------------------------------------------
run_step() { gate_run "$2" || gate_fail "$1" "$ERR"; ran="$ran${ran:+, }$1"; }

if [ $need_unit = 1 ]; then
  if [ -n "${BACKEND_UNIT_CMD:-}" ]; then
    run_step "unit checks" "$BACKEND_UNIT_CMD"
  elif gate_make_has test-unit || gate_make_has lint || gate_make_has typecheck; then
    for t in typecheck lint test-unit; do gate_make_has "$t" && run_step "make $t" "make $t"; done
  else
    if is_python; then
      r="$(py_run)"
      py_has ruff && run_step "ruff" "$r ruff check ."
      if py_has mypy && { grep -qs '\[tool.mypy\]' pyproject.toml || [ -f mypy.ini ]; }; then run_step "mypy" "$r mypy ."; fi
      if py_has pyright && grep -qs '\[tool.pyright\]' pyproject.toml; then run_step "pyright" "$r pyright"; fi
      # exit code 5 = no tests collected -> treat as pass
      py_has pytest && run_step "pytest (unit)" "$r pytest -q -x -m 'not integration' -p no:cacheprovider; rc=\$?; [ \$rc -eq 5 ] && exit 0; exit \$rc"
    fi
    if is_go; then
      run_step "go vet" "go vet ./..."
      command -v golangci-lint >/dev/null 2>&1 && run_step "golangci-lint" "golangci-lint run"
      run_step "go test -short" "go test -short ./..."
    fi
    if is_node; then
      B=node_modules/.bin
      [ -f tsconfig.json ] && [ -x "$B/tsc" ] && run_step "tsc" "$B/tsc --noEmit --pretty false"
      mapfile -t changed < <(gate_changed_files '*.ts' '*.js' '*.mjs' | grep -Ev '(^|/)(node_modules|dist|build)/')
      if [ ${#changed[@]} -gt 0 ] && [ -x "$B/eslint" ] && gate_has_glob "eslint.config.*" ".eslintrc*"; then
        run_step "eslint" "$B/eslint --no-warn-ignored$(gate_quote "${changed[@]}")"
      fi
      if [ ${#changed[@]} -gt 0 ]; then
        if [ -x "$B/vitest" ]; then run_step "vitest related" "$B/vitest related --run --passWithNoTests$(gate_quote "${changed[@]}")"
        elif [ -x "$B/jest" ]; then run_step "jest related" "$B/jest --findRelatedTests --passWithNoTests$(gate_quote "${changed[@]}")"
        fi
      fi
    fi
    is_gradle && run_step "gradle test" "./gradlew test --console=plain"
    is_maven && ! is_gradle && run_step "maven test" "$( [ -x ./mvnw ] && echo ./mvnw || echo mvn ) -q test"
    if is_rust; then
      run_step "cargo clippy" "cargo clippy --all-targets -q -- -D warnings"
      run_step "cargo test" "cargo test -q"
    fi
  fi

  # diff coverage (opt-in): the command must write coverage.xml, coverage/lcov.info, lcov.info or coverage.out
  if gate_cov_on; then
    cmd="${BACKEND_COVERAGE_CMD:-}"
    if [ -z "$cmd" ]; then
      if gate_make_has coverage; then cmd="make coverage"
      elif is_python && $(py_run) python -c "import pytest_cov" >/dev/null 2>&1; then
        cmd="$(py_run) pytest -q -m 'not integration' -p no:cacheprovider --cov --cov-report=xml:coverage.xml"
      elif is_go; then cmd="go test -short -coverprofile=coverage.out ./..."
      elif is_node && [ -x node_modules/.bin/vitest ] && [ -d node_modules/@vitest/coverage-v8 ]; then
        cmd="node_modules/.bin/vitest run --coverage.enabled --coverage.reporter=lcov --coverage.reportsDirectory=coverage"
      fi
    fi
    if [ -n "$cmd" ]; then gate_diff_coverage "$cmd" coverage.xml coverage/lcov.info lcov.info coverage.out coverage/cobertura-coverage.xml
    else GATE_COV="⚠ diff coverage skipped: install pytest-cov / @vitest/coverage-v8, or set BACKEND_COVERAGE_CMD"; fi
  fi

  # migration drift: model changed but no migration
  if [ -n "${BACKEND_MIGRATION_CHECK_CMD:-}" ]; then run_step "migration check" "$BACKEND_MIGRATION_CHECK_CMD"
  elif gate_make_has migration-check; then run_step "migration check" "make migration-check"
  fi
  gate_mark_passed unit "$HASH"
fi

# ---- 2. Integration + contract tests (opt-in, needs Docker) ----------------------------
if [ $need_int = 1 ]; then
  docker info >/dev/null 2>&1 || gate_exit_message "✅ Backend gates passed: ${ran:-unit}. ⚠ Integration gate skipped: Docker is not running."
  cmd="${BACKEND_INTEGRATION_CMD:-}"
  if [ -z "$cmd" ]; then
    gate_make_has test-integration && cmd="make test-integration"
    gate_make_has test-contract && cmd="${cmd:+$cmd && }make test-contract"
  fi
  [ -n "$cmd" ] || gate_exit_message "✅ Backend gates passed: ${ran:-unit}. ⚠ Integration gate skipped: set BACKEND_INTEGRATION_CMD in .claude/gates.conf or add a 'test-integration' Makefile target."
  if ! gate_run "$cmd"; then
    if gate_has_glob "docker-compose*.yml" "compose*.yml" "docker-compose*.yaml" "compose*.yaml"; then
      GATE_EXTRA="--- docker compose logs (tail) ---
$(docker compose logs --no-color --tail 40 2>/dev/null | tail -n 60)"
    fi
    gate_fail "Integration / contract tests" "$ERR"
  fi
  gate_mark_passed integration "$HASH"
  ran="$ran${ran:+, }integration tests"
fi

gate_notify "Finished - gates passed ($ran)"
gate_exit_message "✅ Backend gates passed: $ran${GATE_COV:+ · $GATE_COV}"
