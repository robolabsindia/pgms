# Backend architecture review

A module-by-module description of the PGMS FastAPI backend, plus a review of where the
implementation diverges from its own rules. It is the deep companion to
[architecture.md](./architecture.md), which covers the whole product at a higher level.

- **Code reviewed:** `backend/app` (10,425 lines), `backend/tests`, `alembic/`, `pyproject.toml`, `uv.lock`
- **Size:** 36 tables, 14 routers, 171 route handlers, 14 service modules, 176 test functions
- **Method:** static read of every module, cross-checked against `docs/*.md`; `uv lock --check`
  executed. No load testing or query profiling was performed — performance notes are
  structural (N+1 shapes, in-memory aggregation), not measured.
- **Convention:** `file:line` references point at `backend/` unless stated otherwise.
  Findings carry a severity: **S1** correctness/money, **S2** design or contract break,
  **S3** polish.

## Contents

1. [System context](#1-system-context)
2. [Runtime and request lifecycle](#2-runtime-and-request-lifecycle)
3. [Layering and module map](#3-layering-and-module-map)
4. [Configuration](#4-configuration)
5. [Data model](#5-data-model)
6. [Authentication and sessions](#6-authentication-and-sessions)
7. [Authorization](#7-authorization)
8. [Domain modules](#8-domain-modules)
9. [Cross-cutting concerns](#9-cross-cutting-concerns)
10. [Test architecture](#10-test-architecture)
11. [Review findings](#11-review-findings)
12. [Remediation roadmap](#12-remediation-roadmap)
13. [Documentation drift register](#13-documentation-drift-register)
14. [Appendix A — endpoint inventory](#appendix-a--endpoint-inventory)
15. [Appendix B — service function index](#appendix-b--service-function-index)
16. [Appendix C — glossary](#appendix-c--glossary)

---

## 1. System context

Two Flutter clients talk to one stateless API. All business state is in the relational
database; files live on local disk and are served back as static URLs.

```mermaid
flowchart LR
    subgraph clients [Flutter clients]
        A[admin_app<br/>owner · manager · staff]
        T[tenant_app<br/>tenant]
    end
    A -->|HTTPS + Bearer JWT| API
    T -->|HTTPS + Bearer JWT| API
    subgraph backend [backend/ — FastAPI]
        API["app/api/v1<br/>14 routers · 171 routes"]
        DEPS["app/api/deps.py<br/>current user · role guards · org scope"]
        SVC["app/services<br/>billing · rent · lifecycle · access<br/>notifications · reminders · finance<br/>reporting · analytics · documents"]
        MOD["app/models<br/>36 SQLAlchemy 2.0 tables"]
        API --> DEPS --> SVC --> MOD
    end
    MOD --> DB[(SQLite dev<br/>Postgres prod)]
    SVC --> FS[[uploads/<br/>KYC · photos · bills]]
    API -->|GET /uploads/*| FS
```

The backend is deliberately synchronous: no queue, no scheduler, no websocket. Everything
that would be a cron job elsewhere (invoice generation, fine application, reminder runs)
is an explicit HTTP POST triggered by the admin client.

## 2. Runtime and request lifecycle

### 2.1 Startup (`app/main.py`)

| Step | Code | Effect |
|---|---|---|
| Lifespan | `main.py:21-28` | `Base.metadata.create_all(bind=engine)` — creates any missing table |
| Optional seed | `main.py:24-27` | `seed_if_empty()` only when `PGMS_SEED_ON_STARTUP=true` |
| App | `main.py:31` | Title from `settings.app_name`, version pinned `0.1.0` |
| CORS | `main.py:33-39` | `allow_origins=settings.cors_origins`, credentials on, all methods/headers |
| Audit | `main.py:40` | `AuditMiddleware` — added last, so Starlette makes it the **outermost** wrapper |
| Routers | `main.py:42` | `api_router` mounted at `settings.api_v1_prefix` (`/api/v1`) |
| Static | `main.py:44-46` | `uploads/` created if missing and mounted at `/uploads` with no auth |
| Health | `main.py:49-51` | `GET /health` outside `/api/v1` |

`create_all` is the schema's single source of truth: `app/db/seed.py:main()` runs it, then
seeds. Alembic is no longer part of the boot path — `backend/alembic/versions` still holds two
revisions that predate the current models, and running them creates *outdated* tables that
`create_all` then skips (it does not alter existing tables), which surfaced as
`table properties has no column named property_type`. Do not run `alembic upgrade head` until
those revisions are regenerated. See finding **S2-6**.

### 2.2 Per-request path

1. **Audit middleware** (`core/audit_middleware.py:24-37`) calls the app, then — for
   `POST/PUT/PATCH/DELETE` only, status `< 400`, path not in `SKIP_PREFIXES` — opens its own
   `SessionLocal` and writes one `activity_logs` row.
2. **CORS** applies response headers.
3. **Router** resolves dependencies: `DbSession` (`api/deps.py:14` → `db/session.py:17-22`)
   and `CurrentUser` (`api/deps.py:23-41`), which parses the bearer token, decodes it with
   `type="access"`, and re-loads the `User` row — so role and `org_id` come from the
   database, never from the token.
4. **Handler** resolves scope (`scoped_org_id`), reads and writes through the session.
5. **Commit** happens in the router or, on the money path, inside the service
   (`services/billing.py:129,191,230,246`) — inconsistent ownership, finding **S3-5**.
6. **Response** is a Pydantic model (`ORMModel` sets `from_attributes=True`,
   `schemas:9-10`) validated against the declared `response_model`.

### 2.3 Error handling

`core/errors.py` defines `AppError(HTTPException)` plus `not_found()`, `forbidden()` and
`conflict()`. Handlers raise these, so the body is always `{"detail": "..."}` with the
status carried by the exception. There is **no** global exception handler, no error-code
taxonomy, and no request id in responses — clients distinguish failures by status plus
message string only.

Auth failures are raised inside `get_current_user` (`deps.py:17-38`): missing header → 401
`Missing bearer token`; expired → 401 `Token expired`; wrong `type` claim or bad signature
→ 401 `Invalid token`; unknown or deactivated user → 401 `User not found or inactive`.

## 3. Layering and module map

The intended direction is `api → services → models → db`, with `core` as a leaf. It mostly
holds, with three deviations.

| Layer | Path | Owns | Notes |
|---|---|---|---|
| Bootstrap | `app/main.py` | App wiring, middleware, static mount | — |
| Config | `app/core/config.py` | 14 `PGMS_*` settings | `lru_cache` singleton |
| Crypto | `app/core/security.py` | bcrypt hashing, JWT encode/decode | no access-token revocation |
| Errors | `app/core/errors.py` | `AppError` + factories | — |
| Audit | `core/audit_middleware.py`, `services/audit.py` | Append-only `activity_logs` | best-effort, swallows failures |
| DB | `app/db/base.py`, `session.py`, `seed.py` | Declarative base, session factory, demo data | `autoflush=False` |
| Models | `app/models/*` (7 modules) | 36 tables | `common.py` holds mixins |
| Schemas | `app/schemas/__init__.py` | Every request/response model | one 1,340-line module |
| Services | `app/services/*` (14 modules) | Rules that outlive one endpoint | some commit, some don't |
| API | `app/api/deps.py`, `app/api/v1/*` | Transport, guards, serialization | some rules live here too |

**Deviations from the layering**

- **Rules in routers.** The visitor state machine (`api/v1/visitors.py`), meal headcount
  assembly (`operations.py:408-501`), room/bed code uniquing (`properties.py:68-104`) and
  the duplicate tenancy/ admission creation (`tenants.py:232-291` vs
  `admissions.py:161-254`) are business logic in the transport layer. Only `billing`,
  `rent`, `lifecycle`, `notifications`, `reminders`, `finance`, `reporting`, `analytics`,
  `access`, `documents` and `audit` have a service home.
- **Commits in services.** `billing.generate_invoices`, `apply_fines`, `record_payment` and
  `refresh_overdue` call `db.commit()` themselves, so a router cannot compose them into a
  larger transaction.
- **Schemas in one file.** ~90 models in a single 1,340-line module; every router imports
  the same namespace, so changing one DTO re-imports everything.

```mermaid
flowchart TD
    subgraph api [api/v1]
        AUTH[auth] --- PROP[properties] --- TEN[tenants] --- ADM[admissions]
        BIL[billing] --- RENT[rent] --- FIN[finance] --- OPS[operations]
        STF[staff] --- VIS[visitors] --- NOT[notifications] --- DOC[documents]
        DASH[dashboard] --- REP[reports]
    end
    subgraph svc [services]
        S1[billing] --- S2[rent] --- S3[lifecycle]
        S4[access] --- S5[notifications] --- S6[reminders]
        S7[finance] --- S8[reporting] --- S9[analytics]
        S10[documents] --- S11[storage] --- S12[payments]
        S13[audit] --- S14[upi]
    end
    api --> svc --> models[(models)]
```

## 4. Configuration

`app/core/config.py` is a `pydantic-settings` model reading `.env` and the environment with
the `PGMS_` prefix, cached by `get_settings()` (`config.py:28-30`). The cache means settings
are frozen for the process lifetime — test suites must set environment variables **before**
importing `app` (which `tests/conftest.py:13-20` does).

| Setting | Default | Purpose | In `.env.example`? |
|---|---|---|---|
| `app_name` | `PGMS API` | FastAPI title and `/health` payload | no |
| `api_v1_prefix` | `/api/v1` | Mount point for every router | no |
| `secret_key` | `dev-secret-change-me-in-production` | HS256 signing key | yes (`PGMS_SECRET_KEY`) |
| `algorithm` | `HS256` | JWT algorithm | no |
| `access_token_minutes` | `120` | Access token TTL | yes |
| `refresh_token_days` | `30` | Refresh token TTL | yes |
| `database_url` | `sqlite:///./pgms.db` | Any SQLAlchemy URL | yes |
| `upload_dir` | `./uploads` | Local storage root | yes |
| `cors_origins` | `["*"]` | JSON list | yes |
| `seed_on_startup` | `false` | Seed demo data when the DB is empty | yes |
| `audit_enabled` | `true` | Master switch for `activity_logs` | no |
| `upi_vpa` | `sunrisestays@upi` | Payee VPA on generated QR codes | no |
| `upi_payee_name` | `Sunrise Stays PG` | Payee name on QR codes | no |
| `reminder_lookahead_days` | `7` | Default window for “rent due soon” | no |

Seven of the fourteen are undocumented in `.env.example` and `docs/getting-started.md`.
`reminder_lookahead_days` is additionally **not read** by `services/reminders.py`, which
takes its own `lookahead_days` argument defaulting to `7` (`reminders.py:82-87`) — so the
setting is inert, finding **S3-9**.

`db/session.py:12-14` builds the engine eagerly at import time, adding
`check_same_thread=False` for SQLite and using `sessionmaker(autoflush=False,
expire_on_commit=False)`. Consequences:

- **No autoflush.** A pending in-memory change is invisible to a later `SELECT` in the same
  transaction. This is the root cause of finding **S1-1**.
- **`expire_on_commit=False`.** Objects stay usable after commit, which is why routers can
  `db.refresh(...)` selectively and services can return ORM instances.
- **Engine at import.** `PGMS_DATABASE_URL` must be set before any `app.*` import; there is
  no runtime reconfiguration or connection-pool tuning.

## 5. Data model

### 5.1 Conventions

| Convention | Implementation | Notes |
|---|---|---|
| Primary keys | `String(32)`, `default=new_id()` = `uuid4().hex` (`db/base.py:9-10`) | not UUID-typed; opaque to clients |
| Timestamps | `DateTime`, `default=utcnow` where `utcnow()` is **naive UTC** (`db/base.py:13-15`) | SQLite/Postgres comparable; `datetime.now()` in one place breaks it (**S2-8**) |
| Soft delete | `SoftDeleteMixin`: `is_active`, `deactivated_at`, `deactivate()`, `reactivate()` (`models/common.py:16-28`) | used by `Building`, `Room`, `Bed`, `RentRule` |
| Bookkeeping | `TimestampMixin`: `created_at`, `updated_at` (`models/common.py:10-14`) | not universal — most tables define `created_at` inline only |
| Org ownership | `org_id` FK on almost every table, indexed | four exceptions below |
| Structured data | `JSON` columns for `Property.amenities`, `Property.rules`, `StaffProfile.permissions`, `TenancyEvent.payload`, `ActivityLog.before/after` | no schema validation at rest |
| Enumerations | `String` + comment, validated in Pydantic `Literal`s | no DB `CHECK` constraints |

**Tables without `org_id`** — ownership is inherited and must be resolved by join. This is
documented in `services/reporting.py:7-8` and is the single easiest way to introduce a
cross-org leak:

| Table | Inherits org through |
|---|---|
| `rooms` | `rooms.property_id → properties.org_id` |
| `beds` | `beds.room_id → rooms.property_id → properties.org_id` |
| `invoice_lines` | `invoice_lines.invoice_id → invoices.org_id` |
| `ticket_comments` | `ticket_comments.ticket_id → tickets.org_id` |

Every other table carries `org_id` directly, and nearly every query filters on it.

Comparison helpers live in `api/deps.py`: `scoped_org_id(user)` returns `user.org_id` or
raises 403 `User is not attached to an organization` (`deps.py:69-72`). `User.org_id` is
nullable, so an org-less account exists as a shape even though nothing creates one.

### 5.2 Table inventory (36)

| Module | Tables | `org_id`? | Key relationships |
|---|---|---|---|
| `models/org.py` | `organizations` | — (it *is* the org) | root of everything |
| | `properties` | yes | → `organizations`; owns rooms, buildings |
| | `buildings` | yes | → `properties`; optional parent of rooms |
| | `rooms` | **no** | → `properties`, `buildings`; owns beds |
| | `beds` | **no** | → `rooms`; the unit tenancy points at |
| | `users` | yes (nullable) | one row per owner/manager/staff/tenant |
| | `tenant_profiles` | yes | 1:1 with a tenant `users` row; KYC + status |
| | `tenancies` | yes | → `properties`, `beds`, `users`; the contract |
| `models/billing.py` | `invoices` | yes | → `tenancies`; period `YYYY-MM`, derived status |
| | `invoice_lines` | **no** | → `invoices`; rent/utility/fine/discount/other |
| | `payments` | yes | → `invoices`; append-only receipts |
| | `expenses` | yes | → `properties`; recurring schedule, optional bill doc |
| | `utility_readings` | yes | → `properties`, optional `rooms`; `billed` flag |
| | `assets` | yes | → `properties`, optional `rooms` |
| `models/rent.py` | `rent_rules` | yes | property/room/bed scope with effective window |
| | `rent_agreements` | yes | 1 per tenancy; wins over every rule |
| | `deposit_ledger` | yes | collected/refunded/deducted entries |
| | `payment_reminders` | yes | one row per (invoice, day, channel) |
| `models/lifecycle.py` | `admissions` | yes | → `tenancies`; `ADM-YYYYMM-####` |
| | `tenancy_transfers` | yes | from/to bed, rent before/after |
| | `tenancy_events` | yes | append-only timeline; JSON payload |
| `models/ops.py` | `tickets` | yes | → `properties`, optional `rooms`; cost rollup |
| | `maintenance_activities` | yes | → `tickets`; adds/subtracts ticket cost |
| | `ticket_comments` | **no** | → `tickets` |
| | `notices` | yes | audience + lifetime; fan-out source |
| | `staff_profiles` | yes | → `users` (1:1), `properties`; permissions JSON |
| | `staff_attendance` | yes | one row per (staff, day) — enforced in app only |
| | `meal_plans` | yes | unique per (property, day, meal_type) |
| | `meal_responses` | yes | unique per (meal, tenant) |
| | `visitors` | yes | → `properties`, optional `users` (host) |
| | `visitor_logs` | yes | immutable trail per visitor |
| `models/access.py` | `refresh_sessions` | yes (nullable) | SHA-256 of refresh token, revocable |
| | `staff_property_access` | yes | extra property grants per staff profile |
| `models/notifications.py` | `notifications` | yes | one inbox row per user per event |
| `models/system.py` | `documents` | yes | registry: `(owner_type, owner_id, kind)` |
| | `activity_logs` | yes (nullable) | audit rows: action, entity, before/after JSON |

Only **two** unique constraints exist in the schema: `uq_meal_plan_slot` and
`uq_meal_response_tenant` (`models/ops.py:139,164`). Everything else that “must be unique”
— room code, bed code, building code, attendance per staff/day, staff property grant — is
enforced by a `SELECT` before insert in the router, which is racy under concurrency
(finding **S3-7**). `users.email`, `tenant_profiles.user_id`, `staff_profiles.user_id`,
`refresh_sessions.token_hash` and a few indexes carry `unique=True` at the column level.

### 5.3 Status vocabularies

Every status is a free `String` column with the allowed values written as a comment and,
sometimes, mirrored as a Pydantic `Literal`. The three sources disagree in places.

| Entity | Column | Values in code | Validated by |
|---|---|---|---|
| `Property` | `status` | `active`, `inactive` | `PropertyStatus` Literal (`schemas:55`) |
| `Property` | `property_type` | `boys`, `girls`, `co_living` | `PropertyType` Literal |
| `Room` | `status` / `occupancy_type` | `active`/`inactive`; `single`/`double`/`triple`/`shared`/`dormitory` | `RoomUpdate` Literal for status; `OccupancyType` |
| `Bed` | `status` | `vacant`, `occupied`, `reserved`, `maintenance` | `BedStatus` Literal |
| `Tenancy` | `status` | `active`, `notice`, `ended`, `cancelled` — comment in `org.py:159` says only `active | ended` | **none** |
| `TenantProfile` | `status` | `active`, `inactive`, `moved_out` | none |
| `Invoice` | `status` | `issued`, `partial`, `paid`, `overdue`, `void` | derived in `billing._sync_status` |
| `Payment` | `method` | `mock`, `upi`, `card`, `bank`, `cash` | `Literal` on create (`cash` only for manual) |
| `Expense` | `recurrence` | `weekly`, `monthly`, `yearly` | `Literal`; `RECURRENCES` set in `finance.py:13` |
| `RentRule` | `scope` | `property`, `room`, `bed` | `Literal` |
| `DepositLedger` | `kind` | `collected`, `refunded`, `deducted` | `Literal` |
| `Admission` | `status` | `active`, `completed`, `cancelled` | none |
| `TenancyEvent` | `kind` | `admitted`, `checked_in`, `transferred`, `notice_given`, `checked_out`, `rent_changed` | none |
| `Ticket` | `status` / `priority` | `open`/`in_progress`/`resolved`/`closed`; `low`/`normal`/`high`/`urgent` | `Literal` on update |
| `MaintenanceActivity` | `action` | `visit`, `repair`, `part`, `inspection`, `note` (free string) | none |
| `Notice` | `audience` / `kind` | `all`/`property`/`room`/`tenant`; `general`/`rent`/`maintenance`/`rules`/`event`/`emergency` | `Literal` |
| `StaffAttendance` | `status` | `present`, `absent`, `leave` | `Literal` |
| `MealPlan` | `meal_type` | `breakfast`, `lunch`, `dinner` | `MealType` Literal |
| `MealResponse` | `status` | `joining`, `skipping` | `RsvpStatus` Literal |
| `Visitor` | `status` | `expected`, `checked_in`, `checked_out`, `denied`, `cancelled` | none |
| `Notification` | `kind` / `channel` | 10 kinds (`models/notifications.py:11-22`); `in_app`/`email`/`push` | `NotificationKind` Literal |
| `Document` | `owner_type` | `tenant`, `tenancy`, `payment`, `expense`, `ticket`, `admission`, `property`, `staff`, `visitor` | `OWNER_TYPES` set (`services/documents.py:12-22`) |

## 6. Authentication and sessions

### 6.1 Flows

| Endpoint | Behaviour |
|---|---|
| `POST /auth/register` | Creates an `Organization` and an `owner` `User` in one transaction, mints a token pair, records the refresh session (`auth.py:46-69`). 409 on duplicate email. |
| `POST /auth/login` | Verifies bcrypt hash, rejects inactive accounts with 403, mints a pair (`auth.py:72-82`). |
| `POST /auth/refresh` | Decodes the refresh token, looks up a **non-revoked** `refresh_sessions` row by SHA-256 hash, mints a new pair and rotates the stored hash (`auth.py:85-106`, `services/access.py:116-130`). |
| `POST /auth/logout` | Revokes the session row for that refresh token; unknown tokens are a no-op so it is idempotent (`auth.py:109-115`). |
| `GET /auth/sessions` | Lists the caller's sessions with `ip`, `user_agent`, timestamps, `is_active`. |
| `DELETE /auth/sessions/{id}` | Revokes one of the caller's sessions (404 if it belongs to someone else). |
| `DELETE /auth/sessions` | Revokes every live session for the caller. |
| `GET /auth/permissions` | Returns `{role, permissions[], all_properties, property_ids[]}`. |
| `GET /auth/me` | The current `UserOut`. |

### 6.2 Token shape

| Claim | Access token | Refresh token |
|---|---|---|
| `sub` | user id | user id |
| `role` | user role | — |
| `org_id` | org id or `null` | — |
| `type` | `"access"` | `"refresh"` |
| `iat`, `exp` | now / +120 min | now / +30 days |
| `jti` | — | `uuid4().hex` (`security.py:40-47`) |

Issued with `jwt.encode(..., algorithm=HS256)` (`security.py:26-29`). `decode_token` enforces
the `type` claim, so a refresh token cannot be used as a bearer credential and vice versa
(`security.py:50-54`).

`jti` exists so two refresh tokens minted in the same second stay distinct and each maps to
its own revocable session row (`security.py:41-43`).

### 6.3 Session storage and limits

`refresh_sessions` stores only `sha256(token)` — a database leak cannot replay tokens
(`services/access.py:23-25`). Rotation reuses the row rather than inserting a new one
(`access.py:126-130`), so a user's session list stays stable across refreshes.

Three deliberate limitations worth knowing:

- **Access tokens cannot be revoked.** Revoking a session only blocks future refreshes; an
  already-issued access token stays valid for up to `access_token_minutes` (120 by default).
  A stolen access token therefore has a two-hour window even after “revoke all”.
- **No reuse detection.** Rotating the hash means the previous refresh token stops working,
  but a replayed old token returns 401 `Session has been revoked` rather than invalidating
  the whole session family.
- **No rate limiting or lockout** on `/auth/login` or `/auth/refresh` anywhere in the stack.

## 7. Authorization

Authorization is three independent layers. Only the first two are enforced everywhere.

### 7.1 Layer 1 — role guards (`api/deps.py`)

| Guard | Allows | Used by |
|---|---|---|
| `CurrentUser` | any authenticated user | self-service and tenant endpoints |
| `StaffUser` | `owner`, `manager`, `staff` | admin listings and most reads |
| `AdminUser` | `owner`, `manager` | every mutating admin endpoint |
| `require_roles(*roles)` | explicit list | defined but unused |

### 7.2 Layer 2 — organization scope

`scoped_org_id(user)` (`deps.py:69-72`) is the org boundary and is applied in essentially
every query — listings filter `X.org_id == scoped_org_id(user)`, and single-record fetches
compare `record.org_id` before returning, returning 404 rather than 403 so ids do not leak.
This layer is the real multi-tenancy guarantee and it is consistently implemented.

Tenant-role users are additionally constrained to rows they own:

| Surface | Constraint |
|---|---|
| `/me/tenancy`, `/me/invoices`, `/me/payments`, `/me/tickets`, `/me/notifications`, `/me/visitors`, `/meals` | filtered by `tenant_id == user.id` or the caller's active tenancy |
| `POST /tickets` | property and room are **derived** from the caller's tenancy, never trusted from the body (`operations.py:87-101`) |
| `GET /tickets/{id}`, comments, photo | 404 unless `ticket.raised_by == user.id` |
| `POST /payments/checkout` | 404 unless `invoice.tenant_id == user.id` (`billing.py:113-116`) |
| `PUT /meals/{id}/rsvp` | 403 for non-tenants; 404 if the meal is not at the caller's property |

### 7.3 Layer 3 — property scope and permissions (declared, not enforced)

`services/access.py` implements a full property-level RBAC: `allowed_properties()` (owner →
`None` = all; staff → home property plus `staff_property_access` grants; manager → all),
`can_access_property()`, `check_property()` and `require_permission()`.

| Capability | Where called | Enforced? |
|---|---|---|
| `allowed_properties` | `GET /permissions` (`auth.py:146`), `GET /staff/permissions` (`staff.py:86`) | only to render UI hints |
| `can_access_property` / `check_property` | **nowhere** | ✗ |
| `require_permission("staff.manage")` | staff create/update/deactivate/purge/access (`staff.py:123,167,202,215,240,278`) | ✓ |
| `require_permission` for the other nine tokens | **nowhere** | ✗ |

So a `staff` user with only `maintenance.manage` can still create invoices, record payments,
edit expenses, publish notices and read every report in the organization, and a staff member
granted one property can read every property. Findings **S2-3** and **S2-4**.

The ten permission tokens are defined in `models/access.py:11-22` with defaults per role in
`DEFAULT_PERMISSIONS` (`access.py:24-37`); `permissions` JSON on `StaffProfile` overrides the
default when non-empty (`services/access.py:34-46`). `GET /permissions/catalogue` returns
the key/label pairs from `staff.py:43-54`.

Roles are fixed: `owner`, `manager`, `staff`, `tenant` (`access.py:39`). There is no
platform-admin role and no cross-org operator.

## 8. Domain modules

Each subsection states the surface, the invariant the code is trying to protect, and where
that invariant actually lives.

### 8.1 Property hierarchy and the bed state machine

`Organization → Property → (Building?) → Room → Bed`, with `Tenancy` pointing at a bed.
Buildings are optional: `Room.building_id` is nullable, and the availability report groups
null-building rooms under “Unassigned” (`reporting.py:137,158`).

| Concern | Implementation |
|---|---|
| Room code | `code` defaults to `number`; duplicates get `-2`, `-3`, … via `_unique_room_code` (`properties.py:98-104`) |
| Bed code | defaults to `{room.code}-{label}`; duplicate **within the request** → 409 (`properties.py:496-504`), duplicate in the room → 409 (`properties.py:620-621`) |
| Building code | 409 if already used in the property (`properties.py:322-323,355-358`) |
| Creation | `POST /properties/{id}/rooms` accepts nested `beds[]` and appends them to the relationship (`properties.py:484-505`) |
| Soft delete | `POST /rooms/{id}/deactivate` sets `is_active=False` **and** `status="inactive"`; reactivate reverses both (`properties.py:553-590`) |
| Hard delete | 409 when the room/property still has occupied beds (`properties.py:278-284,597-598`); a building with rooms refuses deletion (`properties.py:415-417`) |

Bed status is the single source of truth for occupancy. `Bed.status` moves like this:

```
                 reserve                release
      vacant ───────────────► reserved ──────────► vacant
        │  ▲                    │
        │  └────────────────────┘ (release also clears maintenance)
        │        maintenance
        │
        └──► occupied   (only via admission/tenancy, never via PATCH)
```

`PATCH /beds/{id}` will accept `occupied` in the payload, so the “only via tenancy” rule is
enforced by convention, not validation — a hand-set `occupied` bed with no tenancy shows as
occupied in every KPI and is skipped by `available-beds`, which also checks live tenancies
(`admissions.py:40-46,103`).

`GET /properties/{id}/availability` returns three levels of roll-up — property totals, per
room, per building — each a `BedAvailabilityOut{total, vacant, occupied, reserved,
maintenance}` (`properties.py:763-816`). It filters `Room.is_active` and `Bed.is_active`,
unlike the occupancy report (**S2-9**).

### 8.2 Admissions, transfers and the tenancy lifecycle

There are **two** ways to put a tenant on a bed, and they do not do the same thing:

| Path | Writes | Side effects |
|---|---|---|
| `POST /tenancies` (`tenants.py:232-291`) | `Tenancy` + `Admission` + `admitted` event | bed → `occupied`; ignores `TenancyCreate.check_in_now` and never sets `checked_in_at` |
| `POST /admissions` (`admissions.py:161-254`) | same three rows with `admission_number`, `deposit_paid`, `expected_move_out_date` | bed → `occupied`; resets `TenantProfile.status` to `active`; sends an `admission` notification; also ignores the check-in flag (`AdmissionCreate` has no such field) |

Both compute rent the same way when `rent_amount` is omitted: `lifecycle.resolve_rent` →
`Bed.rent_override` else `Room.base_rent` (`services/lifecycle.py:41-46`). That is a
**different** resolver from `rent.resolve_rent`, which honours agreements and `RentRule`
rows — so an admission can disagree with what the first invoice charges.

Lifecycle operations, all on `POST`:

| Operation | Endpoint | Effect |
|---|---|---|
| Check in | `/tenancies/{id}/check-in` | sets `checked_in_at`, emits `checked_in`; 409 if already checked in |
| Give notice | `/tenancies/{id}/notice` | status → `notice`, `expected_move_out_date`, `notice_given_on`, emits `notice_given` |
| Transfer | `/tenancies/{id}/transfer` | new `TenancyTransfer`; old bed → `vacant`, target → `occupied`; tenancy rent/bed/property updated; `transferred` (+ `rent_changed`) events |
| Check out | `/tenancies/{id}/check-out` | status → `ended`, `checked_out_at`, `end_date`, `exit_reason/notes`; bed → `vacant`; admission → `completed` + `actual_move_out_date`; profile → `moved_out`; `deposit_refund` copied to the admission |
| End (legacy) | `/tenancies/{id}/end` | status → `ended`, `end_date`, reason; bed → `vacant`; admission → `completed`; profile → `moved_out`. **No** `checked_out_at`, **no** `exit_notes`, **no** `actual_move_out_date` |
| Cancel admission | `/admissions/{id}/cancel` | admission → `cancelled`, tenancy → `cancelled`, bed freed |

`Tenancy.status` therefore has four live values (`active`, `notice`, `ended`, `cancelled`)
even though the model comment documents two. `notice` is treated as live by `/me/tenancy`,
invoices, reminders and notice audiences, but **not** by ticket creation or meal RSVP
(**S2-10**).

Two invariants are checked before every allocation:

- bed free — `Bed.status != "occupied"` **and** bed id not in `_occupied_bed_ids`
  (`admissions.py:170,318`);
- tenant free — no existing `active`/`notice` tenancy (`admissions.py:172-175`).

Neither is a database constraint, so two concurrent admissions can both pass.

`GET /tenancies/{id}/events` reads the append-only `tenancy_events` timeline written by
`lifecycle.emit` with a per-event JSON payload (`services/lifecycle.py:11-30`).

### 8.3 Rent resolution

`services/rent.py` resolves what a tenancy should be charged for a given date. First match
wins:

1. `RentAgreement` in force for the tenancy (`rent.py:69-76`)
2. `RentRule` with `scope="bed"` matching the bed
3. `RentRule` with `scope="room"` matching the room
4. `RentRule` with `scope="property"` matching the property (no room/bed qualifier)
5. `Bed.rent_override`
6. `Room.base_rent`
7. `Tenancy.rent_amount`

Rules honour `is_active`, `effective_from <= on`, and `effective_to >= on` (or null), and are
ordered newest-first so the latest effective rule wins (`rent.py:29-56`). The resolved source
string (`agreement`, `rule:bed`, `rule:room`, `rule:property`, `bed_override`, `room_base`,
`tenancy`) is written into `Invoice.notes` as `Rent source: <source>` (`billing.py:79,93`).

`due_day_for` prefers the agreement's `due_day`, else `Property.rent_due_day`
(`rent.py:98-108`). `generate_invoices` clamps the day to 28 so every month has one
(`billing.py:82`).

Deposits are a separate ledger, not a tenancy field: `Tenancy.deposit_amount` holds the
*agreed* figure while `DepositLedger` rows record every movement.

### 8.4 Billing, payments, fines and receipts

`services/billing.py` owns the money path. All four entry points commit themselves.

**Generation** (`billing.generate_invoices`, `billing.py:47-132`)

| Step | Detail |
|---|---|
| Candidate tenancies | `status in ("active", "notice")`, matching property, `start_date <= last day of period` |
| Idempotency | skip when a non-`void` invoice already exists for `(tenancy, period)` — the run returns `(created, skipped, invoices)` |
| Rent line | `rent.resolve_rent` at the first day of the period; source recorded in `notes` |
| Due date | explicit `due_day` → agreement → property default, clamped to 28 |
| Utilities | unbilled `UtilityReading` rows in the period; room-scoped readings only attach to a tenancy whose bed is in that room; `units × rate_per_unit`; each used reading is marked `billed` |
| Totals | `_recalculate` sums lines: subtotal excludes `fine`/`discount`, `total = subtotal + fines − discounts` |

The utility loop is the location of **S1-1**: because the session has `autoflush=False`, the
`billed = True` flag is not visible to the next iteration's `SELECT`, so a reading can be
charged more than once in a single run.

**Status** (`_sync_status`, `billing.py:147-159`) — never set by hand:

```
paid >= total - 0.01   → paid
paid > 0               → partial
due_date < today       → overdue
otherwise              → issued
void                   → terminal, never recomputed
```

Because status is *stored*, it only refreshes when something calls `_sync_status`:
generation, payment, or a fine. `refresh_overdue` exists to sweep the org
(`billing.py:236-247`) but **no route calls it**, so an invoice can sit at `issued` after its
due date and never appear in `?status=overdue` queries (finding **S2-5**).

**Fines** (`billing.apply_fines`, `billing.py:162-192`)

- only invoices in `issued`/`partial`/`overdue`;
- skips while `due_date + fine_grace_days >= today`;
- applies **once**: any existing `fine` line disqualifies the invoice;
- amount = `late_fee_flat + subtotal × late_fee_percent / 100`, skipped when `<= 0`;
- appends a `fine` line and recalculates.

**Payments** (`billing.record_payment`, `billing.py:195-233`)

| Guard | Result |
|---|---|
| unknown invoice or wrong org | 404 `Invoice` |
| invoice `void` | 409 `Cannot pay a void invoice` |
| `amount <= 0` | 400 `Payment amount must be positive` |
| `amount_paid + amount > total + 0.01` | 409 `Payment exceeds the outstanding balance` |

On success it creates an append-only `Payment`, stamps `receipt_number`
(`RCPT-YYYYMM-####`, per org per month — `rent.next_receipt_number`, `rent.py:184-197`),
increments `invoice.amount_paid` and re-derives status. `paid_at` is `datetime.now()` —
naive **local** time, unlike every other timestamp (**S2-8**).

`POST /payments/checkout` adds a `gateway.charge()` call in front of the same function and
returns `{payment, invoice, receipt_number}`; the reference becomes both the gateway receipt
and `Payment.reference` (`billing.py:108-133`).

**Voiding** is blocked once `amount_paid > 0` (`billing.py:75-76`), so the ledger and the
invoice can never disagree about money that was actually collected.

Receipts are rendered from data, not stored: `rent.receipt_payload` assembles payment,
tenant, property, invoice period and lines (`rent.py:200-225`), and
`rent.ensure_receipt` back-fills a number for payments that predate the feature.

### 8.5 Deposits

A ledger, not a field. `DepositLedger` rows have `kind ∈ {collected, refunded, deducted}`;
`rent.deposit_summary` derives `collected`, `refunded`, `deducted` and
`balance = collected − refunded − deducted` (`rent.py:140-153`).

| Endpoint | Rule |
|---|---|
| `GET /tenancies/{id}/deposit` | summary + ordered entries |
| `POST /tenancies/{id}/deposit` | `refunded`/`deducted` may not exceed the current balance by more than ₹0.01 (409); `collected` also increments `Tenancy.deposit_amount` |
| `POST /tenancies/{id}/deposit/refund` | amount defaults to the whole balance; 409 when nothing is left or the amount exceeds it |
| `GET /deposits` | flat ledger, optionally narrowed by property via a subquery on tenancies |

`deposit_summary` is recomputed from rows on every read, so the ledger is authoritative and
`Tenancy.deposit_amount` is a convenience mirror. `CheckOutRequest.deposit_refund` writes to
the **admission**, not the ledger (`admissions.py:474-475`) — so a refund recorded at
check-out does not reduce the deposit balance. That is finding **S2-11**.

### 8.6 Reminders

Two tables cooperate: `payment_reminders` (the log) and `notifications` (the inbox mirror).

| Function | Behaviour |
|---|---|
| `already_reminded(invoice, day, channel)` | the idempotency key is exactly that triple (`reminders.py:26-34`) |
| `send(...)` | refuses a duplicate, writes the reminder, increments `Invoice.reminder_count`, and calls `notifications.notify` with `rent_due` or `rent_overdue` (`reminders.py:36-80`) |
| `run(org, channel, lookahead)` | every unpaid invoice due within the window gets one reminder; then `remind_move_outs` (`reminders.py:82-107`) |
| `remind_move_outs(org, days=30)` | one `move_out` notification per tenancy per day while `expected_move_out_date` is within 30 days (`reminders.py:110-143`) |

Message text is generated from the invoice and property (`reminders.py:12-24`), e.g.
`Rent for Sunrise Stays PG for 2026-01 is overdue. Outstanding ₹12,000 was due on 05 Jan 2026.`
Channels are declared (`in_app`, `sms`, `email`, `whatsapp`) but only `in_app` has any
delivery — the others just record the row, which is honest but worth knowing.

Nothing calls `reminders.run` on a schedule: the admin must `POST /reminders/run`.

### 8.7 Notices and notifications

Two related surfaces: **notices** are the property board; **notifications** are per-person
inbox rows.

**Audience resolution** (`notifications.resolve_audience`, `notifications.py:38-62`)

| `audience` | `audience_id` | Resolves to |
|---|---|---|
| `tenant` | user id | that user, but only if they have an `active`/`notice` tenancy in the org |
| `room` | room id | every tenant with an `active`/`notice` tenancy on a bed in that room |
| `all` / `property` | ignored (forced `null`) | every `active`/`notice` tenancy at the property |

**Publishing** (`operations.py:334-357`) creates the notice, frees `audience_id` for the
property-wide audiences, validates that room/tenant notices carry an id, and — when
`notify` is true (the default) — fans the notice into every resolved inbox with
`kind="notice"` and `related_type="notice"`.

**Scheduling is broken.** `publish_at` is only checked by the explicit
`POST /notices/{id}/publish` (`operations.py:390-391`). `POST /notices` fans out immediately
even when `publish_at` is in the future, and `visible_notices` — the tenant read path — never
filters on `publish_at` at all (`notifications.py:217-243`). `Notice.is_live` exists
(`models/ops.py:99-101`) but is **never called**. The seeded demo data even creates a notice
with `publish_at = now + 12 days` (`db/seed.py:866`) that residents can read today. That is
finding **S2-2**.

**Inbox** (`services/notifications.py`)

`notify()` de-duplicates the recipient list, writes one row per user, and returns the rows
uncommitted so the caller decides the transaction (`notifications.py:68-100`). Reading is
scoped to `user_id` only:

| Endpoint | Behaviour |
|---|---|
| `GET /me/notifications` | newest first; `unread`, `kind`, `limit` (≤200) |
| `GET /me/notifications/unread-count` | `{unread}` for the badge |
| `POST /me/notifications/{id}/read` | 404 for someone else's row; idempotent |
| `POST /me/notifications/read-all` | `{marked}` |
| `DELETE /me/notifications/{id}` | removes the caller's row |
| `GET/POST /notifications`, `DELETE /notifications/{id}` | admin view and manual fan-out; `POST` validates every target user is in the caller's org |

`read_at` doubles as the unread flag (`is_read` property), which keeps the schema small but
means “unread” queries are `read_at IS NULL` scans plus the index on `sent_at`.

Domain events that write into the inbox without an explicit notice: ticket status changes
(`maintenance`), reminders (`rent_due`/`rent_overdue`), move-out nudges (`move_out`), visitor
check-in/out (`visitor`), and admissions (`admission`).

### 8.8 Visitors

The gate-pass state machine lives entirely in `api/v1/visitors.py`, not in a service.

```
  POST /visitors ─────► expected ──check-in──► checked_in ──check-out──► checked_out
                          │  │                    │
                cancel ───┘  │                    ├── deny ──► denied
                             └──── deny ──────────┘
  POST /visitors/check-in ────────────────────► checked_in
```

| Action | Endpoint | Guard |
|---|---|---|
| Register expected | `POST /visitors` | property and host tenant must be in the caller's org |
| Register + admit | `POST /visitors/check-in` | same, plus `status=checked_in`, `checked_in_at=now`, log, notify host |
| Admit an expected pass | `POST /visitors/{id}/check-in` | 409 if already in/out/denied; **403 if blacklisted** |
| Check out | `POST /visitors/{id}/check-out` | 409 unless `checked_in` |
| Deny | `POST /visitors/{id}/deny` | 409 if already `checked_out`/`denied`; terminal |
| Cancel | `POST /visitors/{id}/cancel` | 409 unless `expected` |
| Photo | `POST /visitors/{id}/photo` | stores a `Document` with `owner_type="visitor"`, sets `photo_url`, logs |
| Trail | `GET /visitors/{id}/logs` | ordered `VisitorLog` rows with actor names |
| Delete | `DELETE /visitors/{id}` | admin only; **hard-deletes** the visitor and its logs |

Every transition appends a `VisitorLog` row (`visitors.py:59-74`), which is what the logs
endpoint renders. `is_blacklisted` blocks admission but not registration, so a blacklisted
guest can still be recorded and denied.

`GET /visitors` composes filters — property, host, status, free-text search over name /
phone / badge / vehicle, and a `on=YYYY-MM-DD` day filter that ORs `expected_at`,
`checked_in_at` and `created_at` (`visitors.py:98-137`). `GET /visitors/stats` returns
`on_site`, `expected_today`, `checked_out_today`, `total`.

`_room_for` resolves the host's room from the newest tenancy with `end_date IS NULL`
(`visitors.py:30-45`) — not by status — so a cancelled tenancy that never got an end date
still reports a room (**S3-4**).

### 8.9 Meals

A meal plan is one slot per `(property, served_on, meal_type)`, enforced by
`uq_meal_plan_slot` (`models/ops.py:139`) **and** a pre-check that returns 409 with a readable
message (`operations.py:554-562`). `MealResponse` is one RSVP per `(meal, tenant)`
(`uq_meal_response_tenant`), written with an upsert.

| Endpoint | Behaviour |
|---|---|
| `GET /meals` | staff: org scope + optional property/date filters. tenants: only published meals at their property, from today unless `from` is given |
| `GET /meals/{id}` | 404 for a tenant if the meal is another property's or unpublished |
| `POST/PATCH/DELETE /meals` | admin; update re-checks the slot clash when day or type changes. POST and scheduling PATCH return `409` when the serving moment is in the past; blank `serves_at` uses `DEFAULT_SERVES_AT` (08:00 / 13:00 / 20:00 by type) |
| `PUT /meals/{id}/rsvp` | tenant only (403 otherwise); 409 once `rsvp_deadline` has passed; upsert `joining`/`skipping` + note |
| `DELETE /meals/{id}/rsvp` | clears the caller's response |
| `GET /meals/{id}/responses` | staff view with `tenant_name` |
| `GET /meals/headcount` | per meal for a day: `joining`, `skipping`, `no_response` |

Headcount math: `no_response = max(active_tenancies_at_property − joining − skipping, 0)`
(`operations.py:468-501`). “Active” there means `Tenancy.status == "active"` only, so tenants
inside their notice period are not counted and cannot RSVP (`operations.py:462-465`) —
**S2-10**.

### 8.10 Maintenance tickets

| Endpoint | Behaviour |
|---|---|
| `GET /tickets` | staff, org scope, optional property/status |
| `POST /tickets` | **tenant**: property and room derived from the active tenancy, and an `active` tenancy is required; **staff**: `property_id`/`room_id` come from the body and are only checked against the org |
| `GET /tickets/{id}` | tenant sees only their own; staff see the org |
| `PATCH /tickets/{id}` | staff; status/assignee/priority/cost/resolution/SLA. `resolved`/`closed` stamps `resolved_at`; `in_progress`/`resolved`/`closed` notifies the raiser |
| `POST /tickets/{id}/comments` | any participant; returns `author_name` |
| `POST /tickets/{id}/photo` | stores a file, sets `photo_url` |
| `GET /me/tickets` | the caller's own tickets |
| `GET/POST /tickets/{id}/activities` | work log; a cost adds to `Ticket.cost` |
| `DELETE /tickets/{id}/activities/{aid}` | removes the row and subtracts its cost, floored at 0 |

`Ticket.cost` is a rollup of `MaintenanceActivity.cost` **plus** any manual `cost` set through
`PATCH` — the two sources are not separated, so a manual cost and an activity can
double-count. `sla_due_at` is stored but nothing sets or enforces it.

`POST /tickets` writes `org_id=user.org_id or ""` (`operations.py:104`); for a tenant whose
`org_id` is set this is fine, but an org-less account would create an orphan row
(**S3-6**).

### 8.11 Staff, permissions, attendance and the audit trail

| Endpoint | Behaviour |
|---|---|
| `GET /permissions` | caller's effective tokens + property scope (duplicate of `GET /auth/permissions`) |
| `GET /permissions/catalogue` | the ten tokens with human labels |
| `GET/POST /staff`, `GET/PATCH/DELETE /staff/{id}` | create a `staff` user + `StaffProfile`; update can also change password and active flag; delete is a soft deactivate |
| `DELETE /staff/{id}/purge` | **hard-deletes the profile** and deactivates the user |
| `GET/POST /staff/{id}/access`, `DELETE .../access/{id}` | manage `StaffPropertyAccess` grants (upsert per property) |
| `GET/POST /attendance` | list, and upsert one row per `(staff, day)` |
| `GET /activity`, `GET /activity/{id}` | audit rows, filterable by user/entity/action/since, `limit` clamped to 500 |

`require_permission("staff.manage")` guards every staff mutation (`staff.py:123-278`), which
is the only permission check in the codebase. `_guard_owner` (`staff.py:382-384`) is dead.

Attendance upserts by `SELECT` then insert/update; there is no unique constraint, so the race
is real but unlikely in a single-admin workflow.

The audit trail has two writers: the middleware (one row per successful mutating request,
`action` = HTTP verb) and explicit `audit.record(...)` calls in routers (semantic actions like
`property.update`, `rent_rule.create`, `tenancy.transfer`). Both land in `activity_logs`, so a
single operation can produce two rows with different shapes (**S3-1**).
`services/audit.py:13-18` strips `password`, `password_hash`, `token`, `access_token`,
`refresh_token` and `token_hash` from before/after payloads.

### 8.12 Documents and storage

`documents` is one registry for every uploaded file. A row is `(org_id, owner_type, owner_id,
kind, filename, url, uploaded_by)`; `owner_type` is validated against a whitelist of nine
values (`services/documents.py:12-22`), while `owner_id` is **not** validated to exist — any
id in the right shape is accepted.

| Endpoint | Behaviour |
|---|---|
| `GET /documents?owner_type=&owner_id=` | files for one owner, newest first |
| `GET /documents/{id}` | one document, org-scoped |
| `POST /documents` | multipart upload with `owner_type`, `owner_id`, `kind` |
| `POST /tenants/{id}/documents` | KYC/photo shortcut: saves to `kyc/{org_id}` and updates `TenantProfile` |
| `POST /expenses/{id}/bill` | registers the doc and links `Expense.bill_id` |
| `POST /tickets/{id}/photo` | writes `Ticket.photo_url` directly (no `Document` row) |
| `POST /visitors/{id}/photo` | registers a `Document` and sets `Visitor.photo_url` |

Two storage paths exist: `storage.save()` for the tenant/ticket shortcuts and
`documents.attach()` for the registry-backed uploads. `LocalStorage` (`services/storage.py`)

- allowlists suffixes `.jpg .jpeg .png .webp .pdf`;
- writes to `{upload_dir}/{folder}/{uuid4}.{suffix}`;
- returns the public URL `/uploads/{folder}/{name}`;
- deletes the file and raises 400 when it exceeds `MAX_BYTES` (8 MB) — **after** writing it.

`/uploads` is mounted as `StaticFiles` with no authentication (`main.py:46`), so any KYC
document is readable by anyone who knows or guesses its URL. UUID filenames make guessing
impractical, but they are not a secret — they are returned in API payloads and can leak
through logs or referrers (**S2-7**).

### 8.13 UPI QR codes

`services/upi.py` builds an NPCI deep link — `upi://pay?pa=…&pn=…&am=…&cu=INR&tn=…` — and
encodes it two ways:

| Function | Output |
|---|---|
| `qr_svg(payload)` | inline SVG via `segno.make_qr(..., error="m")` |
| `qr_png_data_uri(payload)` | base64 PNG data URI with a 2-module border |

`GET /invoices/{id}/upi-qr` returns `{payee_vpa, payee_name, amount, note, upi_intent,
qr_payload, qr_svg, qr_png}` for the outstanding balance, and 409 when the invoice is `paid`
or `void` (`rent.py:308-332`). Payee details come from `PGMS_UPI_VPA` /
`PGMS_UPI_PAYEE_NAME`.

The guard is `StaffUser`, so a resident cannot fetch a QR for their **own** invoice, and
`GET /payments/{id}/receipt` is likewise staff-only. The tenant app can check out through the
mock gateway but cannot self-serve a UPI code or download a receipt (**S3-3**).

### 8.14 Dashboard and reports

All analytics are computed in Python from raw rows; there is no aggregate SQL and no caching.

| Endpoint | Returns |
|---|---|
| `GET /dashboard?property_id=` | `kpis` (11 fields), `extras` (13 fields), six-month `occupancy_trend` and `revenue_trend`, three-month `revenue_forecast`, `dues_aging` buckets, `churn_reasons`, `property_breakdown` |
| `GET /reports/income-expense` | income per invoiced period vs expenses by month/category, net; defaults to year-to-date |
| `GET /reports/maintenance` | open/resolved counts, ticket cost by category, activity cost by staff; defaults to the current month |
| `GET /reports/occupancy` | summary + per-property + per-building + per-room roll-ups and a status mix |
| `GET /reports/payments` | invoiced/collected/outstanding, collection rate, by-method, by-status, overdue list, six-month trend |
| `GET /reports/tenants` | census: status mix, move-ins/outs this month, upcoming move-outs, deposits held, KYC pending, churn reasons, active/recent rows |

`analytics.build_dashboard` (`services/analytics.py:32-173`) loads every property, room, bed,
active tenancy, non-void invoice, expense and open ticket for the org into memory, then
computes KPIs, trends, aging buckets and a per-property breakdown. `reporting.dashboard_extras`
adds 13 more KPIs in a second pass (`reporting.py:487-570`) — its docstring says “the 8 KPIs”
but 13 are returned.

Two consistency notes:

- `dashboard_extras` computes `pending_rent`/`overdue_rent` from invoice balances, while
  `KpiOut.outstanding_dues` uses only invoices whose stored status is not `paid`; the two can
  differ when a status is stale (**S2-5** compounds here).
- `occupancy_report` counts **inactive** rooms and beds; `/properties/{id}/availability`
  excludes them (**S2-9**).

## 9. Cross-cutting concerns

| Concern | Current state | Where |
|---|---|---|
| **Error contract** | `{"detail": str}` only; no codes, no field-level validation errors beyond FastAPI defaults | `core/errors.py` |
| **Transactions** | Routers usually commit; billing commits inside the service; notifications return uncommitted rows | `billing.py`, `notifications.py` |
| **Idempotency** | Only three places: invoice generation per `(tenancy, period)`, reminders per `(invoice, day, channel)`, notice fan-out per call. Payments have **no** idempotency key | `billing.py:68-77`, `reminders.py:26-34` |
| **Time** | Naive UTC via `utcnow()`; one exception uses local `datetime.now()` for `Payment.paid_at` | `db/base.py:13-15`, `billing.py:224` |
| **Pagination** | None. Every list returns the full result set. Only notifications cap `limit` (200) | all routers |
| **Filtering** | Per-endpoint query params; no generic search/sort language | — |
| **File uploads** | 8 MB, suffix allowlist, UUID names, size checked after write | `services/storage.py` |
| **Caching** | None, anywhere — including settings beyond the `lru_cache` | — |
| **Background work** | None. Fines, invoices, reminders are manual POSTs | `billing.py`, `reminders.py` |
| **Concurrency** | No row locking, no `SERIALIZABLE`, no unique constraints on “must be unique” business keys | models |
| **Observability** | FastAPI access logs and the audit table only. No structured logging, metrics, tracing or health dependency checks | `main.py:49-51` |
| **Rate limiting** | None | — |
| **N+1 shapes** | `billing._invoice_out` (tenant, tenancy, bed, room per invoice), `list_tenants` (per-tenant profile + tenancy + property + bed + room, then Python filter), `_ticket_out` (raiser, assignee, room, each comment author), `_visitor_out`, `_meals_out` (counts/mine/totals per request are batched, good) | listed per endpoint |
| **Bulk reads** | Dashboard/reports load whole tables into memory and aggregate in Python | `analytics.py`, `reporting.py`, `finance.py` |

Two consequences worth planning for: dashboard latency grows linearly with invoice count
(every non-void invoice the org has ever issued is fetched on each call), and
`GET /tenants` is effectively unbounded in both rows and queries.

## 10. Test architecture

```
tests/
  conftest.py                     env + schema + client + factories
  test_auth.py                   5
  test_properties_buildings.py  14
  test_properties_tenants.py     5
  test_admissions_lifecycle.py  15
  test_rent_deposits.py         16
  test_billing.py                7
  test_expenses_maintenance.py  17
  test_reports.py               17
  test_staff_access.py          20
  test_notifications.py         26
  test_visitors.py              15
  test_meals.py                 13
  test_operations.py             4
  test_documents.py              4
  test_audit.py                  3
  ─────────────────────────────────
  176 test functions
```

**Isolation.** `conftest.py:13-16` points `PGMS_DATABASE_URL` and `PGMS_UPLOAD_DIR` at a fresh
temp directory *before* importing `app`, and `_schema` (`conftest.py:26-30`) drops and
recreates every table before each test. There is no transactional rollback fixture — each
test gets a clean schema, which is slower but immune to cross-test leakage.

**Client override.** `client` (`conftest.py:42-54`) overrides the `get_db` dependency with a
session bound to the test engine, so the app and the fixtures share one database.

**Factories** (`conftest.py:57-184`): `owner`, `auth` (bearer header), `make_property` /
`property_id` / `second_property_id`, `make_room` / `room`, `make_tenant` / `tenant`,
`make_building`, `make_visitor`, `make_rent_rule`. All are HTTP-driven, so they exercise the
real routers rather than the ORM.

**Style.** Tests assert on status codes and response JSON, which matches the transport-heavy
design. Coverage is strongest where the rules are (admissions, rent/deposits, staff access,
notifications, expenses) and thinnest on audit and documents.

**Gaps**

- no test for `billing.refresh_overdue` (it has no route) or for the utility double-billing
  path — the only test that generates invoices uses no utility readings;
- no concurrency test for bed allocation or refresh rotation;
- no test for a staff user constrained to one property (because nothing enforces it);
- no test for notice scheduling (`publish_at`);
- no test that `POST /tenancies` and `POST /admissions` agree on rent.

## 11. Review findings

### 11.1 Summary

| ID | Severity | Finding |
|---|---|---|
| S1-1 | Blocking | Utility readings can be billed to several invoices in one generation run |
| S1-2 | Blocking | `uv.lock` does not contain `segno`, which the QR endpoint imports |
| S2-1 | High | Two onboarding paths with different rent resolvers; `check_in_now` is dead |
| S2-2 | High | `publish_at` is ignored — scheduled notices fan out and are visible immediately |
| S2-3 | High | Property-level staff scope is implemented but never called |
| S2-4 | High | Nine of ten permission tokens are never checked |
| S2-5 | High | `overdue` status goes stale; `refresh_overdue` has no route |
| S2-6 | High | `create_all` and Alembic both define the schema |
| S2-7 | High | `/uploads` is public, including KYC documents |
| S2-8 | Medium | `Payment.paid_at` uses local time while everything else uses UTC |
| S2-9 | Medium | Occupancy report and availability disagree about inactive rooms/beds |
| S2-10 | Medium | Tenants in `notice` cannot raise tickets or RSVP to meals |
| S2-11 | Medium | Deposit refund at check-out bypasses the deposit ledger |
| S2-12 | Medium | Two tenancy-exit paths with divergent bookkeeping |
| S2-13 | Medium | No pagination on any list endpoint |
| S2-14 | Medium | Dashboard/reports aggregate whole tables in Python; several N+1 reads |
| S3-1 | Low | Audit rows are written twice for many mutations; middleware does sync I/O |
| S3-2 | Low | CORS is `*` with credentials enabled |
| S3-3 | Low | UPI QR and receipt are staff-only, so residents cannot self-serve |
| S3-4 | Low | Visitor room resolved by `end_date IS NULL`, not tenancy status |
| S3-5 | Low | Service-level commits block transaction composition |
| S3-6 | Low | `POST /tickets` can write `org_id=""` |
| S3-7 | Low | “Unique” business keys rely on pre-checks, not constraints |
| S3-8 | Low | Dead code and an orphan schema |
| S3-9 | Low | `PGMS_REMINDER_LOOKAHEAD_DAYS` is never read |
| S3-10 | Low | Upload size is enforced after the file is written |
| S3-11 | Low | `unread_count` fetches every id instead of counting |
| S3-12 | Low | Status vocabularies are unconstrained and one comment is wrong |
| S3-13 | Low | `POST /payments` has no idempotency key |
| S3-14 | Low | Access tokens are unrevocable for up to 120 minutes |
| S3-15 | Low | `Ticket.cost` mixes manual cost and activity rollup |
| S3-16 | Low | No rate limiting or login lockout |

### 11.2 S1 — blocking

**S1-1 · A utility reading can be billed more than once in a single run.**
`billing.generate_invoices` (`billing.py:99-127`) queries unbilled readings **inside** the
per-tenancy loop. It marks each used reading `billed = True`, but `SessionLocal` is created
with `autoflush=False` (`db/session.py:14`), so the pending flag is never flushed before the
next iteration's `SELECT` and the same rows come back. Every tenancy on the property is
charged the same property-level reading, and a room-level reading is charged to each tenancy
on that room's beds. Impact: overstated invoices, which then become the basis for fines and
payment guards. Fix: hoist the readings query out of the loop, select once, group by room, and
track consumed ids in a local set; add a test that generates for two tenancies with one
property-level reading and asserts it appears exactly once.

**S1-2 · The lockfile cannot be installed.**
`pyproject.toml:17` requires `segno>=1.6` and `services/upi.py:7` imports it, but `uv.lock`
has no `segno` entry at all and `pgms-backend`'s dependency list omits it
(`uv.lock:474-485`). `uv lock --check` fails with
`Requirements for pgms-backend==0.1.0 differ; added: segno>=1.6`. Any CI or image build using
`uv sync --locked`/`--frozen` breaks, and the QR endpoint only works on a machine whose venv
happened to resolve it. Fix: run `uv lock`, commit the result, and add a CI step that runs
`uv lock --check`.

### 11.3 S2 — contract and design

**S2-1 · Two onboarding paths.** `POST /tenancies` (`tenants.py:232-291`) and
`POST /admissions` (`admissions.py:161-254`) both create a tenancy, an admission and an
`admitted` event, but only one awards an `admission_number`, sends a notification, resets the
profile, and accepts `deposit_paid`. Their default rent comes from
`lifecycle.resolve_rent` (bed override → room base), while invoices use `rent.resolve_rent`
(agreement → rules → overrides), so the contract and the first bill can disagree.
`TenancyCreate.check_in_now` is parsed and never read, and `AdmissionCreate` has no such
field even though `docs/api.md:57` advertises one. Fix: keep `POST /admissions` as the only
onboarding path, make `POST /tenancies` a thin alias or remove it, use one rent resolver, and
either implement check-in or delete the flag from schema and docs.

**S2-2 · Notice scheduling is not enforced.** `POST /notices` fans out immediately regardless
of `publish_at` (`operations.py:351-353`), `visible_notices` never filters on it
(`notifications.py:217-243`), and `Notice.is_live` is dead. A future-dated notice is both
delivered and readable today; the seeded data demonstrates it (`db/seed.py:866`). Fix: gate
fan-out and tenant reads on `publish_at`, and use `is_live` so the rule has one owner.

**S2-3 · Property-level scope is decorative.** `allowed_properties`,
`can_access_property` and `check_property` (`services/access.py:49-93`) are called only by the
two `/permissions` endpoints; no data endpoint consults them. A staff member granted one
property can read and write every property in the org, so `StaffPropertyAccess` rows change
UI hints but not access. Fix: add `access.check_property(db, user, property_id)` to the
property-scoped handlers (or a dependency fed by the path/query param) and filter listings by
`allowed_properties`.

**S2-4 · Permission tokens are not enforced.** `require_permission` is invoked only for
`staff.manage` (`staff.py:123-278`). The other nine tokens — including `rent.manage`,
`expenses.manage`, `reports.view` and `settings.manage` — never gate anything, so a staff
account created with `maintenance.manage` alone can create invoices and record payments. Fix:
either enforce the tokens on the obvious route groups or drop the pretence and document that
only the owner/manager distinction matters.

**S2-5 · `overdue` goes stale.** Status is stored and only refreshed by generation, payment or
a fine. `refresh_overdue` (`billing.py:236-247`) is unreachable, so an invoice past its due
date still reports `issued` until something touches it — and `GET /invoices?status=overdue`,
the dashboard's `outstanding_dues` and the reminders' message text all read that stale value.
Fix: derive `overdue` on read (or expose `POST /invoices/refresh-overdue` and call it from the
dashboard), keeping the stored column as a cache only.

**S2-6 · Stale migration history.** `backend/alembic/versions` holds two revisions that predate
the current models, and `Base.metadata.create_all` never alters an existing table. Running
`alembic upgrade head` before seeding therefore creates an outdated `properties` table that
`create_all` then skips — the reset boot failed with
`table properties has no column named property_type`. **Resolved:** the boot path no longer
touches Alembic (`scripts/start-backend.sh`, `app/db/seed.py:main()`); `create_all` is
authoritative. Follow-up: regenerate the revisions before Alembic is reintroduced.

**S2-7 · `/uploads` is public.** `main.py:46` mounts the upload directory with no auth, and
the same URLs are embedded in `TenantProfile.id_document_url`, `Document.url` and ticket
photos. Filenames are UUIDs, but the URL is handed to every client that can read the record.
Fix: serve files through an authenticated route that checks `org_id` (and role), or use
short-lived signed URLs.

**S2-8 · Local time in the money path.** `record_payment` sets `paid_at=datetime.now()`
(`billing.py:224`) while every other timestamp uses naive UTC from `utcnow()`. On a UTC+05:30
host, a payment recorded at 02:00 local belongs to the previous UTC day, which shifts
`receipt_number` into the prior month and makes receipts and reports disagree. Fix: use
`utcnow()` consistently and treat stored timestamps as UTC everywhere.

**S2-9 · Occupancy numbers disagree.** `/properties/{id}/availability` filters
`Room.is_active`/`Bed.is_active` (`properties.py:766-770`), while `reporting.occupancy_report`
selects every room and bed (`reporting.py:95-101`). A deactivated bed is invisible on one
screen and counted on the other, which also moves the occupancy rate. Fix: pick one rule —
deactivated inventory excluded from both — and apply it in the shared query.

**S2-10 · `notice` tenants fall out of the product.** `Tenancy.status == "notice"` is live for
tenancy reads, invoices, reminders and notice audiences, but ticket creation requires
`"active"` (`operations.py:89`) and meal RSVP/headcount uses `"active"` only
(`operations.py:433-441,462-465`). A tenant who has given notice cannot report a broken fan
or RSVP to dinner during their notice period. Fix: centralise “live tenancy” as
`status in ("active", "notice")` (it already exists as `notifications.active_tenancies`) and
reuse it.

**S2-11 · Deposit refund at check-out bypasses the ledger.** `CheckOutRequest.deposit_refund`
is written to `Admission.deposit_refunded` (`admissions.py:474-475`), while `DepositLedger`
remains the source for `deposit_summary` and the dashboard's `security_deposits`. A refund
recorded at move-out therefore leaves the balance untouched. Fix: route the value through
`rent.add_deposit_entry(..., kind="refunded")`.

**S2-12 · Two exit paths.** `/tenancies/{id}/end` (`tenants.py:294-323`) and
`/tenancies/{id}/check-out` (`admissions.py:448-507`) both close a tenancy, but only the
latter records `checked_out_at`, `exit_notes` and the admission's `actual_move_out_date`.
Churn and stay-length reports read `end_date` (fine), while the timeline and occupancy history
differ by which endpoint the client called. Fix: delete `/end` or make it delegate.

**S2-13 · No pagination.** Every list returns all matching rows — `GET /invoices`, `/payments`,
`/expenses`, `/tickets`, `/visitors`, `/tenants`, `/documents`, admin `/notifications`,
`/activity` (capped at 500). For a multi-property org a year of data is one response. Fix: add
`limit`/`offset` (or keyset on `created_at`) uniformly, with a documented default.

**S2-14 · Whole-table aggregation and N+1 reads.** `build_dashboard` fetches every property,
room, bed, active tenancy, non-void invoice, expense and open ticket per request
(`analytics.py:32-173`), then `dashboard_extras` repeats several of those queries
(`reporting.py:487-570`). `billing._invoice_out` performs four lookups per invoice
(`billing.py:35-44`), and `list_tenants` builds every tenant with ~5 queries each before
filtering in Python (`tenants.py:83-110`). Fix: push aggregates into SQL
(`select(func.sum…).group_by(...)`), add join-based filters for tenants, and eager-load the
invoice relationships.

### 11.4 S3 — polish and hardening

**S3-1 · Double audit rows.** The middleware records one row per mutating request with
`action` = HTTP verb and `entity_type` from the URL, while routers record semantic actions
(`property.update`, `rent_rule.create`, `tenancy.transfer`) for the same request. Result: two
rows per operation, one nearly content-free. The middleware also calls a synchronous
`_record()` from `async def dispatch` (`audit_middleware.py:33-34`), blocking the event loop
on a DB write. Fix: keep the router-level records as the audit of record, drop the middleware
(or make it write only for routes with no explicit record), and run the write in a threadpool.

**S3-2 · CORS `*` with credentials.** `allow_origins=["*"]` plus `allow_credentials=True`
(`main.py:33-39`) is invalid per the CORS spec — browsers reject wildcard origins on
credentialed requests. Auth uses a bearer header rather than a cookie, so nothing breaks
today, but the wildcard must be replaced with an explicit origin list before deployment.

**S3-3 · Staff-only QR and receipt.** `GET /invoices/{id}/upi-qr` and
`GET /payments/{id}/receipt` both require `StaffUser` (`rent.py:309,335`), so a resident cannot
fetch a QR for their own invoice or re-download a receipt. The tenant app can only pay through
the mock gateway. Fix: allow `CurrentUser` and add the same ownership check used by
`/payments/checkout`.

**S3-4 · Visitor room from `end_date`.** `_room_for` (`visitors.py:30-45`) picks the newest
tenancy with `end_date IS NULL`, so a `cancelled` or `ended` tenancy without an end date still
reports a room. Fix: filter on `status in ("active", "notice")`.

**S3-5 · Commits inside services.** `generate_invoices`, `apply_fines`, `record_payment` and
`refresh_overdue` commit (`billing.py:129,191,230,246`), so a router cannot wrap generation and
fine application in one transaction, and a failure after the first commit leaves partial work.
Fix: have services flush and let the router commit.

**S3-6 · `org_id=""` on tickets.** `create_ticket` writes `org_id=user.org_id or ""`
(`operations.py:104`); an org-less account would create a row that no org-scoped query can see
but that still occupies ids and breaks org joins. Fix: use `scoped_org_id(user)`, which raises
403.

**S3-7 · Business keys without constraints.** Room code, bed code, building code, attendance
per `(staff, day)`, and staff property grants are protected by `SELECT`-then-insert only; the
schema has just two unique constraints (`models/ops.py:139,164`). Two concurrent requests can
produce duplicates. Fix: add the constraints (with a normalised code column where needed) and
translate the resulting `IntegrityError` into 409.

**S3-8 · Dead code.** `BankAccountOut` (`schemas:404`) has no table or route; `_guard_owner`
(`staff.py:382`) is never called; `Notice.is_live` (`models/ops.py:99`) is never read;
`require_roles` (`deps.py:44`) is unused; `reminders.outstanding_for_tenants`
(`reminders.py:145`) is unreferenced; `billing.refresh_overdue` is unreachable. Fix: delete or
wire up — dead code reads as intent and misleads the next contributor.

**S3-9 · Inert setting.** `PGMS_REMINDER_LOOKAHEAD_DAYS` is defined (`config.py:25`) but
`reminders.run` takes its own `lookahead_days` parameter defaulting to 7
(`reminders.py:82-87`) and the router never passes the setting. Fix: read the setting in the
router or remove it.

**S3-10 · Size check after write.** `LocalStorage.save` streams the whole upload to disk, then
checks `st_size` and deletes on failure (`storage.py:38-42`). A 1 GB “photo” is fully written
before rejection (Starlette spools large uploads to a temp file first, so it is disk, not
memory, but it is still avoidable work). Fix: check `upload.size` when provided and stream
with a byte cap.

**S3-11 · `unread_count` loads ids.** `len(db.scalars(select(Notification.id)...).all())`
(`notifications.py:165-172`) materialises every unread id to count it. Fix:
`select(func.count()).select_from(Notification).where(...)`.

**S3-12 · Underspecified statuses.** `Tenancy.status`'s comment says `active | ended` while
four values are used (`org.py:159`); `TenantProfile.status` and `Visitor.status` have no
documented enum at all, and nothing in the database constrains any of them. Fix: centralise
the vocabularies (some modules already export tuples) and add `CHECK` constraints or a lookup
table.

**S3-13 · No payment idempotency.** Two identical `POST /payments` calls both succeed if each
is within the remaining balance, producing two receipts for one transfer. The overpayment
guard catches the second full payment but not two partial ones. Fix: accept an
`Idempotency-Key` header and store it on `Payment`.

**S3-14 · Access tokens outlive revocation.** Revoking a session blocks refresh only; an
issued access token remains valid for up to 120 minutes (`config.py:15`). Fix: shorten the
access TTL to 10–15 minutes and rely on refresh, or add a token-version check in
`get_current_user`.

**S3-15 · Ticket cost double-counting.** `Ticket.cost` is both set by `PATCH` and incremented
by activities (`operations.py:146-147,218-220`), with no field separating the two. Deleting an
activity subtracts from the same number, so a manual cost can be eroded by activity deletes.
Fix: derive `cost` from activities, or store `labour_cost` separately.

**S3-16 · No rate limiting.** `/auth/login` and `/auth/refresh` are unthrottled; there is no
lockout, no failure capture, and no CAPTCHA. `RefreshSession` records `ip`/`user_agent` for
successful logins only. Fix: add a limiter at the edge (reverse proxy), or a small in-process
one for single-node deployments.

## 12. Remediation roadmap

Ordered by risk-per-hour. Each batch is shippable on its own.

**Batch 1 — money and reproducibility (hours)**

1. **S1-1** hoist the utility query, consume readings once, add the regression test.
2. **S1-2** run and commit `uv lock`; add `uv lock --check` to CI.
3. **S2-8** replace `datetime.now()` with `utcnow()` in `record_payment`.
4. **S3-5** move the four billing commits up to the routers.

**Batch 2 — contracts users will notice (1–2 days)**

5. **S2-10** introduce one `LIVE_TENANCY_STATUSES` helper and use it for tickets, meals,
   reminders, notices and `/me/*`.
6. **S2-5** compute `overdue` on read, or refresh it in `GET /dashboard` and `GET /invoices`.
7. **S2-2** gate notice fan-out and tenant visibility on `publish_at`; use `is_live`.
8. **S2-12 / S2-1** collapse to one exit path and one onboarding path; delete `check_in_now`
   or implement it; delete `POST /tenancies` or make it delegate to admissions.
9. **S2-11** route `deposit_refund` through `DepositLedger`.

**Batch 3 — authorization (1–2 days)**

10. **S2-4** enforce the permission tokens per route group (start with `rent.manage`,
    `expenses.manage`, `reports.view`, `settings.manage`).
11. **S2-3** add `check_property` to property-scoped handlers and filter listings by
    `allowed_properties`; extend `tests/test_staff_access.py` with a one-property staff user.

<!-- CHUNK -->
















