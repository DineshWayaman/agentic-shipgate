#!/usr/bin/env bash
# Shared helpers for the project-context hooks (sourced after gate-lib.sh + gate_init).
#   CONTEXT_LOG=1                       turn the context log on/off (gates.conf)
#   CONTEXT_FILE=project_context.md     file name, relative to the project root
#   .claude/context-off                 per-project switch file (off)
CONTEXT_FILE="${CONTEXT_FILE:-project_context.md}"

context_enabled() {
  [ "${CONTEXT_LOG:-1}" = "1" ] && [ ! -f "$PROJECT/.claude/context-off" ] && gate_is_git
}

# Fingerprint of the project's work state, ignoring the context file itself and .claude/.
context_fingerprint() {
  local ex=(":(exclude)$CONTEXT_FILE" ":(exclude).claude")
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
