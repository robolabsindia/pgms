# Changelog

All notable changes and implemented capabilities across the PGMS platform (**`backend`**, **`packages/pgms_core`**, **`apps/admin_app`**, **`apps/tenant_app`**, **`scripts`**, and **`docs`**) are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Component package versions are tracked in their respective manifests ([`backend/pyproject.toml`](./backend/pyproject.toml), [`packages/pgms_core/pubspec.yaml`](./packages/pgms_core/pubspec.yaml), [`apps/admin_app/pubspec.yaml`](./apps/admin_app/pubspec.yaml), [`apps/tenant_app/pubspec.yaml`](./apps/tenant_app/pubspec.yaml)).

> **Production Roadmap:** Pending security, release configuration, and feature-completeness tasks before live launch are tracked in [docs/production-readiness-checklist.md](./docs/production-readiness-checklist.md).

---

## [Unreleased]

### Added
- **Figma Design System Token Layer (`packages/pgms_core`):**
  - Added [`design_tokens.dart`](./packages/pgms_core/lib/src/theme/design_tokens.dart) implementing Material 3 tokens from Figma Foundation (`62:1904`) and Core Interaction States (`64:1167`), including `AppColors` (light & dark color schemes), `AppSemanticColors` (`ThemeExtension`), `AppTypography` (`Outfit` font scale with bundled assets in [`packages/pgms_core/assets/fonts/`](./packages/pgms_core/assets/fonts/)), `AppSpacing`, `AppShapes`, and `AppElevation`.
  - Added design system verification tests in [`packages/pgms_core/test/design_system_test.dart`](./packages/pgms_core/test/design_system_test.dart).
- **Documentation Suite (`docs/`):**
  - Added end-to-end feature and user journey documentation for both **PGMS Console** (Journeys A–K) and **PGMS Resident** (Journeys L–R) in [docs/user-journeys.md](./docs/user-journeys.md).
  - Added prioritized production-readiness engineering task list (P0–P2) in [docs/production-readiness-checklist.md](./docs/production-readiness-checklist.md).
  - Added root application changelog ([CHANGELOG.md](./CHANGELOG.md)).
- **Admin Console Clean Architecture & BLoC Refactor (`apps/admin_app`):**
  - Added Clean Architecture + BLoC-only state management rules to [`AGENTS.md`](./AGENTS.md).
  - Wired `MultiRepositoryProvider`, `WorkspaceReset`, and [`AccessBloc`](./apps/admin_app/lib/blocs/access_bloc.dart) in [`app.dart`](./apps/admin_app/lib/app.dart) and migrated `AdminShell` and `MoreScreen` away from duplicate `FutureBuilder` permission calls.
  - Added [`DashboardBloc`](./apps/admin_app/lib/blocs/dashboard_bloc.dart), [`RoomsBloc`](./apps/admin_app/lib/blocs/rooms_bloc.dart), [`PropertiesBloc`](./apps/admin_app/lib/blocs/properties_bloc.dart), [`BuildingsBloc`](./apps/admin_app/lib/blocs/buildings_bloc.dart), and [`mutation_status.dart`](./apps/admin_app/lib/blocs/mutation_status.dart), refactoring `DashboardScreen`, `RoomsScreen`, `room_editor.dart`, `PropertiesScreen`, and `BuildingsScreen` to pure BLoC consumers using `AppSemanticColors`.
  - Added BLoC unit tests in [`apps/admin_app/test/bloc_test.dart`](./apps/admin_app/test/bloc_test.dart) and updated [`screen_test.dart`](./apps/admin_app/test/screen_test.dart) with `MultiRepositoryProvider` and `AccessBloc`.
