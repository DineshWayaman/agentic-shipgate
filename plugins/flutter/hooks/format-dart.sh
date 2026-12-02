#!/usr/bin/env bash
# PostToolUse: dart format the edited file; flag codegen when annotated sources change. Never blocks.
. "$(dirname "$0")/lib/gate-lib.sh"
gate_init
. "$(dirname "$0")/flutter-env.sh"
is_flutter_project || exit 0

f="$(gate_json .tool_input.file_path)"
case "$f" in
  *.g.dart|*.freezed.dart|*.gr.dart|*.config.dart|*.mocks.dart) exit 0 ;;
  *.dart) ;;
  *) exit 0 ;;
esac
[ -f "$f" ] || exit 0

[ "${FLUTTER_FORMAT_ON_EDIT:-1}" = "1" ] && $DART format "$f" >/dev/null 2>&1
if grep -Eqs "@freezed|@Freezed|@JsonSerializable|@riverpod|@Riverpod|@injectable|@HiveType|@RoutePage|^part '.*\.(g|freezed)\.dart';" "$f"; then
  touch "$STATE_DIR/needs-codegen"
fi
exit 0
