#!/usr/bin/env bash
# Shared Flutter detection. Sets FL (flutter cmd) and DART (dart cmd), honoring FVM.
is_flutter_project() { grep -qs 'sdk: *flutter' pubspec.yaml; }
if { [ -f .fvmrc ] || [ -d .fvm ]; } && command -v fvm >/dev/null 2>&1; then
  FL="fvm flutter"; DART="fvm dart"
else
  FL="flutter"; DART="dart"
fi
FL="${FLUTTER_CMD:-$FL}"; DART="${DART_CMD:-$DART}"