- **Resident App Full Clean Architecture & BLoC Migration (`apps/tenant_app`):**
  - Wired `MultiRepositoryProvider` and logout cleanup (`ResidentReset`, `InboxReset`, `MyVisitorsReset`) in [`apps/tenant_app/lib/app.dart`](./apps/tenant_app/lib/app.dart).
  - Added [`InboxBloc`](./apps/tenant_app/lib/blocs/inbox_bloc.dart), [`MyVisitorsBloc`](./apps/tenant_app/lib/blocs/my_visitors_bloc.dart), [`PayRentBloc`](./apps/tenant_app/lib/blocs/pay_rent_bloc.dart), [`TicketFormBloc`](./apps/tenant_app/lib/blocs/ticket_form_bloc.dart), [`mutation_status.dart`](./apps/tenant_app/lib/blocs/mutation_status.dart), and meal RSVP actions in [`resident_bloc.dart`](./apps/tenant_app/lib/blocs/resident_bloc.dart).
  - Eliminated all remaining `ServicesScope.of(context)`, `FutureBuilder`, `AsyncView`, and `Future.delayed` refresh hacks across `NotificationsScreen`, `MyVisitorsCard`, `PayRentSheet`, `TicketForm`, `MealsScreen`, `HomeScreen`, `LedgerScreen`, and `TicketsScreen`, and removed unused `apps/tenant_app/lib/widgets/async_view.dart`.
  - Added BLoC unit tests in [`apps/tenant_app/test/bloc_test.dart`](./apps/tenant_app/test/bloc_test.dart).
- **Admin Console E2E Automation (`docs/`, `apps/admin_app/patrol_test/`):**
  - Added feature-by-feature QA automation task plan in [docs/admin-automation-tasks.md](./docs/admin-automation-tasks.md) (`AT-01` through `AT-06`).
  - Added modular Patrol E2E test suites in [`apps/admin_app/patrol_test/`](./apps/admin_app/patrol_test/) (`patrol_support.dart`, `auth_and_dashboard_test.dart`, `properties_rooms_test.dart`, `tenants_lifecycle_test.dart`, `billing_payments_test.dart`, `operations_test.dart`, and `finance_reports_settings_test.dart`) covering Auth/Dashboard, Properties/Buildings/Rooms, Tenants Onboarding/Detail, Billing/UPI/Payments/Receipts/Rent Rules, Operations (Tickets/Visitors/Notices/Meals/Staff), and Finance/Reports/Inbox/Audit/Settings/Sign-out.
- **Multi-Agent Engineering & Repository Standards:**
  - Added canonical [`AGENTS.md`](./AGENTS.md) plus thin tool adapters ([`CLAUDE.md`](./CLAUDE.md), [`.cursor/rules/pgms.mdc`](./.cursor/rules/pgms.mdc), [`.github/copilot-instructions.md`](./.github/copilot-instructions.md)) establishing monorepo boundaries, cross-layer change order, design token rules, and doc-sync expectations.
  - Added root [`.gitignore`](./.gitignore) and unified verification runner [`scripts/check.sh`](./scripts/check.sh) (`--backend`, `--flutter`, or full suite).

### Changed
- **Root Entrypoint ([`README.md`](./README.md)):** Replaced the stub with a monorepo overview, quick-start commands, and links to docs and agent guidelines.
- **Shared Theme & Widgets (`packages/pgms_core`):**
  - Updated [`app_theme.dart`](./packages/pgms_core/lib/src/theme/app_theme.dart) to wire `AppColors`, `AppSemanticColors`, `AppTypography`, `AppShapes`, and `AppElevation` into `AppTheme.light()` and `AppTheme.dark()`.
  - Updated shared widgets ([`section_card.dart`](./packages/pgms_core/lib/src/widgets/section_card.dart), [`states.dart`](./packages/pgms_core/lib/src/widgets/states.dart), [`status_chip.dart`](./packages/pgms_core/lib/src/widgets/status_chip.dart)) to consume semantic theme tokens.
- **Documentation Index (`docs/README.md`):**
  - Updated [docs/README.md](./docs/README.md) with links to all documentation files, accurate dev schema/test suite references, and updated v1 scope notes.

