# Architecture

## Shape

```mermaid
flowchart LR
    subgraph Flutter
        A[admin_app]
        T[tenant_app]
        C[pgms_core<br/>ApiClient · models · repos · theme · widgets]
        A --> C
        T --> C
    end
    C -->|HTTPS + JWT| API[FastAPI /api/v1]
    API --> S[services<br/>billing · analytics · payments · storage]
    S --> DB[(SQLAlchemy<br/>SQLite dev / Postgres prod)]
    S --> FS[[uploads/]]
```

Two apps, one shared package. `pgms_core` owns everything that is not screen-specific:
the dio client with its refresh interceptor, the DTOs, the typed repositories, the
Material 3 theme, the INR formatters, and the shared widgets (`SectionCard`, `KpiTile`,
`StatusChip`, `MoneyText`, `InitialsAvatar`, and the loading/error/empty states).

## Multi-tenancy

Every tenant-owned row carries `org_id`. Requests resolve the caller's org from the JWT
and every query filters on it, so one owner can never read another owner's data. The
`property_id` filter is an additional narrowing inside an org, never a substitute for it.

Tenant-role users are scoped further: `/me/*` endpoints derive the property and room from
the caller's active tenancy rather than trusting a client-supplied id.

`Room` and `Bed` are the two exceptions: neither carries `org_id`. Their ownership derives
from `property_id` → `Property.org_id`, so filters join through the property instead of
reading a column that does not exist.

## Access control

`app/models/access.py` holds the whole authorisation model:

- **Capability tokens** — `PERMISSIONS` is the closed set of ten strings
  (`tenants.manage`, `properties.manage`, `rent.manage`, `expenses.manage`,
  `maintenance.manage`, `visitors.manage`, `notices.manage`, `staff.manage`,
  `reports.view`, `settings.manage`).
- **Role bundles** — `DEFAULT_PERMISSIONS` maps a user role to its default set: `manager`
  gets everything except `staff.manage` and `settings.manage`, `staff` gets
  `maintenance.manage` + `visitors.manage`, `tenant` gets none. An `owner` implicitly
  holds every token.
- **Per-staff override** — a non-empty `StaffProfile.permissions` replaces the role
  default. An unknown token is a `400`, so a typo cannot silently widen access.
- **Property scope** — `allowed_properties()` returns `None` for "all", otherwise the set
  from `StaffPropertyAccess` grants plus the staff member's home property. `None` is
  meaningful: it is the same shape `WorkspaceBloc` expects for "all properties".
- **Sessions** — `RefreshSession` stores a hashed, uniquely-indexed `jti`. Refresh rotates:
  the presented token is revoked and a replay is a `401`. `POST /auth/logout` is
  idempotent, and `DELETE /auth/sessions` signs the caller out everywhere.
- **Audit trail** — `AuditMiddleware` records every mutation as an `ActivityLog` row with
  the raw HTTP verb, `entity_type` from the third path segment, `entity_id` from any real
  path parameter, the before/after JSON, the IP and the user agent.

Enforcement is currently wired in `staff.py` only; the other routers still role-check with
`require_admin` / `require_staff`. That is deliberate for v1 — the tokens, the catalogue
and the UI gating all exist, so widening enforcement is additive rather than a rewrite.

## Billing engine

`app/services/billing.py` holds the rules:

- **Generation** — one invoice per active tenancy per `YYYY-MM` period, pulling the
  tenancy's rent plus any utility readings for that period. Idempotent: re-running for
  the same period returns the existing invoices instead of duplicating them.
- **Fines** — each property defines `fine_grace_days`, `late_fee_flat`, and
  `late_fee_percent`. Applying fines adds a `fine` invoice line to overdue invoices that
  are past the grace window.
- **Status** — derived, never stored by hand: `issued` → `partial` → `paid`, with
  `overdue` when the due date has passed and a balance remains. `void` is terminal and
  blocked once a payment exists.

Payments are append-only rows; the invoice's `amount_paid` is recalculated from them, so
the ledger and the invoice can never disagree.

## Payments

`app/services/payments.py` defines a `PaymentGateway` interface with a `MockGateway`
implementation that returns a `MOCKPAY-XXXXXXXXXX` receipt. Swapping in Razorpay means
implementing the interface and changing one wiring line — no UI or schema change.

## Storage

`app/services/storage.py` defines a `StorageBackend` interface with a local-disk
implementation writing to `PGMS_UPLOAD_DIR` and serving from `/uploads`. KYC documents
and ticket photos both go through it, so an S3 backend drops in without touching routers.

## Flutter state

`flutter_bloc` throughout.

- **AuthBloc** — `unknown` → `unauthenticated` / `authenticated`, with `busy` and `error`
  for the login form. On a successful login or register it persists the returned token
  pair to the `TokenStore` before emitting `authenticated`, so every later request carries
  an `Authorization` header. It registers `ApiClient.onSessionExpired` so a failed token
  refresh drops the app back to the login screen.
- **WorkspaceBloc** (admin) — the property list plus the selected property. `selectedId`
  of `null` means "all properties", and `scopeId` feeds every list screen.
- **ResidentBloc** (tenant) — loads tenancy, invoices, tickets, notices, and payments in
  one `Future.wait` and exposes derived getters (`outstanding`, `nextDue`, `payable`,
  `openTickets`, `latestNotice`) so screens never recompute business rules.

Screens are plain `StatefulWidget`s that read repositories from a `ServicesScope`
`InheritedWidget`, which makes them trivially testable with a fake `HttpClientAdapter`.

## Testing

- **Backend** — `pytest` with an in-memory SQLite database per test: 176 tests across
  auth, properties/buildings, tenants and the admission lifecycle, billing, rent and
  deposits, expenses and maintenance, visitors, notifications, staff and access, and the
  reporting suite.
- **Flutter** — bloc tests drive real blocs against a `FakeAdapter` that returns canned
  JSON keyed by `"METHOD /path"`; widget tests pump the real screens against the same
  fake. No network, no mocking framework.

## Deliberate omissions

Geofenced attendance and the AI chatbot are out of scope for v1. The schema already has
the hooks they need: `StaffAttendance` for geofenced check-ins and `Notice`/`Ticket` for a
chatbot's knowledge base.

There is no Alembic: `Base.metadata.create_all()` creates new tables but never new
columns, so any schema change needs `./scripts/start-backend.sh --reset`.

Receipts are JSON, not PDFs. `GET /payments/{id}/receipt` returns the data the app renders
in a sheet; generating a PDF would need a rendering dependency and a storage round-trip
that v1 does not justify.
