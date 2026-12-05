# PGMS — PG Management Software

A complete paying-guest management product: a FastAPI backend plus two Flutter apps
(admin console and resident app) sharing one Dart package.

```
pgms/
├── backend/            FastAPI + SQLAlchemy + Alembic API
├── packages/pgms_core/ Shared Dart package: API client, models, repos, theme, widgets
├── apps/admin_app/     Owner/manager console (Flutter)
├── apps/tenant_app/    Resident app (Flutter)
└── docs/               This documentation
```

## What it does

**Admin console (`apps/admin_app` — PGMS Console)** — KPI & trend dashboard, multi-property switcher, portfolio hierarchy (properties, buildings, rooms, beds), tenant onboarding wizard with KYC upload & lifecycle (admissions, transfers, notice, check-out, deposit ledger), monthly billing with rent rules, late fines, reminders & UPI QR/mock payments, front-desk visitor log & passes, maintenance tickets with work logs & SLA tracking, notice board & staff inbox, meal planner with RSVP headcounts, staff roster with role/capability permissions, property grants & daily attendance, expenses/utilities/assets, 3-tab analytics reports, activity audit trail, and active session management.

**Resident app (`apps/tenant_app` — PGMS Resident)** — dues hero card & at-a-glance home hub, partial/full mock rent checkout with receipt confirmation, full invoice & payment ledger, maintenance requests with photo upload & comments, notice board & personal notification inbox with unread filters, daily meal menu with RSVP cutoff locking, and profile with stay details, read-only KYC/agreement summary, emergency info, and room visitor log.

## Documentation

- [getting-started.md](./getting-started.md) — prerequisites, backend setup, and running both Flutter apps
- [user-journeys.md](./user-journeys.md) — complete feature breakdown and end-to-end user journeys for Admin Console & Resident App
- [admin-automation-tasks.md](./admin-automation-tasks.md) — feature-by-feature E2E automation task plan mapped to `apps/admin_app/patrol_test/`
- [production-readiness-checklist.md](./production-readiness-checklist.md) — prioritized P0/P1/P2 engineering checklist for production launch
- [../CHANGELOG.md](../CHANGELOG.md) — platform-wide changelog across backend, shared package, and both apps
- [features.md](./features.md) — feature inventory, API smoke tests, automated suites, and manual QA guide
- [api.md](./api.md) — REST endpoint reference
- [architecture.md](./architecture.md) — system architecture, multi-tenancy, BLoCs, and design decisions
- [backend-architecture.md](./backend-architecture.md) — FastAPI routers, schema inventory, and operational review

## Demo accounts

| Role | Email | Password |
|---|---|---|
| Owner | `owner@pgms.dev` | `owner123` |
| Manager | `manager@pgms.dev` | `manager123` |
| Staff | `cook@pgms.dev` or `guard@pgms.dev` | `staff123` |
| Tenant | `aarav@example.com` | `tenant123` |

Other seeded tenants follow the same pattern: `diya@`, `kabir@`, `meera@`, `rohan@`,
`sara@`, `vikram@`, `ananya@` — all `@example.com`, all `tenant123`.

## Current State & Test Suites

See [features.md](./features.md) for commands to run each suite and [production-readiness-checklist.md](./production-readiness-checklist.md) for remaining production gaps.

| Area | Details |
|---|---|
| Backend | FastAPI + SQLAlchemy (`create_all()` in dev; 176 tests across 14 files per [features.md](./features.md)), seeded demo data |
| `pgms_core` | Shared API client, models, repos, Material 3 `AppTheme`, widgets, and `test/design_system_test.dart` |
| Admin app | 19 widget/screen tests (`apps/admin_app/test/`) |
| Tenant app | 12 widget tests (`apps/tenant_app/test/`) + Patrol integration journey (`apps/tenant_app/patrol_test/`) |

Out of scope for v1: geofencing attendance and an AI chatbot (visitor management and passes are implemented).
