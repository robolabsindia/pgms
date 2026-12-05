# PGMS Console (`apps/admin_app`) — E2E Automation Task Plan

> Feature-by-feature QA automation matrix and execution guide for [`apps/admin_app/patrol_test/`](../apps/admin_app/patrol_test/), grounded in [user-journeys.md](./user-journeys.md) and `backend/app/db/seed.py`.

---

## 1. Prerequisites & Running Tests

1. **Start a clean seeded backend:**
   ```bash
   ./scripts/start-backend.sh --reset
   ```
   - Android emulator reaches host at `http://10.0.2.2:8000/api/v1`.
   - iOS simulator / macOS / web reaches host at `http://127.0.0.1:8000/api/v1`.
   - Physical devices require `--dart-define=PGMS_API_BASE_URL=http://<LAN-IP>:8000/api/v1`.

2. **Run a single feature suite (verify one by one):**
   ```bash
   cd apps/admin_app
   ~/.pub-cache/bin/patrol test -t patrol_test/auth_and_dashboard_test.dart
   ~/.pub-cache/bin/patrol test -t patrol_test/properties_rooms_test.dart
   ~/.pub-cache/bin/patrol test -t patrol_test/tenants_lifecycle_test.dart
   ~/.pub-cache/bin/patrol test -t patrol_test/billing_payments_test.dart
   ~/.pub-cache/bin/patrol test -t patrol_test/operations_test.dart
   ~/.pub-cache/bin/patrol test -t patrol_test/finance_reports_settings_test.dart
   ```

3. **Run the complete Admin Console Patrol suite:**
   ```bash
   cd apps/admin_app
   ~/.pub-cache/bin/patrol test
   ```

> **Note on test isolation:** Each file signs in cleanly (`signInAsOwner`) and asserts against deterministic seeded entities (`Sunrise Residency`, `Lakeview PG`, `Aarav Sharma`, `Ravi Menon`, `Lakshmi Devi`) or creates timestamp-unique test records so suites can be executed individually or back-to-back. Reset the backend (`--reset`) between full regression passes.

---

## 2. Automation Task Checklist (Verify Feature by Feature)

