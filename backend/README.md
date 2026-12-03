# PGMS API

FastAPI backend for the PG (Paying Guest) management platform. Serves both the admin
dashboard and the tenant app.

## Quick start

```bash
cd backend
uv sync
uv run python -m app.db.seed          # create schema + demo data
uv run uvicorn app.main:app --reload  # http://127.0.0.1:8000/docs
```

Demo logins (after seeding):

| Role    | Email               | Password   |
| ------- | ------------------- | ---------- |
| Owner   | owner@pgms.dev      | owner123   |
| Manager | manager@pgms.dev    | manager123 |
| Staff   | cook@pgms.dev       | staff123   |
| Tenant  | aarav@example.com   | tenant123  |

## Tests

```bash
uv run pytest
```

## Configuration

All settings are environment variables prefixed with `PGMS_` (see `.env.example`).

| Variable                  | Default                  | Notes                                        |
| ------------------------- | ------------------------ | -------------------------------------------- |
| `PGMS_SECRET_KEY`         | `change-me-in-production`| JWT signing key — override in production     |
| `PGMS_DATABASE_URL`       | `sqlite:///./pgms.db`    | Any SQLAlchemy URL (Postgres works as-is)    |
| `PGMS_UPLOAD_DIR`         | `./uploads`              | Local file storage root                      |
| `PGMS_CORS_ORIGINS`       | `["*"]`                  | JSON list                                    |
| `PGMS_SEED_ON_STARTUP`    | `false`                  | Seed demo data when the DB is empty          |

## Architecture

```
app/
  core/       config, security (bcrypt + JWT), error helpers
  db/         declarative base, session factory, demo seed
  models/     SQLAlchemy 2.0 models (org, billing, ops)
  schemas/    Pydantic v2 request/response models
  services/   billing engine, analytics, storage, payment gateway
  api/v1/     routers: auth, properties, tenants, billing, finance,
              operations, dashboard
```

### Multi-tenancy

Every tenant-owned row carries `org_id`. Routers resolve the caller's org through
`scoped_org_id(user)` and filter on it, so one owner can never read another owner's
data. Tenant-role users are additionally restricted to rows where `tenant_id` matches
their own user id.

### Billing engine

`services/billing.py` owns the money path:

- `generate_invoices` — one non-void invoice per (tenancy, period); pulls unbilled
  utility readings for the period and marks them billed.
- `apply_fines` — after `fine_grace_days`, adds a flat + percentage late fee once.
- `record_payment` — rejects overpayment and void invoices, then re-derives status.
- Status is always derived from `amount_paid` vs `total` (`issued` → `partial` →
  `paid`, or `overdue` once past the due date).

### Swappable seams

- `services/payments.py` — `PaymentGateway` protocol with `MockGateway` today;
  drop in Razorpay/Stripe without touching routers.
- `services/storage.py` — `StorageBackend` protocol with `LocalStorage` today;
  swap for S3/GCS later.

## API surface

| Area       | Endpoints                                                                 |
| ---------- | ------------------------------------------------------------------------- |
| Auth       | `POST /auth/register`, `/auth/login`, `/auth/refresh`, `GET /auth/me`      |
| Properties | `GET/POST /properties`, `GET/PATCH/DELETE /properties/{id}`, rooms, beds   |
| Tenants    | `GET/POST /tenants`, `GET/PATCH /tenants/{id}`, documents, tenancies       |
| Billing    | invoices list/get/generate/void, `apply-fines`, payments, `checkout`       |
| Finance    | expenses, utility readings, assets                                        |
| Operations | tickets (+comments, photo), notices, staff, attendance                    |
| Dashboard  | `GET /dashboard?property_id=`                                             |
| Tenant app | `GET /me/tenancy`, `/me/invoices`, `/me/payments`, `/me/tickets`           |

Interactive docs: `/docs`.
# pgms
