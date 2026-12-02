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
  # Claude logged it. The file is meant to be committed, so it must never hold secrets.
  if found="$(context_secret_lines)" && [ -n "$found" ]; then
    gate_retry_guard context-secrets
    { echo "🔒 $CONTEXT_FILE looks like it contains a secret (key, token, password or connection string)."
      echo "This file is shared and committed. Remove the value or replace it with a placeholder like <API_KEY>, then finish again:"
      printf '%s\n' "$found"; } >&2
    exit 2
  fi
  # Keep the memory small: ask (once per file version) to tidy when the log gets long.
  if [ "$(context_entries)" -gt "$CONTEXT_MAX_ENTRIES" ] && [ "$(cat "$STATE_DIR/context.tidy" 2>/dev/null)" != "$(context_file_hash)" ]; then
    context_file_hash > "$STATE_DIR/context.tidy"
    { echo "🧹 $CONTEXT_FILE has $(context_entries) log entries (limit $CONTEXT_MAX_ENTRIES). Tidy it now with the core:context skill:"
      echo "move the oldest entries into docs/context-archive.md (not loaded into sessions) and keep one"
      echo "'### Earlier history (summary)' entry with the decisions that still matter."; } >&2
    exit 2
  fi
  context_mark_logged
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
