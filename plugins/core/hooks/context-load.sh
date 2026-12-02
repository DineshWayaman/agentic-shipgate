#!/usr/bin/env bash
# SessionStart: give Claude the project's current state from project_context.md,
# and set the baseline so changes made outside Claude are not blamed on this session.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/context-lib.sh"
context_enabled || exit 0
context_mark_logged

if [ -f "$CONTEXT_FILE" ]; then
  # Everything above "## Log" (title + Current state), capped, plus the newest log entry headings.
  state="$(awk '/^## Log/{exit} {print}' "$CONTEXT_FILE" | head -n 60)"
  recent="$(awk '/^## Log/{f=1;next} f && /^### /{print}' "$CONTEXT_FILE" | head -n 5)"
  msg="Project memory from $CONTEXT_FILE (kept by the agentic-shipgate core plugin):

$state

Most recent log entries:
${recent:-(none yet)}

Read $CONTEXT_FILE (or use the core:context skill) when you need past decisions, reasons, or history before changing something."
else
  msg="This project has no $CONTEXT_FILE yet. After you change files, you will be asked to create it (format: core:context skill)."
fi
jq -cn --arg c "$msg" '{hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $c}}'
