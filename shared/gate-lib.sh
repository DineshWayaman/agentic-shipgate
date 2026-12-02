#!/usr/bin/env bash
# shellcheck shell=bash
# ---------------------------------------------------------------------------
# gate-lib.sh: shared helpers for the quality-gate hooks.
#
# SOURCE OF TRUTH: shared/gate-lib.sh in the marketplace repo.
# scripts/sync-lib.sh copies it into every plugin's hooks/lib/.
# Do not edit the copies.
#
# Hook contract (Claude Code):
#   exit 0               -> allow (stdout may carry JSON such as {"systemMessage": "..."})
#   exit 2 + stderr      -> block; stderr is fed back to Claude so it keeps working
#
# Per-project files (all optional):
#   .claude/gates.conf     KEY=value settings (read as data, NEVER executed; see gate_load_conf)
#   .claude/gates-off      kill switch: all gates skipped
#   .claude/e2e-gate-on    turn ON the slow device / browser / integration gate
#   .claude/.gate-state/   hook state (self-gitignored)
# ---------------------------------------------------------------------------

GATE_EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904

# Print a JSON systemMessage (shown to the user) and allow Claude to stop.
gate_exit_message() {
  if command -v jq >/dev/null 2>&1; then
    jq -cn --arg m "$1" '{systemMessage: $m}'
  else
    printf '{"systemMessage":"%s"}\n' "$(printf '%s' "$1" | tr -d '"\\')"
  fi
  exit 0
}

# Read hook input, cd to the project, load per-project config.
gate_init() {
  HOOK_INPUT="$(cat)"
  PROJECT="${CLAUDE_PROJECT_DIR:-$(pwd)}"
  cd "$PROJECT" 2>/dev/null || exit 0
  [ -f "$PROJECT/.claude/gates-off" ] && exit 0
  if ! command -v jq >/dev/null 2>&1; then
    gate_exit_message "Quality gates skipped: 'jq' is not installed (sudo dnf install jq / brew install jq)."
  fi
  STATE_DIR="$PROJECT/.claude/.gate-state"
  if [ ! -d "$STATE_DIR" ]; then
    mkdir -p "$STATE_DIR" 2>/dev/null || exit 0
    printf '*\n' > "$STATE_DIR/.gitignore"
  fi
  GATE_MAX_RETRIES="${GATE_MAX_RETRIES:-3}"
  GATE_MAX_LINES="${GATE_MAX_LINES:-40}"
  GATE_NOTIFY="${GATE_NOTIFY:-1}"
  gate_load_conf "$PROJECT/.claude/gates.conf"
  return 0
}

