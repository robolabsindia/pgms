# PGMS — Production-Readiness Task List (Admin App, Tenant App & Platform)

> Actionable engineering checklist to take **PGMS Console (`apps/admin_app`)**, **PGMS Resident (`apps/tenant_app`)**, shared **`pgms_core`**, and **`backend`** from MVP+ to production-grade, mapped to [user-journeys.md](./user-journeys.md).

---

## Priority Legend

| Priority | Meaning |
|---|---|
| **P0 — Blocker** | Security, data-loss, crash, or release-build blockers; must be resolved before any real users or app-store release. |
| **P1 — Core Hardening** | Reliability, real payment/notification channels, automation, and operational completeness required for live PG operations. |
| **P2 — Scale & Polish** | Performance at scale, UX refinements, observability, and automated integration coverage. |

---

## P0 — Security, Auth, Storage & Release Blockers

### 1. Secrets, Environment & Network Security (Journeys A, L & All Journeys)
- [ ] **Replace dev JWT secret & wildcard CORS** in [backend/app/core/config.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/core/config.py): fail startup if `PGMS_SECRET_KEY` is the default `"dev-secret-change-me-in-production"`, and restrict `PGMS_CORS_ORIGINS` to explicit production origins.
- [x] **Remove demo credential pre-fill & hint box in release builds** in [admin_app/lib/screens/login_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/login_screen.dart) (`owner@pgms.dev` / `owner123`) and [tenant_app/lib/screens/login_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/screens/login_screen.dart) (`aarav@example.com` / `tenant123`) — done in branch `Login-Page-Fix`: removed pre-filled controllers, demo credential hint boxes, and tenant autofill hints, so both login screens always start with empty fields. Demo credentials for local development remain documented in `docs/README.md`.
- [ ] **Enforce HTTPS & explicit environment config** in [admin_app/lib/config.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/config.dart) and [tenant_app/lib/config.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/config.dart): require `PGMS_API_BASE_URL` (HTTPS) for release flavors and block accidental `http://127.0.0.1` / `10.0.2.2` fallbacks in release mode.
- [ ] **Add `INTERNET` permission & app branding to Android manifests** in [admin_app AndroidManifest.xml](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/android/app/src/main/AndroidManifest.xml) (`android:label="PGMS Console"`) and [tenant_app AndroidManifest.xml](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/android/app/src/main/AndroidManifest.xml) (`android:label="PGMS Resident"`): add `<uses-permission android:name="android.permission.INTERNET" />` (missing from both `main/AndroidManifest.xml` files, which breaks release network calls).
- [ ] **Add iOS usage descriptions & display names** in [admin_app Info.plist](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/ios/Runner/Info.plist) (`PGMS Console`) and [tenant_app Info.plist](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/ios/Runner/Info.plist) (`PGMS Resident`): add `NSPhotoLibraryUsageDescription` and `NSCameraUsageDescription` (required by `image_picker` in Journeys C, E, F, J, and O to prevent iOS runtime crashes).
- [ ] **Configure Android & iOS release signing / app IDs** in [admin_app build.gradle.kts](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/android/app/build.gradle.kts), [tenant_app build.gradle.kts](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/android/app/build.gradle.kts), and Xcode projects: replace `signingConfigs.getByName("debug")` on release builds with keystore/CI secrets, finalize `applicationId` / bundle IDs, and verify release R8/ProGuard rules.

