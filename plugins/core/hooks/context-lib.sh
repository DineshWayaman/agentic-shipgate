#!/usr/bin/env bash
# Shared helpers for the project-context hooks (sourced after gate-lib.sh + gate_init).
#   CONTEXT_LOG=1                       turn the context log on/off (gates.conf)
#   CONTEXT_FILE=project_context.md     file name, relative to the project root
#   CONTEXT_MAX_CHARS=1500              max characters of "Current state" loaded at session start
#   CONTEXT_MAX_ENTRIES=30              log entries before Claude is asked to tidy/archive
#   .claude/context-off                 per-project switch file (off)
CONTEXT_FILE="${CONTEXT_FILE:-project_context.md}"
case "$CONTEXT_FILE" in /*|*..*|"") CONTEXT_FILE="project_context.md" ;; esac   # stay inside the project
CONTEXT_MAX_CHARS="${CONTEXT_MAX_CHARS:-1500}"
CONTEXT_MAX_ENTRIES="${CONTEXT_MAX_ENTRIES:-30}"

context_enabled() {
  [ "${CONTEXT_LOG:-1}" = "1" ] && [ ! -f "$PROJECT/.claude/context-off" ] && gate_is_git
}

# Fingerprint of the project's work state, ignoring the context file itself and .claude/.
context_fingerprint() {
  local ex=(":(exclude)$CONTEXT_FILE" ":(exclude).claude" ":(exclude)docs/context-archive.md"
            ":(exclude,glob)**/coverage/**" ":(exclude,glob)**/coverage.xml" ":(exclude,glob)**/coverage.out" ":(exclude,glob)**/lcov.info" ":(exclude,glob)**/.coverage")
  { git rev-parse -q --verify HEAD 2>/dev/null
    git diff "$(gate_base)" -- . "${ex[@]}"
    git ls-files --others --exclude-standard -z -- . "${ex[@]}" | xargs -0 -r sha256sum
  } 2>/dev/null | sha256sum | cut -d' ' -f1
}

context_file_hash() { sha256sum "$CONTEXT_FILE" 2>/dev/null | cut -d' ' -f1; }

# Record "everything up to now is logged".
context_mark_logged() {
  context_fingerprint > "$STATE_DIR/context.fp"
  context_file_hash > "$STATE_DIR/context.file"
}

# Number of entries under "## Log".
context_entries() { awk '/^## Log/{f=1;next} f && /^### /{n++} END{print n+0}' "$CONTEXT_FILE" 2>/dev/null; }

# Lines that look like secrets: prints "line: masked text". Exit 0 if any found.
context_secret_lines() {
  grep -niE \
    -e 'AKIA[0-9A-Z]{16}' \
    -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' \
    -e '(ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{30,}' -e 'github_pat_[A-Za-z0-9_]{30,}' \
    -e '\bsk-[A-Za-z0-9_-]{32,}' \
    -e 'xox[abprs]-[A-Za-z0-9-]{10,}' \
    -e 'AIza[0-9A-Za-z_-]{35}' \
    -e '(postgres|postgresql|mysql|mongodb(\+srv)?|redis|amqp)://[^:/ ]+:[^@ ]+@' \
    -e '(password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret)[A-Za-z_]{0,12}[[:space:]]*=[[:space:]]*[^[:space:]<]{8,}' \
    -e '(password|passwd|secret|api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret)[^:=]{0,12}[:=][[:space:]]*["'"'"'`][^"'"'"'`[:space:]<]{8,}["'"'"'`]' \
    "$CONTEXT_FILE" 2>/dev/null \
  | cut -d: -f1 | sed 's/^/  line /'
}
