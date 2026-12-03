#!/usr/bin/env bash
#
# Run static analysis and test suites across the PGMS monorepo.
#
#   ./scripts/check.sh            # run all backend + Flutter checks
#   ./scripts/check.sh --backend  # run backend pytest suite only
#   ./scripts/check.sh --flutter  # run Dart/Flutter analyze & tests only

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUN_BACKEND=true
RUN_FLUTTER=true

while [ $# -gt 0 ]; do
  case "$1" in
    --backend) RUN_FLUTTER=false; shift ;;
    --flutter) RUN_BACKEND=false; shift ;;
    -h|--help) sed -n '2,8p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
done

if [ "$RUN_BACKEND" = true ]; then
  echo "==> [1/4] backend: uv run pytest"
  command -v uv >/dev/null 2>&1 || { echo "error: 'uv' not found" >&2; exit 1; }
  (cd "$ROOT/backend" && uv run pytest)
fi

if [ "$RUN_FLUTTER" = true ]; then
  command -v dart >/dev/null 2>&1 || { echo "error: 'dart' not found" >&2; exit 1; }
  command -v flutter >/dev/null 2>&1 || { echo "error: 'flutter' not found" >&2; exit 1; }

  echo "==> [2/4] pgms_core: dart analyze && flutter test"
  (cd "$ROOT/packages/pgms_core" && dart analyze && flutter test)

  echo "==> [3/4] admin_app: flutter analyze && flutter test"
  (cd "$ROOT/apps/admin_app" && flutter analyze && flutter test)

  echo "==> [4/4] tenant_app: flutter analyze && flutter test"
  (cd "$ROOT/apps/tenant_app" && flutter analyze && flutter test)
fi

echo "==> All requested checks passed."
