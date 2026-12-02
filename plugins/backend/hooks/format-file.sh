#!/usr/bin/env bash
# PostToolUse: format + autofix the edited file by language; flag codegen. Never blocks.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/backend-env.sh"
is_backend_project || exit 0

f="$(gate_json .tool_input.file_path)"
[ -f "$f" ] || exit 0
case "$f" in */node_modules/*|*/.venv/*|*/vendor/*|*/build/*|*/target/*|*/dist/*) exit 0 ;; esac

# codegen inputs
case "$f" in
  *.proto|*.prisma|*openapi*.yaml|*openapi*.yml|*openapi*.json) touch "$STATE_DIR/needs-codegen" ;;
  *.sql) has_sqlc && touch "$STATE_DIR/needs-codegen" ;;
esac
[ "${BACKEND_FORMAT_ON_EDIT:-1}" = "1" ] || exit 0

BIN=node_modules/.bin
case "$f" in
  *.py)
    r="$(py_run)"
    if py_has ruff; then $r ruff format -q "$f"; $r ruff check -q --fix "$f"
    elif py_has black; then $r black -q "$f"; fi ;;
  *.go)
    if command -v goimports >/dev/null 2>&1; then goimports -w "$f"; else gofmt -w "$f"; fi ;;
  *.ts|*.tsx|*.js|*.mjs|*.cjs|*.json)
    if { [ -f biome.json ] || [ -f biome.jsonc ]; } && [ -x "$BIN/biome" ]; then "$BIN/biome" check --write "$f"
    else
      [ -x "$BIN/prettier" ] && "$BIN/prettier" --write --log-level silent "$f"
      case "$f" in *.json) ;; *) [ -x "$BIN/eslint" ] && "$BIN/eslint" --fix --no-warn-ignored "$f" ;; esac
    fi ;;
  *.kt|*.kts) command -v ktlint >/dev/null 2>&1 && ktlint -F "$f" ;;
  *.java) command -v google-java-format >/dev/null 2>&1 && google-java-format -i "$f" ;;
  *.rs) command -v rustfmt >/dev/null 2>&1 && rustfmt --edition 2021 "$f" ;;
esac >/dev/null 2>&1
exit 0
