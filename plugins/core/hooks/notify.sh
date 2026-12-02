#!/usr/bin/env bash
# Desktop notifications. Disable per project with GATE_NOTIFY=0 in .claude/gates.conf
# (or export GATE_NOTIFY=0 in your shell for everything).
#   notification -> Claude needs input / permission
#   stop         -> Claude finished. If a stack quality gate is running, stay quiet:
#                   the gate sends its own "finished" notification when it passes.
HOOK_INPUT="$(cat)"
PROJECT="${CLAUDE_PROJECT_DIR:-$PWD}"
GATE_NOTIFY="${GATE_NOTIFY:-1}"
. "$(dirname "$0")/lib/gate-lib.sh"
gate_load_conf "$PROJECT/.claude/gates.conf"     # read as data, never executed
[ "$GATE_NOTIFY" = "1" ] || exit 0

send() {
  local title="Claude Code - $(basename "$PROJECT")"
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Claude Code" ${2:+-u "$2"} "$title" "$1" >/dev/null 2>&1
  elif command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"$1\" with title \"$title\"" >/dev/null 2>&1
  fi
}

case "$1" in
  notification)
    msg="$(printf '%s' "$HOOK_INPUT" | jq -r '.message // empty' 2>/dev/null)"
    send "${msg:-Claude needs your input}" critical ;;
  stop)
    # Don't notify while Claude is being kept working by a gate.
    [ "$(printf '%s' "$HOOK_INPUT" | jq -r '.stop_hook_active // false' 2>/dev/null)" = "true" ] && exit 0
    sleep 3   # give stack gates time to start and claim the lock
    [ -f "$PROJECT/.claude/.gate-state/gate-running" ] && exit 0
    send "Finished" ;;
esac
exit 0
