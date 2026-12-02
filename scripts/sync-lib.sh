#!/usr/bin/env bash
# Copy shared/gate-lib.sh + shared/diff-coverage.py into every stack plugin (plugins can't share files at runtime).
# Run after editing shared/gate-lib.sh; the test suite fails if copies drift.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
for p in core android flutter nextjs backend; do
  mkdir -p "$root/plugins/$p/hooks/lib"
  cp "$root/shared/gate-lib.sh" "$root/plugins/$p/hooks/lib/gate-lib.sh"
  cp "$root/shared/diff-coverage.py" "$root/plugins/$p/hooks/lib/diff-coverage.py"
  echo "synced -> plugins/$p/hooks/lib/ (gate-lib.sh, diff-coverage.py)"
done
