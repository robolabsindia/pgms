# Getting started

## Prerequisites

| Tool | Version used | Notes |
|---|---|---|
| Python | 3.12 | Managed by [`uv`](https://docs.astral.sh/uv/) |
| Flutter | 3.50.1 (Dart 3.14) | `flutter doctor` should be green for Android/iOS |
| Android SDK | 36 | Only needed to build the APKs |

## 1. Backend

The quickest path — one command that syncs dependencies, migrates, seeds, and serves on
`0.0.0.0:8000` so both emulators and physical devices can reach it:

```bash
./scripts/start-backend.sh
```

| Flag | Effect |
|---|---|
| `--port <n>` | Serve on a different port (default `8000`) |
| `--host <addr>` | Bind address (default `0.0.0.0`) |
| `--reset` | Delete `pgms.db`, re-migrate, and re-seed demo data |
| `--no-reload` | Disable uvicorn auto-reload |

It prints the exact `flutter run --dart-define=...` command for a physical device, using
this machine's LAN IP.

Or run the steps by hand:

```bash
cd backend
uv sync --python 3.12          # creates .venv and installs dependencies
uv run python -m app.db.seed   # create the schema and load demo data (idempotent)
uv run uvicorn app.main:app --reload --port 8000
```

The API is now at `http://127.0.0.1:8000`, with interactive docs at
`http://127.0.0.1:8000/docs` and a health probe at `/health`.

Uploaded KYC documents and ticket photos are written to `backend/uploads/` and served
from `/uploads/...`.

### Configuration

Settings are read from the environment with a `PGMS_` prefix, or from `backend/.env`:

| Variable | Default | Purpose |
|---|---|---|
| `PGMS_DATABASE_URL` | `sqlite:///./pgms.db` | Any SQLAlchemy URL; Postgres works unchanged |
| `PGMS_SECRET_KEY` | `dev-secret-change-me-in-production` | JWT signing key — **change in production** |
| `PGMS_ACCESS_TOKEN_MINUTES` | `120` | Access token lifetime |
| `PGMS_REFRESH_TOKEN_DAYS` | `30` | Refresh token lifetime |
| `PGMS_UPLOAD_DIR` | `./uploads` | Local storage root |
| `PGMS_CORS_ORIGINS` | `["*"]` | JSON list of allowed origins |
| `PGMS_SEED_ON_STARTUP` | `false` | Seed automatically on boot |

### Tests

```bash
cd backend
uv run pytest
```

## 2. Flutter apps

Both apps depend on `packages/pgms_core` through a path dependency, so run `pub get`
from each app directory:

```bash
cd apps/admin_app  && flutter pub get
cd apps/tenant_app && flutter pub get
```

### Pointing the app at the API

`AppConfig.apiBaseUrl` defaults to `http://10.0.2.2:8000/api/v1` on Android (the
emulator's alias for the host machine) and `http://127.0.0.1:8000/api/v1` elsewhere.
Override it for a physical device or a deployed backend:

```bash
flutter run --dart-define=PGMS_API_BASE_URL=http://192.168.1.20:8000/api/v1
```

### Run

```bash
cd apps/admin_app  && flutter run    # owner console
cd apps/tenant_app && flutter run    # resident app
```

Sign in with any account from the table in [README.md](./README.md).

### Verify

```bash
cd apps/admin_app  && dart analyze && flutter test && flutter build apk --debug
cd apps/tenant_app && dart analyze && flutter test && flutter build apk --debug
```

`dart analyze` is preferred over `flutter analyze` here: it prints machine-readable
diagnostics and exits non-zero on errors.

## 3. Resetting the demo data

```bash
cd backend
rm -f pgms.db
uv run python -m app.db.seed
```

Deleting `pgms.db` also clears uploaded files' database references; remove
`backend/uploads/` too if you want a completely clean slate.