### Fixed
- **Admin Console E2E & Runtime Bugs (`apps/admin_app`, `backend`):**
  - Fixed `PropertySwitcherButton` in [`admin_app_bar.dart`](./apps/admin_app/lib/widgets/admin_app_bar.dart) using a non-null sentinel for the `'All properties'` `PopupMenuItem` so selecting `'All properties'` after scoping to a property properly resets `WorkspaceBloc` scope back to `null` (Flutter's `PopupMenuButton` ignores items with `value: null`).
  - Moved initial `ServicesScope.of(context)` data loads out of `initState()` into `didChangeDependencies()` in [`tenant_form.dart`](./apps/admin_app/lib/screens/tenants/tenant_form.dart), [`tenant_lifecycle_widgets.dart`](./apps/admin_app/lib/screens/tenants/tenant_lifecycle_widgets.dart), and [`visitors_screen.dart`](./apps/admin_app/lib/screens/visitors/visitors_screen.dart) so opening onboarding/transfer/admit/check-in flows does not throw `dependOnInheritedWidgetOfExactType<ServicesScope>()` assertions.
  - Updated `test_payments_report_splits_invoiced_collected_outstanding` in [`test_reports.py`](./backend/tests/test_reports.py) to bill next month's period so the day-5 due date stays in the future regardless of the current day of the month.
- **Prevented `setState()` Returning a `Future` on Screen Reloads (`apps/admin_app`, `apps/tenant_app`):**
  - Replaced arrow-function `setState(() => _future = _load())` / `_attendance` / `_inbox` / `upiQr` / `receipt` reload callbacks (which returned the assigned `Future` to `State.setState` and threw `FlutterError`) with synchronous block bodies across 22 files in `apps/admin_app` (starting from [`rooms_screen.dart`](./apps/admin_app/lib/screens/properties/rooms_screen.dart)) and [`notifications_screen.dart`](./apps/tenant_app/lib/screens/notices/notifications_screen.dart) in `apps/tenant_app`.
  - Added a `RoomsScreen` refresh regression test in [`apps/admin_app/test/screen_test.dart`](./apps/admin_app/test/screen_test.dart).

### Removed
- Removed untouched Flutter/Dart template placeholder files:
  - `apps/admin_app/README.md`
  - `apps/tenant_app/README.md`
  - `packages/pgms_core/README.md`
  - `packages/pgms_core/CHANGELOG.md`
  - `packages/pgms_core/LICENSE`

### Fixed
- **Login screens (`apps/admin_app`, `apps/tenant_app`):** Removed the demo credential hints shown in the UI, the pre-filled demo email/password values, and tenant-side autofill hints. Both sign-in forms now start with empty fields.

---

## [1.0.0+1 / 0.1.0] — MVP+ Baseline

Implemented baseline across **`apps/admin_app` (`1.0.0+1`)**, **`apps/tenant_app` (`1.0.0+1`)**, **`packages/pgms_core` (`0.1.0`)**, and **`pgms-backend` (`0.1.0`)**.

### Added

#### Backend (`backend/`)
- **FastAPI Core & Multi-Tenancy:** JWT access + rotating refresh tokens, org-scoped queries, role + permission dependencies, request audit middleware (`AuditMiddleware`), CORS middleware, and `/health` endpoint ([`main.py`](./backend/app/main.py)).
- **14 API v1 Router Modules ([`backend/app/api/v1/`](./backend/app/api/v1/)):**
  - `auth.py` — sign in, org + owner registration, refresh, logout, session listing/revocation.
  - `properties.py` — property CRUD, search/type/active filters, buildings, rooms, beds, and bed availability rollups.
  - `tenants.py` & `admissions.py` — tenant CRUD, KYC verification/document linking, admissions, bed check-in/transfer/notice/check-out, tenancy history events.
  - `rent.py` & `billing.py` — scoped rent rules (`property` / `room` / `bed` precedence), rent agreements, deposit collect/deduct/refund ledger, batch invoice generation, late fines, payments, sequential receipts, UPI QR intent/SVG generation, and mock resident checkout.
  - `operations.py` — maintenance tickets, work-log activities, SLA due dates, ticket comments, notices, staff CRUD, permission catalogue, cross-property staff access grants, daily attendance, meal planner, and meal RSVP/headcounts.
  - `visitors.py` — walk-in check-in, scheduled expected passes, admit/check-out/cancel/deny transitions, blacklist toggling, visitor activity logs, and resident-scoped visitor history.
  - `notifications.py` — audience fan-out (`all`, `property`, `room`, `tenant`), automatic event notifications, reminder runs, personal inbox read/mark-all-read/delete endpoints.
  - `finance.py` — expenses (including recurring bills & mark paid), monthly cashflow summary, electricity/water utility readings, and asset inventory.
  - `documents.py`, `dashboard.py`, & `reports.py` — file upload handling, dashboard KPIs/trends/forecasts/dues aging, and 3-area analytics (`occupancy`, `collections`, `residents`).
- **Database, Alembic & Seed Data:** SQLAlchemy schema (`Base.metadata.create_all()` on dev startup), Alembic revisions in [`backend/alembic/versions/`](./backend/alembic/versions/), deterministic demo seed script, and 14 backend pytest suites (176 test functions documented in [docs/features.md](./docs/features.md)).

#### Shared Dart Package (`packages/pgms_core/`)
- Shared Dio `ApiClient` with bearer token injection and refresh-token retry, `TokenStore` via `flutter_secure_storage`, strongly typed models, domain repositories, and reusable UI widgets (`MoneyText`, `SectionCard`, `StatusChip`, `LoadingState`, `ErrorState`, `EmptyState`, `InitialsAvatar`).

#### Admin Console (`apps/admin_app/`)
- **Shell & Access Control:** `AuthBloc` session restore/login/org registration, `WorkspaceBloc` global multi-property switcher, responsive 5-tab `AdminShell` (`NavigationBar` / `NavigationRail`), and 10 capability tokens gating tabs and `MoreScreen` modules.
- **Dashboard & Analytics:** Financial and operational KPI cards, 6-month occupancy & revenue line charts (`fl_chart`), 3-month revenue forecast, dues aging, churn reasons, property breakdown bars, and deep-dive 3-tab `ReportsScreen` (`Occupancy`, `Collections`, `Residents`).
- **Portfolio & Residents:** Property/building/room/bed management with color-coded bed map, 3-step resident onboarding wizard, KYC image uploads & verification toggle, full admission/check-in/transfer/notice/check-out lifecycle, tenancy timeline, rent agreements, and deposit ledger.
- **Billing, Operations & Governance:** Monthly invoice generation, late-fine engine, payment recording, scannable UPI QR & receipt viewer, rent rules editor, priority-sorted maintenance tickets with SLA badges & work logs, visitor front-desk board & pass workflow, notice board with scheduling/pinning, staff inbox, meal planner with RSVP roster, staff directory with role/permission editor, cross-property grants & daily attendance, expenses/utilities/assets, org/record `ActivityLogScreen`, and `SettingsScreen` session revocation.
- **Tests:** 19 widget/screen tests in [`apps/admin_app/test/`](./apps/admin_app/test/).

#### Resident App (`apps/tenant_app/`)
- **Shell & Parallel Snapshot:** `AuthBloc` sign-in/restore and 5-tab `TenantShell` (`Home`, `Payments`, `Requests`, `Notices`, `Profile`) powered by `ResidentBloc` loading 6 resident endpoints in parallel.
- **Self-Service Journeys:** `HomeScreen` dues hero card, upcoming meal RSVP prompt, quick actions, stay/requests/notice summaries; `LedgerScreen` + `PayRentSheet` for invoice line-item inspection, partial/full mock checkout (`upi`, `card`, `netbanking`), receipt view, and payment history; `TicketsScreen` + `TicketForm` with gallery photo upload and comment timeline; `NotificationsScreen` notice board + personal inbox with unread filter & swipe-to-delete; `MealsScreen` daily menu with join/skip/clear RSVP and cutoff lock; `ProfileScreen` + `MyVisitorsCard` with stay info, read-only KYC/agreement summary, emergency callout, room visitor history, and confirmed sign-out.
- **Tests:** 12 widget tests in [`apps/tenant_app/test/`](./apps/tenant_app/test/) and Patrol E2E test in [`apps/tenant_app/patrol_test/`](./apps/tenant_app/patrol_test/).

#### Scripts & Reference Docs (`scripts/`, `docs/`)
- Added [`scripts/start-backend.sh`](./scripts/start-backend.sh) with `--reset` database re-seed support.
- Added reference documentation: [`docs/getting-started.md`](./docs/getting-started.md), [`docs/features.md`](./docs/features.md), [`docs/api.md`](./docs/api.md), [`docs/architecture.md`](./docs/architecture.md), and [`docs/backend-architecture.md`](./docs/backend-architecture.md).

### Known Limitations
- Simulated payment gateway (`MockGateway`), JSON-only payment receipts, in-app-only reminders, dev `Base.metadata.create_all()` startup schema creation, and partial backend permission checks are documented in [docs/features.md](./docs/features.md) and scheduled for hardening in [docs/production-readiness-checklist.md](./docs/production-readiness-checklist.md).
