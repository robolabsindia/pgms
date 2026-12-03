#!/usr/bin/env bash
#
# Start the PGMS backend for testing the Flutter apps on iOS and Android.
#
#   ./scripts/start-backend.sh              # bind 0.0.0.0:8000 (emulators + LAN devices)
#   ./scripts/start-backend.sh --port 9000  # custom port
#   ./scripts/start-backend.sh --reset      # wipe pgms.db and re-seed demo data
#   ./scripts/start-backend.sh --no-reload  # disable auto-reload
#
# The apps already default to the right host per platform:
#   iOS simulator / desktop / web -> http://127.0.0.1:8000/api/v1
#   Android emulator              -> http://10.0.2.2:8000/api/v1
# A physical phone needs this machine's LAN IP:
#   flutter run --dart-define=PGMS_API_BASE_URL=http://<LAN-IP>:8000/api/v1

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND="$ROOT/backend"

HOST="0.0.0.0"
PORT="8000"
RELOAD="--reload"
RESET="false"

while [ $# -gt 0 ]; do
  case "$1" in
    --port)      PORT="${2:?--port needs a value}"; shift 2 ;;
    --host)      HOST="${2:?--host needs a value}"; shift 2 ;;
    --reset)     RESET="true"; shift ;;
    --no-reload) RELOAD=""; shift ;;
    -h|--help)   sed -n '2,14p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)           echo "Unknown option: $1 (try --help)" >&2; exit 2 ;;
  esac
done

cd "$BACKEND"

command -v uv >/dev/null 2>&1 || {
  echo "error: 'uv' not found. Install it: https://docs.astral.sh/uv/" >&2
  exit 1
}

echo "==> Syncing dependencies"
uv sync --quiet

if [ "$RESET" = "true" ]; then
  echo "==> Resetting database"
  rm -f pgms.db
fi

# `Base.metadata.create_all()` in `app/main.py` is the single source of truth for the
# schema. The two checked-in Alembic revisions predate Phases 1-8 and would create an
# outdated `properties` table that `create_all` then refuses to alter.
echo "==> Creating schema and seeding demo data (no-op if already seeded)"
uv run python -m app.db.seed

if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "error: port $PORT is already in use. Stop that process or pass --port <other>." >&2
  exit 1
fi

LAN_IP="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true)"

echo
echo "==> PGMS API"
echo "    local      http://127.0.0.1:$PORT"
echo "    docs       http://127.0.0.1:$PORT/docs"
echo "    health     http://127.0.0.1:$PORT/health"
echo "    Android    http://10.0.2.2:$PORT/api/v1   (emulator default)"
if [ -n "$LAN_IP" ]; then
  echo "    LAN        http://$LAN_IP:$PORT/api/v1   (physical devices)"
  echo
  echo "    flutter run --dart-define=PGMS_API_BASE_URL=http://$LAN_IP:$PORT/api/v1"
fi
echo
echo "    Logins: owner@pgms.dev / owner123   aarav@example.com / tenant123"
echo "    Press Ctrl+C to stop."
echo

exec uv run uvicorn app.main:app --host "$HOST" --port "$PORT" $RELOAD
