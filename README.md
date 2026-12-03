# PGMS — PG Management Software

Monorepo for the Paying-Guest Management platform: a FastAPI backend, a shared Dart/Flutter core package, and two Flutter apps (**PGMS Console** for operations/finance and **PGMS Resident** for tenants).

## Repository Layout

| Path | Description |
|---|---|
| [`backend/`](./backend/) | FastAPI + SQLAlchemy + Alembic API (`pgms-backend` `0.1.0`) |
| [`packages/pgms_core/`](./packages/pgms_core/) | Shared API client, models, repositories, Material 3 Figma theme tokens, and widgets (`pgms_core` `0.1.0`) |
| [`apps/admin_app/`](./apps/admin_app/) | Owner, manager, and staff console (`admin_app` `1.0.0+1`) |
| [`apps/tenant_app/`](./apps/tenant_app/) | Resident self-service app (`tenant_app` `1.0.0+1`) |
| [`scripts/`](./scripts/) | Developer scripts ([`start-backend.sh`](./scripts/start-backend.sh), [`check.sh`](./scripts/check.sh)) |
| [`docs/`](./docs/README.md) | Documentation hub, user journeys, API reference, and production checklist |

## Quick Start

```bash
# 1. Start local API + seeded demo database
./scripts/start-backend.sh

# 2. Run full verification suite (pytest + dart/flutter analyze & tests)
./scripts/check.sh
```

See [docs/getting-started.md](./docs/getting-started.md) for Flutter app run commands and device/emulator configuration.

## Documentation & Contributor Guides

- [docs/README.md](./docs/README.md) — Documentation overview & demo accounts
- [docs/user-journeys.md](./docs/user-journeys.md) — End-to-end feature inventory & journeys (Admin + Resident)
- [docs/production-readiness-checklist.md](./docs/production-readiness-checklist.md) — Prioritized P0/P1/P2 production launch checklist
- [docs/architecture.md](./docs/architecture.md) & [docs/backend-architecture.md](./docs/backend-architecture.md) — Platform & backend architecture
- [docs/api.md](./docs/api.md) — REST API reference
- [CHANGELOG.md](./CHANGELOG.md) — Platform-wide changelog
- [AGENTS.md](./AGENTS.md) — Canonical engineering rules for all AI coding agents and contributors
