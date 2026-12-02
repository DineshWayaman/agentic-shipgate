#!/usr/bin/env bash
# Stop: if project files changed since the last logged point and project_context.md was not
# updated, ask Claude (exit 2) to add a short log entry. Asks only ONCE per change set: if Claude
# still doesn't log (e.g. the user said not to), it may stop and the user gets a short note.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/context-lib.sh"
context_enabled || exit 0

# no baseline yet (e.g. plugin installed mid-session): start tracking from now
[ -f "$STATE_DIR/context.fp" ] || { context_mark_logged; exit 0; }

[ "$(context_fingerprint)" = "$(cat "$STATE_DIR/context.fp")" ] && exit 0      # nothing new
if [ -f "$CONTEXT_FILE" ] && [ "$(context_file_hash)" != "$(cat "$STATE_DIR/context.file" 2>/dev/null)" ]; then
  context_mark_logged                                                           # Claude logged it
  exit 0
fi

FP="$(context_fingerprint)"
if [ "$(cat "$STATE_DIR/context.asked" 2>/dev/null)" = "$FP" ]; then
  gate_exit_message "📝 This work was not logged in $CONTEXT_FILE. Ask Claude to log it if you want it in the project memory."
fi
printf '%s\n' "$FP" > "$STATE_DIR/context.asked"
changed="$(gate_changed_files . ":(exclude)$CONTEXT_FILE" ":(exclude).claude" | head -n 15)"
{
  if [ -f "$CONTEXT_FILE" ]; then
    echo "📝 Before finishing, update $CONTEXT_FILE (project memory):"
    echo "- Add a new entry at the TOP of '## Log' for the work you just did."
    echo "- Update '## Current state' if anything there is now different."
  else
    echo "📝 Before finishing, create $CONTEXT_FILE (project memory) and log the work you just did."
  fi
  echo "Use the core:context skill for the exact format. Keep it short: what, why, files, decisions, next."
  echo "This file is the project's memory (bookkeeping for the agentic-shipgate plugin). Updating it is expected even"
  echo "when the user limited which code files to change. Skip it only if the user explicitly said not to touch it."
  echo "Never write secrets, keys or personal data in it."
  [ -n "$changed" ] && { echo "Files changed since the last entry:"; printf '%s\n' "$changed" | sed 's/^/  - /'; }
} >&2
exit 2