### AT-01 · Auth, Dashboard & Property Scope
**Patrol File:** [`auth_and_dashboard_test.dart`](../apps/admin_app/patrol_test/auth_and_dashboard_test.dart)  
**Journey:** [Journey A](./user-journeys.md#journey-a-authentication-organisation-setup--session-lifecycle)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-01.1 | Empty login validation & owner sign-in | Verify empty fields on launch → tap `Sign in` to check validators → enter `owner@pgms.dev` / `owner123` → tap `Sign in` | Validator messages appear; authenticates and opens `Dashboard` | [ ] |
| AT-01.2 | Dashboard KPIs, trends & refresh | Wait for KPIs/trends → tap header `Refresh` icon | Renders `Occupancy`, `Occupancy trend`, `Revenue trend`, `Revenue forecast`, `Outstanding dues` without error | [ ] |
| AT-01.3 | Global property scope switcher | Open `Switch property` menu → select `Lakeview PG` → switch to `All properties` → restore `Sunrise Residency` | Scope label updates cleanly and reloads dashboard metrics | [ ] |

---

### AT-02 · Portfolio Setup (Properties, Buildings, Rooms & Beds)
**Patrol File:** [`properties_rooms_test.dart`](../apps/admin_app/patrol_test/properties_rooms_test.dart)  
**Journey:** [Journey B](./user-journeys.md#journey-b-portfolio-setup-properties--buildings--rooms--beds)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-02.1 | Rooms bed map & synchronous refresh | Switch to `Rooms` tab → assert seeded `Room 101` → tap `Refresh` | Rooms load on `Sunrise Residency`; refresh completes with zero `setState` errors | [ ] |
| AT-02.2 | Create room & auto-generate beds | Tap `Add room` → fill room number (`E2E-...`), floor (`3`), base rent (`11500`), beds (`2`) → tap `Create room` | Newly created room number and beds (`-A`, `-B`) appear in the room list | [ ] |
| AT-02.3 | Add additional bed to existing room | Tap `+ Bed` chip on created room → confirm `Add` in dialog | Third bed (`-C`) appears under the room | [ ] |
| AT-02.4 | Properties & Buildings directory | Open `More → Properties` → search `Sunrise` → open overflow menu → `Manage buildings` | `Sunrise Residency` shown; `Buildings` screen displays `Sunrise Block A` and availability banner | [ ] |

---

### AT-03 · Tenants, 3-Step Onboarding & Lifecycle
**Patrol File:** [`tenants_lifecycle_test.dart`](../apps/admin_app/patrol_test/tenants_lifecycle_test.dart)  
**Journey:** [Journey C](./user-journeys.md#journey-c-resident-onboarding--tenancy-lifecycle)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-03.1 | Tenant search & status filters | Open `Tenants` tab → assert `Aarav Sharma` → tap `Active` chip | Displays `Aarav Sharma` under `Active` filter | [ ] |
| AT-03.2 | 3-step onboarding wizard | Tap `Onboard` FAB → fill Step 1 (`Details`) → `Continue` → fill Step 2 (`KYC & emergency`) → `Continue` → tap `Finish` on Step 3 | New tenant appears in `Tenants` list | [ ] |
| AT-03.3 | Tenant detail, history, agreement & deposit | Open `Aarav Sharma` detail → scroll cards | Shows `Tenancy` (`Check out`, `Transfer`, `Notice`), `Rent agreement`, and `Security deposit` | [ ] |

---

### AT-04 · Billing, Rent Rules, Payments & UPI QR
**Patrol File:** [`billing_payments_test.dart`](../apps/admin_app/patrol_test/billing_payments_test.dart)  
**Journey:** [Journey D](./user-journeys.md#journey-d-monthly-billing-rent-rules-payments-upi-qr--reminders)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-04.1 | Billing summary & status filter chips | Open `Billing` tab → verify `Billed` / `Collected` / `Outstanding` → tap `Paid`, `Partial`, `Issued` (or `All`) chips | List updates cleanly per selected status filter | [ ] |
| AT-04.2 | Invoice breakdown, UPI QR & Payment recording | Open first invoice → assert `Line items` & `Payments` → tap `Scan to pay (UPI)` (if payable) → close → tap `Record payment` → submit cash payment | UPI QR modal opens; payment saves and updates `Payments` section with `Receipt` icon | [ ] |
| AT-04.3 | Payment receipt sheet | Tap `Receipt` icon on recorded payment | Receipt sheet renders `Payment receipt` and `Copy receipt text` | [ ] |
| AT-04.4 | Scoped rent rules screen | On `Billing` tab, open `Billing actions` menu → tap `Rent rules` | Opens `Rent rules` listing baseline `Property`, `Room`, and `Bed` rules | [ ] |

---

### AT-05 · Operations (Maintenance, Visitors, Notices, Meals & Staff)
**Patrol File:** [`operations_test.dart`](../apps/admin_app/patrol_test/operations_test.dart)  
**Journeys:** [Journeys E, F, G, H, I](./user-journeys.md#2-user-journeys)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-05.1 | Maintenance tickets & work log | Open `More → Maintenance tickets` → open `Leaking tap in bathroom` → post a work-log comment (`Post`) | Ticket detail renders `Update status` & `Work log` and saves new comment | [ ] |
| AT-05.2 | Front-desk visitor check-in & check-out | Open `More → Visitors` → tap `Check in` FAB → enter visitor name & tap `Check in now` → open visitor detail → tap `Check out` and confirm | Visitor appears under `On site`, then transitions out on check-out | [ ] |
| AT-05.3 | Notice board compose & publish | Open `More → Notice board` → tap `New notice` FAB → enter title & message → tap `Publish notice` | Published notice appears in the notice board list | [ ] |
| AT-05.4 | Meal planner & RSVP roster | Open `More → Meal planner` → tap `Add meal` FAB → enter title & menu → tap `Publish meal` → open `Who is coming` on seeded meal | New meal appears in day schedule and roster sheet opens | [ ] |
| AT-05.5 | Staff directory & daily attendance | Open `More → Staff & attendance` → assert `Lakshmi Devi` & `Active team` KPI → tap `Present` chip | Attendance chip selects cleanly without error | [ ] |

---

### AT-06 · Finance, Reports, Inbox, Audit Log, Settings & Sign-Out
**Patrol File:** [`finance_reports_settings_test.dart`](../apps/admin_app/patrol_test/finance_reports_settings_test.dart)  
**Journeys:** [Journeys G, J, K](./user-journeys.md#2-user-journeys)

| ID | Feature / Scenario | Steps Automated | Expected Assertion | Status |
|---|---|---|---|---|
| AT-06.1 | Expenses CRUD & Expense Summary | Open `More → Expenses` → tap `Add expense` → enter amount & description → `Save expense` → tap `Summary` tooltip | New expense appears; `Expense summary` renders `Income vs expenses` & `By category` | [ ] |
| AT-06.2 | Utilities meter reading | Open `More → Utilities` → tap `Add reading` → enter units (`120`) & rate (`8`) → `Save reading` | New reading renders with calculated amount | [ ] |
| AT-06.3 | Asset register | Open `More → Assets` → tap `Add asset` → enter name, quantity (`2`), unit value (`4500`) → `Save asset` | Asset appears in list and KPI totals update | [ ] |
| AT-06.4 | Deep-dive 3-tab Reports | Open `More → Reports` → verify `Occupancy` → tap `Collections` → tap `Residents` | `Occupancy`, `Collection trend`, and `Resident snapshot` render across all 3 tabs | [ ] |
| AT-06.5 | Staff inbox & Activity audit log | Open `More → My inbox` → navigate back → open `More → Activity log` → tap `Created` filter chip | Inbox opens cleanly; activity trail filters by `POST` verb | [ ] |
| AT-06.6 | App settings, sessions & sign out | Open `More → App settings` → assert `Active sessions` & `Ravi Menon` → navigate back → tap `Sign out` and confirm | Returns to empty `LoginScreen` (`Sign in` visible) | [ ] |

---

## 3. Maintenance & CI Guidelines

- When adding a new Admin Console screen, drawer/sheet, or tab in `apps/admin_app/lib/`, add a corresponding `AT-XX.Y` row above and an assertion block in `apps/admin_app/patrol_test/`.
- Whenever running a manual or CI Patrol pass, check off verified rows above and note target platform (Android emulator API / iOS simulator version) in PR descriptions.
