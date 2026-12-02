#!/usr/bin/env bash
# SessionStart: give Claude a SMALL summary from project_context.md (only "Current state",
# capped at CONTEXT_MAX_CHARS, plus the 3 newest log titles), and set the change baseline.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/context-lib.sh"
context_enabled || exit 0
context_mark_logged

if [ -f "$CONTEXT_FILE" ]; then
  state="$(awk '/^## Current state/{f=1} /^## Log/{exit} f' "$CONTEXT_FILE")"
  [ -z "$state" ] && state="$(awk '/^## Log/{exit} {print}' "$CONTEXT_FILE")"
  if [ "${#state}" -gt "$CONTEXT_MAX_CHARS" ]; then
    state="${state:0:$CONTEXT_MAX_CHARS}
… (cut to $CONTEXT_MAX_CHARS characters: read $CONTEXT_FILE for the rest)"
  fi
  recent="$(awk '/^## Log/{f=1;next} f && /^### /{sub(/^### /,"- "); print}' "$CONTEXT_FILE" | head -n 3)"
  n="$(context_entries)"
  msg="Project memory ($CONTEXT_FILE):
$state
Newest log entries:
${recent:-(none yet)}
Search $CONTEXT_FILE (core:context skill) for past decisions before changing an area."
  [ "$n" -gt "$CONTEXT_MAX_ENTRIES" ] && msg="$msg
The log has $n entries: tidy it (core:context skill, 'tidy') when convenient."
else
  msg="No $CONTEXT_FILE yet. After you change files, create it (format: core:context skill)."
fi
jq -cn --arg c "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