### 2. Authentication, Password Hygiene & Token Concurrency (Journeys A, C, I, K)
- [ ] **Add single-flight refresh lock in `ApiClient`** ([api_client.dart](file:///Users/manimarankv/Desktop/projects/pgms/packages/pgms_core/lib/src/api/api_client.dart)): share one in-flight `Completer<bool>` across concurrent `401` responses in `_tryRefresh()` so parallel calls (e.g., `Dashboard`, `Reports`, `TenantDetail`) do not replay a rotated refresh token and force an unexpected sign-out.
- [ ] **Eliminate hardcoded default passwords (`tenant123` / `staff123`)** in [tenant_form.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/tenants/tenant_form.dart) and [staff_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/operations/staff_screen.dart): replace with email/SMS invite links, OTP onboarding, or generated one-time passwords with forced password reset on first sign-in.
- [ ] **Implement self-service password reset & change-password flows** (backend + `LoginScreen` / `SettingsScreen`): forgot-password token/OTP via email/SMS and authenticated password change.
- [ ] **Add brute-force protection & rate limiting** on `/auth/login`, `/auth/register`, and `/auth/refresh`.

### 3. Authorization & Sensitive Document Protection (Journeys C, E, F, I, J)
- [ ] **Enforce capability tokens across all backend routers** (noted as partial in [features.md](file:///Users/manimarankv/Desktop/projects/pgms/docs/features.md)): apply `PermissionCatalogue` dependency checks on properties, rooms, tenants, billing, expenses, utilities, assets, tickets, notices, visitors, meals, and reports—not just `staff.py`—so UI hiding in `AdminShell`/`MoreScreen` is backed by server enforcement.
- [ ] **Remove public unauthenticated `/uploads` mount** in [main.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/main.py) and migrate [storage.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/services/storage.py) from `LocalStorage` (`./uploads`) to private cloud object storage (S3 / GCS / R2) served via **authenticated proxy or short-lived signed URLs** (protecting KYC IDs, tenant/visitor photos, and expense bills).

### 4. Production Database & Migrations
- [ ] **Switch from SQLite to managed PostgreSQL** in [config.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/core/config.py) with connection pooling and automated backups.
- [ ] **Standardize schema changes on Alembic migrations**: remove reliance on `Base.metadata.create_all()` in [main.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/main.py) (`lifespan`) for production, audit existing `alembic/versions/` against all current SQLAlchemy models, and run `alembic upgrade head` in deployment pipelines.

---

## P1 — Core Production Hardening (Payments, Automation & Operations)

### 5. Real Payments, Per-Property UPI & Financial Integrity (Journeys D, N)
- [ ] **Replace `MockGateway` with a live Payment Gateway** behind `PaymentGateway` in [payments.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/services/payments.py) and [pay_rent_sheet.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/screens/billing/pay_rent_sheet.dart) (e.g., Razorpay / Cashfree / Stripe), including server-side webhook signature verification, idempotency keys, and refund reconciliation.
- [ ] **Move UPI VPA & payee details from global `.env` to per-organization / per-property settings** ([config.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/core/config.py), [upi.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/services/upi.py)): allow each PG/property to configure its own `upi_vpa` and `upi_payee_name` in `PropertiesScreen`.
- [ ] **Add PDF receipt & tax-invoice generation** (`admin_app` `InvoiceDetailScreen` / `invoice_sheets.dart`, `tenant_app` [ledger_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/screens/billing/ledger_screen.dart), and backend): generate downloadable/shareable PDF payment receipts (and GST-compliant invoices if required) instead of copy-text JSON only.
- [ ] **Wire `RentAgreement.escalation_percent` into billing/renewal logic** (or add scheduled rent revision reminders/workflows) so stored escalation terms are actionable rather than informational only.
- [ ] **Add room/tenant allocation to Utility Readings UI** in [utilities_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/finance/utilities_screen.dart) (`_UtilitySheet`): expose optional room/building selection and meter start/end readings so electricity/water splits flow cleanly into monthly invoices.

### 6. Scheduled Jobs & External Notification Channels (Journeys D, F, G, H)
- [ ] **Automate recurring billing & reminder runs**: schedule background jobs (worker/cron) for monthly invoice generation, late-fee application after `fine_grace_days`, due/overdue rent reminders, move-out reminders, and recurring expenses—removing sole reliance on manual triggers in `InvoicesScreen` / `ExpensesScreen`.
- [ ] **Add external notification delivery beyond in-app inbox**: integrate FCM/APNs push notifications (for staff ticket assignments, urgent complaints, visitor alerts) and WhatsApp/SMS/Email delivery for rent reminders, receipts, and emergency notices.
- [ ] **Complete `NoticeSheet` targeting options**: expose room-level and individual-tenant targeting in `NoticesScreen` (`_NoticeSheet` currently only shows `all` and `property`, even though the backend supports `room` and `tenant`).
- [ ] **Add a live unread badge to `My inbox`** in `MoreScreen` / `AdminShell` so staff notice new alerts without opening the screen.

### 7. Tenant Onboarding & Lifecycle Completeness (Journey C)
- [ ] **Support `Admission` cancellation in the UI** (`TenantDetailScreen`): expose `POST /admissions/{id}/cancel` (currently API-only per [features.md](file:///Users/manimarankv/Desktop/projects/pgms/docs/features.md)) for no-shows before check-in.
- [ ] **Support deposit refund settlement directly in the Check-Out dialog** (`TenantDetailScreen._checkOut`): allow specifying `deposit_refund` / deductions during check-out in one guided step instead of requiring a separate action on `TenancyDepositCard`.
- [ ] **Add KYC document viewing/downloading for PDFs** (`TenantDetailScreen._DocumentPreview`): `Image.network` currently fails for `.pdf` uploads even though the backend accepts `.pdf` (`ALLOWED_SUFFIXES` in `storage.py`).
- [ ] **Add input validation on forms across sheets** (`_PropertySheet`, `_ExpenseSheet`, `_MealSheet`, `_StaffSheet`, `_NoticeSheet`): convert plain `TextField`s to `TextFormField`s with field-level validation (phone format, email format, positive numbers, date ranges).

### 8. Staff Operations, Ticket Assignment & Resident Self-Service Gaps (Journeys E, I, O, R)
- [ ] **Add staff assignment picker in `TicketDetailScreen`** ([ticket_detail_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/operations/ticket_detail_screen.dart)): the card renders `ticket.assignedToName`, but there is no UI control to assign or reassign a ticket to a staff member (`_update` only sends status, priority, cost, and resolution notes).
- [ ] **Add historical attendance view & payroll disbursement tracking in `StaffScreen`** ([staff_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/admin_app/lib/screens/operations/staff_screen.dart)): `_day` is fixed to `DateTime.now()` (no date stepper for past days or monthly attendance sheets), and monthly salary is only summed as a KPI rather than linked to recorded salary payouts/payslips.
- [ ] **Surface photo upload errors & retry in resident `TicketForm`** ([ticket_form.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/screens/support/ticket_form.dart)): currently, if photo upload fails after ticket creation, the error is swallowed; inform the resident or allow re-attaching photos from `_TicketDetailSheet`.
- [ ] **Make resident KYC & agreement documents viewable/downloadable** in [profile_screen.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/lib/screens/profile/profile_screen.dart) (`_DocumentsCard` is currently static summary text once signed URLs/authenticated downloads are implemented in P0 #3).

### 9. Theme & Accessibility Consistency (Design System)
- [ ] **Replace remaining hardcoded status/semantic hex colors** in both `admin_app` (`dashboard_screen.dart`, `rooms_screen.dart`, `buildings_screen.dart`, `notices_screen.dart`, `meals_screen.dart`, `invoice_detail_screen.dart`, `invoice_sheets.dart`, `my_inbox_screen.dart`) and `tenant_app` (`home_screen.dart`, `notifications_screen.dart`, `tickets_screen.dart`, `pay_rent_sheet.dart`, `ledger_screen.dart`) with `AppSemanticColors.of(context)` so dark mode maintains 4.5:1+ contrast across every screen.
- [ ] **Run a full Flutter accessibility audit** (contrast, `Semantics` labels for icon-only buttons/chips, dynamic text scaling up to 200%, 48×48dp touch targets on custom `InkWell` chips like `_BedChip`).

---

## P2 — Scale, Observability, Reliability & QA

### 10. Pagination, Caching & Offline Resilience (All Journeys)
- [ ] **Add pagination (`limit`/`cursor` + infinite scroll)** across `TenantsScreen`, `InvoicesScreen`, `TicketsScreen`, `VisitorsScreen`, `ExpensesScreen`, `NoticesScreen`, and `StaffScreen` in `admin_app`, plus `LedgerScreen` and `TicketsScreen` in `tenant_app` (currently only `ActivityLogScreen` paginates).
- [ ] **Add debounce on search inputs** (`TenantsScreen`, `PropertiesScreen`, `VisitorsScreen`) and add search bars to `InvoicesScreen` and `TicketsScreen`.
- [ ] **Add connectivity awareness & pull-to-refresh consistency** across detail/report screens, plus graceful retry/offline banners.
- [ ] **Add CSV / Excel export** for `ReportsScreen`, `InvoicesScreen`, `ExpensesScreen`, and `ActivityLogScreen` for owner accounting and tax filing.

### 11. Observability, Health Checks & CI/CD
- [ ] **Upgrade `/health` to include DB & storage readiness checks** (`/health/live`, `/health/ready`) in [main.py](file:///Users/manimarankv/Desktop/projects/pgms/backend/app/main.py).
- [ ] **Add structured logging, request IDs, and error monitoring** (e.g., Sentry / Crashlytics) across FastAPI, `admin_app`, and `tenant_app`.
- [ ] **Set up CI/CD pipelines**: automated `pytest`, `alembic check`, `flutter analyze`, `flutter test`, and signed build artifacts for Android/iOS.

### 12. End-to-End Integration Testing
- [x] **Populate `apps/admin_app/patrol_test/`** with feature-by-feature Patrol E2E suites (`auth_and_dashboard_test.dart` through `finance_reports_settings_test.dart`) mapped in [admin-automation-tasks.md](./admin-automation-tasks.md).
- [ ] **Wire `apps/admin_app/patrol_test/` and `apps/tenant_app/patrol_test/` ([tenant_journey_test.dart](file:///Users/manimarankv/Desktop/projects/pgms/apps/tenant_app/patrol_test/tenant_journey_test.dart)) into CI** against a seeded test backend (including Transfer/Check-out & Staff Permission E2E variants).
- [ ] **Add role-specific widget & API tests** verifying restricted staff (`guard`, `cook`, `warden`) cannot see or invoke unauthorized admin endpoints or UI actions.