# Read .claude/gates.conf as DATA. The file is never sourced or executed, so a cloned repo's
# config cannot run code when a session starts, a file is edited or a notification fires.
# Accepted lines: KEY=value, KEY="value", KEY='value', optional "export ", "# comments".
# Only these prefixes are accepted: GATE_ ANDROID_ FLUTTER_ DART_ NEXT_ BACKEND_ CONTEXT_
# (Some values ARE commands, e.g. BACKEND_UNIT_CMD: those run only at the test step, which
#  runs the project's own test code anyway.)
gate_load_conf() {
  local f="$1" line key val
  [ -f "$f" ] || return 0
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%$'\r'}"
    [[ "$line" =~ ^[[:space:]]*(export[[:space:]]+)?((GATE|ANDROID|FLUTTER|DART|NEXT|BACKEND|CONTEXT)_[A-Z0-9_]*)=(.*)$ ]] || continue
    key="${BASH_REMATCH[2]}"; val="${BASH_REMATCH[4]}"
    if [[ "$val" =~ ^\"(.*)\"[[:space:]]*(#.*)?$ ]]; then val="${BASH_REMATCH[1]}"
    elif [[ "$val" =~ ^\'(.*)\'[[:space:]]*(#.*)?$ ]]; then val="${BASH_REMATCH[1]}"
    else val="${val%%#*}"; val="${val%"${val##*[![:space:]]}"}"
    fi
    printf -v "$key" '%s' "$val"
  done < "$f"
}

# Read a field from the hook input JSON, e.g. gate_json .tool_input.file_path
gate_json() { printf '%s' "$HOOK_INPUT" | jq -r "$1 // empty" 2>/dev/null; }

gate_is_git() { git rev-parse --is-inside-work-tree >/dev/null 2>&1; }
gate_base() { git rev-parse --verify -q HEAD >/dev/null 2>&1 && echo HEAD || echo "$GATE_EMPTY_TREE"; }

# True if any file matching the pathspecs differs from HEAD (incl. untracked).
gate_has_changes() {
  [ -n "$(git diff --relative --name-only "$(gate_base)" -- "$@" 2>/dev/null)" ] && return 0
  [ -n "$(git ls-files --others --exclude-standard -- "$@" 2>/dev/null)" ]
}

# Existing changed files matching the pathspecs, one per line.
gate_changed_files() {
  { git diff --relative --name-only "$(gate_base)" -- "$@"; git ls-files --others --exclude-standard -- "$@"; } 2>/dev/null \
    | sort -u | while IFS= read -r f; do [ -f "$f" ] && printf '%s\n' "$f"; done
}

# Hash of the current change set, used to skip gates that already passed on it.
gate_hash() {
  { git diff "$(gate_base)" -- "$@"
    git ls-files --others --exclude-standard -z -- "$@" | xargs -0 -r sha256sum
  } 2>/dev/null | sha256sum | cut -d' ' -f1
}

gate_already_passed() { [ "$(cat "$STATE_DIR/$1.pass" 2>/dev/null)" = "$2" ]; }
gate_mark_passed() { printf '%s\n' "$2" > "$STATE_DIR/$1.pass"; }

# Call once, right before running gates that can block.
# Caps the number of consecutive forced "keep fixing" rounds.
gate_retry_guard() {
  local f="$STATE_DIR/$1.retries" n
  if [ "$(gate_json .stop_hook_active)" = "true" ]; then
    n=$(( $(cat "$f" 2>/dev/null || echo 0) + 1 ))
    if [ "$n" -gt "$GATE_MAX_RETRIES" ]; then
      rm -f "$f"
      gate_notify "Gate still failing - needs your attention"
      gate_exit_message "⚠ $1 quality gate still failing after $GATE_MAX_RETRIES fix attempts. Claude was allowed to stop; review the failures yourself."
    fi
    printf '%s\n' "$n" > "$f"
  else
    rm -f "$f"
  fi
}

# Mark that a gate is running (core's notifier waits for this) and clean up on exit.
gate_begin_work() {
  touch "$STATE_DIR/gate-running"
  trap 'rm -f "$STATE_DIR/gate-running"' EXIT
}

# Run a shell command string; output is captured in GATE_OUT. Returns its exit code.
gate_run() {
  local rc
  GATE_OUT="$(bash -c "$1" 2>&1)"; rc=$?
  # progress reporters redraw lines with \r and colour codes: normalise to plain lines
  GATE_OUT="$(printf '%s\n' "$GATE_OUT" | tr '\r' '\n' | sed -E 's/\x1b\[[0-9;]*[A-Za-z]//g' | grep -v '^[[:space:]]*$' | uniq)"
  return $rc
}

# Block Claude: print a trimmed failure report to stderr and exit 2.
#   $1 title   $2 optional grep -E regex selecting the interesting lines
#   GATE_EXTRA (optional) is appended (e.g. logcat / container logs)
gate_fail() {
  {
    echo "❌ QUALITY GATE FAILED: $1"
    echo "Fix the root cause, then finish again. Do NOT delete, skip or weaken tests/lint rules to make this pass."
    echo "----"
    if [ "$(printf '%s\n' "$GATE_OUT" | wc -l)" -le "$GATE_MAX_LINES" ]; then
      printf '%s\n' "$GATE_OUT"                       # short output: show all of it
    elif [ -n "${2:-}" ] && printf '%s\n' "$GATE_OUT" | grep -Eq "$2"; then
      printf '%s\n' "$GATE_OUT" | grep -E -A4 "$2" | head -n "$GATE_MAX_LINES"
    else
      printf '%s\n' "$GATE_OUT" | tail -n "$GATE_MAX_LINES"
    fi
    if [ -n "${GATE_EXTRA:-}" ]; then
      echo "----"
      printf '%s\n' "$GATE_EXTRA"
    fi
  } >&2
  exit 2
}

# Desktop notification (Linux notify-send / macOS osascript). Never fails.
gate_notify() {
  [ "${GATE_NOTIFY:-1}" = "1" ] || return 0
  local title="Claude Code - $(basename "${PROJECT:-$PWD}")"
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Claude Code" "$title" "$1" >/dev/null 2>&1 || true
  elif command -v osascript >/dev/null 2>&1; then
    osascript -e "display notification \"$1\" with title \"$title\"" >/dev/null 2>&1 || true
  fi
  return 0
}

# True if the Makefile has the given target.
gate_make_has() { [ -f Makefile ] && grep -Eq "^$1:" Makefile; }

# Shell-quote a list of args into one string (for building command strings).
gate_quote() { local out="" a; for a in "$@"; do out+=" $(printf '%q' "$a")"; done; printf '%s' "$out"; }

# True if ANY of the glob patterns matches an existing path (unlike `ls a* b*`,
# which fails as soon as one pattern has no match).
gate_has_glob() { local g; for g in "$@"; do compgen -G "$g" >/dev/null && return 0; done; return 1; }
