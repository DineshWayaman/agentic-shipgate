#!/usr/bin/env bash
# PostToolUse: format + autofix the edited file; flag Prisma codegen. Never blocks.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
grep -qs '"next"' package.json || exit 0
BIN=node_modules/.bin

f="$(gate_json .tool_input.file_path)"
[ -f "$f" ] || exit 0
case "$f" in */node_modules/*|*/.next/*) exit 0 ;; esac
case "$f" in *.prisma) touch "$STATE_DIR/needs-codegen"; exit 0 ;; esac
[ "${NEXT_FORMAT_ON_EDIT:-1}" = "1" ] || exit 0

case "$f" in
  *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs|*.css|*.scss|*.json|*.md|*.mdx)
    if { [ -f biome.json ] || [ -f biome.jsonc ]; } && [ -x "$BIN/biome" ]; then
      "$BIN/biome" check --write "$f" >/dev/null 2>&1
    else
      [ -x "$BIN/prettier" ] && "$BIN/prettier" --write --log-level silent "$f" >/dev/null 2>&1
      case "$f" in
        *.ts|*.tsx|*.js|*.jsx|*.mjs|*.cjs)
          [ -x "$BIN/eslint" ] && "$BIN/eslint" --fix --no-warn-ignored "$f" >/dev/null 2>&1 ;;
      esac
    fi ;;
esac
exit 0
