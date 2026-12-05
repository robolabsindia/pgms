# PGMS — Features & User Journeys

> **Scope:** Complete feature inventory and end-to-end user journeys for both PGMS Flutter applications, grounded in the implemented screens, BLoCs, and shared `pgms_core` models.
>
> - **Part 1:** Admin Application (`apps/admin_app` — **PGMS Console**)
> - **Part 2:** Tenant Application (`apps/tenant_app` — **PGMS Resident**)

---

## Table of Contents

- [Part 1: Admin Application (`PGMS Console`)](#part-1-admin-application-pgms-console)
  - [1. App Shell, Property Scoping & Access Control](#1-app-shell-property-scoping--access-control)
  - [2. User Journeys](#2-user-journeys)
    - [Journey A: Authentication, Organisation Setup & Session Lifecycle](#journey-a-authentication-organisation-setup--session-lifecycle)
    - [Journey B: Portfolio Setup (Properties → Buildings → Rooms → Beds)](#journey-b-portfolio-setup-properties--buildings--rooms--beds)
    - [Journey C: Resident Onboarding & Tenancy Lifecycle](#journey-c-resident-onboarding--tenancy-lifecycle)
    - [Journey D: Monthly Billing, Rent Rules, Payments, UPI QR & Reminders](#journey-d-monthly-billing-rent-rules-payments-upi-qr--reminders)
    - [Journey E: Maintenance Tickets, Work Logs, Costs & SLA](#journey-e-maintenance-tickets-work-logs-costs--sla)
    - [Journey F: Front-Desk Visitor Management](#journey-f-front-desk-visitor-management)
    - [Journey G: Notice Board & Staff Inbox](#journey-g-notice-board--staff-inbox)
    - [Journey H: Meal Planner & Kitchen Headcount](#journey-h-meal-planner--kitchen-headcount)
    - [Journey I: Staff Roster, Permissions, Property Access & Attendance](#journey-i-staff-roster-permissions-property-access--attendance)
    - [Journey J: Expenses, Utilities, Assets & Reports](#journey-j-expenses-utilities-assets--reports)
    - [Journey K: Audit Trail & Device Session Management](#journey-k-audit-trail--device-session-management)
  - [3. Complete Feature & Screen Reference](#3-complete-feature--screen-reference)
- [Part 2: Tenant Application (`PGMS Resident`)](#part-2-tenant-application-pgms-resident)
  - [4. App Shell & Resident Snapshot Architecture](#4-app-shell--resident-snapshot-architecture)
  - [5. Resident User Journeys](#5-resident-user-journeys)
    - [Journey L: Resident Authentication & Session Restore](#journey-l-resident-authentication--session-restore)
    - [Journey M: Resident Home & At-a-Glance Status](#journey-m-resident-home--at-a-glance-status)
    - [Journey N: Rent Ledger, Invoice Breakdown & Checkout Payment](#journey-n-rent-ledger-invoice-breakdown--checkout-payment)
    - [Journey O: Maintenance Requests, Photo Attachments & Updates](#journey-o-maintenance-requests-photo-attachments--updates)
    - [Journey P: Notice Board & Personal Notification Inbox](#journey-p-notice-board--personal-notification-inbox)
    - [Journey Q: Daily Meal Menu & RSVP](#journey-q-daily-meal-menu--rsvp)
    - [Journey R: Profile, Stay Summary, Visitors & Sign-Out](#journey-r-profile-stay-summary-visitors--sign-out)
  - [6. Tenant App Feature & Screen Reference](#6-tenant-app-feature--screen-reference)

---

# Part 1: Admin Application (`PGMS Console`)

`apps/admin_app` is the operations, finance, and property-management console for PG owners, managers, wardens, and operational staff. It consumes the shared `pgms_core` package (API client, repositories, models, Material 3 `AppTheme`, and shared widgets).

---

## 1. App Shell, Property Scoping & Access Control

### 1.1 Auth Gate & Responsive Navigation (`app.dart`, `admin_shell.dart`)

```mermaid
flowchart TD
    Start([App Launch]) --> AuthStarted[AuthBloc: AuthStarted]
    AuthStarted -->|Token missing / invalid| Login[LoginScreen]
    AuthStarted -->|Token valid| LoadAccess[Load MyAccess & WorkspaceBloc]
    Login -->|Sign in or Register org| LoadAccess
    LoadAccess --> Shell{Viewport Width >= 900px?}
    Shell -->|Yes| Rail[NavigationRail Layout]
    Shell -->|No| BottomBar[Bottom NavigationBar Layout]
    Rail --> Tabs
    BottomBar --> Tabs
    Tabs[Primary Tabs: Dashboard · Rooms · Tenants · Billing · More]
```

- **Primary Navigation (`AdminShell`):**
  1. **Dashboard** — always visible (`DashboardScreen`)
  2. **Rooms** — visible when user has `tenants.manage` (`RoomsScreen`)
  3. **Tenants** — visible when user has `tenants.manage` (`TenantsScreen`)
  4. **Billing** — visible when user has `rent.manage` (`InvoicesScreen`)
  5. **More** — always visible (`MoreScreen`), acting as the hub for Operations, Finance, Reports, Inbox, Properties, Audit Log, and Settings.

### 1.2 Global Property Scope (`WorkspaceBloc` & `AdminAppBar`)

- `WorkspaceBloc` loads all properties on authentication and defaults `selectedId` to the **first property** (or `null` when none exist).
- `AdminAppBar` exposes `PropertySwitcherButton` in the top app bar on primary tabs so the user can switch between **All properties** (`scopeId == null`) and any specific property.
- **Read vs. Write Scoping:**
  - Read views (`Dashboard`, `Tenants`, `Billing`, `Tickets`, `Notices`, `Visitors`, `Meals`, `Staff`, `Expenses`, `ExpenseSummary`, `Utilities`, `Assets`, `Reports`) react to `WorkspaceBloc.state.scopeId` and either aggregate across all properties or filter to the selected property.
  - Creation flows (`Add room`, `Add expense`, `Add reading`, `Add asset`, `Add staff`, `Add meal`, `New notice`, `Check in visitor`, `Generate invoices`, `Apply late fines`, `Rent rules`, `Admit` / `Transfer` bed) require a **single selected property** (prompting the user to pick one if `"All properties"` is active).

### 1.3 Role-Based Permission Gating (`PermissionCatalogue` & `MoreScreen`)

Owners implicitly hold every permission. Managers and staff are gated in both `AdminShell` and `MoreScreen` by 10 capability tokens:

| Token | Label | Controls Access To |
|---|---|---|
| `tenants.manage` | Tenants & admissions | **Rooms** tab, **Tenants** tab, onboarding, admissions, transfers, check-in/out |
| `properties.manage` | Buildings, rooms & beds | **More → Properties**, buildings, rooms, beds |
| `rent.manage` | Rent, payments & deposits | **Billing** tab, invoices, payments, rent rules, reminders, deposits |
| `expenses.manage` | Expenses & bills | **More → Expenses**, **Expense summary**, **Utilities**, **Assets** |
| `maintenance.manage` | Maintenance & complaints | **More → Maintenance tickets**, **More → Meal planner** |
| `visitors.manage` | Visitor desk | **More → Visitors** |
| `notices.manage` | Notices & announcements | **More → Notice board** |
| `staff.manage` | Staff management | **More → Staff & attendance**, **More → Activity log** |
| `reports.view` | Dashboard & reports | **More → Reports** |
| `settings.manage` | PG rules & settings | **More → App settings** |

> **Default role bundles:**
> - `manager`: all tokens except `staff.manage` and `settings.manage`
> - `staff`: `maintenance.manage`, `visitors.manage`
> - `warden`, `cook`, `cleaner`, `guard`, `maintenance`: configurable via `StaffScreen` per-member permission checkboxes and property access grants.

---

## 2. User Journeys

### Journey A: Authentication, Organisation Setup & Session Lifecycle

**Screens:** `LoginScreen`, `AdminShell`  
**Trigger:** Unauthenticated app start or expired refresh token (`ApiClient.onSessionExpired`)

1. **Restore Session:** On launch, `AuthBloc` dispatches `AuthStarted`, reads stored tokens, and validates via `/auth/me`. If missing/expired, the user lands on `LoginScreen`.
2. **Sign In (Existing Account):**
   - Form starts with empty email and password fields; no demo credentials are pre-filled or displayed in the UI.
   - User enters email & password (with show/hide toggle and inline validation: valid email, password >= 6 chars) and taps **Sign in**.
   - On success, tokens persist to `TokenStore`, `WorkspaceBloc` loads properties, and the user enters `AdminShell`.
3. **Create Organisation (New Owner Registration):**
   - User taps **New here? Create an organisation** to toggle registration mode.
   - Enters **Organisation name** (>= 2 chars), **Your full name** (>= 2 chars), **Email**, and **Password** (>= 6 chars), then taps **Create account**.
   - Registers org + owner account, signs in automatically, and opens `AdminShell`.
4. **Sign Out:** Available from **More → Sign out** or **More → App settings → Sign out** via confirmation dialog (`signOut`).

---

### Journey B: Portfolio Setup (Properties → Buildings → Rooms → Beds)

**Screens:** `PropertiesScreen`, `BuildingsScreen`, `RoomsScreen`, `room_editor.dart`

```mermaid
flowchart LR
    P[PropertiesScreen] -->|Tap card| R[RoomsScreen]
    P -->|Menu: Manage buildings| B[BuildingsScreen]
    P -->|Menu: Rent rules| RR[RentRulesScreen]
    P -->|FAB: Add property / Menu: Edit| PS[_PropertySheet]
    B -->|FAB: Add building / Edit| BS[_BuildingSheet]
    R -->|FAB: Room / Menu: Edit| RE[_RoomEditorSheet]
    R -->|Tap bed chip| BedSheet[Bed Status & Delete Sheet]
    R -->|Tap + Bed| AddBed[Add Bed Label Dialog]
```

1. **Manage Properties (`More → Properties`):**
   - Search by name, city, or code; filter by type (`All types`, `Boys`, `Girls`, `Co-living`); toggle `Include inactive`.
   - Create or edit a property via `_PropertySheet`:
     - **Identity & Type:** Property name, type (`boys` / `girls` / `co_living`), description
     - **Address & Contact:** Address, city, state, pincode, contact name/phone/email
     - **Facilities:** Multi-select amenity chips (`kAmenityOptions`)
     - **Defaults & Fines:** Rent due day (`1–28`), notice period days, fine grace days, flat late fee, percent late fee, default room occupancy type (`shared`/`single`), default max occupants (`1–20`).
   - Overflow menu on each property card: **Edit property**, **Manage buildings**, **Rent rules**, **Deactivate / Reactivate** (with confirmation; inactive properties hide from active lists without deleting rooms/tenants).
2. **Manage Buildings / Blocks (`BuildingsScreen`):**
   - Displays property-wide bed availability banner (**Total**, **Vacant**, **Occupied**, **Reserved**).
   - Filter with `Include inactive`.
   - Add/edit building blocks (`_BuildingSheet`), deactivate/reactivate, or delete empty blocks.
3. **Manage Rooms & Live Bed Map (`Rooms` tab):**
   - If `"All properties"` is selected, shows `_PropertyPicker` so the user can pick a property with one tap.
   - Displays `_SummaryBar` (**Rooms**, **Occupied**, **Vacant** + `% full` caption) and groups rooms by floor (`Ground floor`, `Floor 1`, …).
   - **Add / Edit Room (`showRoomEditor`):** Set room number, floor, type (`Shared`/`Single`), base rent (`₹`), AC toggle, and initial bed count (auto-generates labels `101-A`, `101-B`, … on create).
   - **Manage Beds:**
     - Tap `+ Bed` to add a new bed with custom label.
     - Tap any bed chip (color-coded for `occupied`, `maintenance`, `vacant`) to open the bottom sheet: **Mark Vacant**, **Mark Maintenance**, or **Delete bed**.

---

### Journey C: Resident Onboarding & Tenancy Lifecycle

**Screens:** `TenantsScreen`, `tenant_form.dart`, `TenantDetailScreen`, `tenant_lifecycle_widgets.dart`, `tenancy_finance_widgets.dart`

```mermaid
flowchart TD
    List[TenantsScreen] -->|FAB: Onboard| Step1[Step 1: Details]
    Step1 --> Step2[Step 2: KYC & Emergency]
    Step2 -->|Creates Tenant| Step3[Step 3: Assign Bed Optional]
    List -->|Tap Tenant| Detail[TenantDetailScreen]
    Detail -->|Unassigned: Admit| Admit[_AdmissionSheet]
    Detail -->|Active: Check in| CheckIn[Record Check-in]
    Detail -->|Active: Transfer| Transfer[_TransferSheet]
    Detail -->|Active: Notice| Notice[DatePicker: Expected Move-out]
    Detail -->|Active: Check out| CheckOut[Confirm Check-out & Free Bed]
    Detail -->|KYC Card| Kyc[Upload ID / Photo & Verify Toggle]
    Detail -->|Finance Cards| Finance[Rent Agreement & Security Deposit Ledger]
```

1. **Search & Filter Tenants (`Tenants` tab):**
   - Search by name, email, or phone; filter by status chips (`All`, `Active`, `Moved out`, `Inactive`).
   - Each tile shows initials avatar, KYC verified badge, room/property location (or moved-out date / unassigned), status chip, and monthly rent.
2. **3-Step Onboarding Wizard (`Onboard` FAB → `showTenantForm`):**
   - **Step 1 — Details:** Full name, email, phone, initial resident app password (default `tenant123`), occupation, permanent address.
   - **Step 2 — KYC & Emergency:** ID type (default `Aadhaar`), ID number, emergency contact name, phone, and relation. Submitting Step 2 creates the tenant record.
   - **Step 3 — Assign a Bed (Optional):** Pick from vacant beds in the currently scoped property, set monthly rent (auto-fills from room base rent), security deposit, and move-in date, then tap **Finish**.
3. **Tenant Profile & Lifecycle Actions (`TenantDetailScreen`):**
   - **Admit (when unassigned):** Opens `_AdmissionSheet` (requires single property scope) to pick from `availableBeds`, auto-populate resolved rent, specify deposit amount, deposit collected now, move-in date, and notes.
   - **Check in:** Marks active tenancy as checked in (`checkIn`).
   - **Transfer Bed:** Opens `_TransferSheet` (requires single property scope) to pick a vacant target bed, effective date, optional revised rent, and transfer reason.
   - **Give Notice:** Opens date picker for expected move-out date and records move-out notice (`giveNotice`).
   - **Check out:** Confirmation dialog frees the bed and moves the tenant out (`checkOut`).
   - **Edit Details:** Opens `_TenantEditSheet` to update profile, KYC fields, and emergency contact.
4. **KYC Verification & Document Uploads (`TenantDetailScreen`):**
   - Pick images from gallery (`ImagePicker`) to **Upload/Replace ID** and **Add/Replace Photo**, previewed inline.
   - Toggle **Verify / Unverify** KYC status.
5. **Tenancy History, Rent Agreement & Security Deposit (`TenancyHistoryCard`, `TenancyFinanceCards`):**
   - **History Card:** Shows chronological timeline events (`Admitted`, `Checked in`, `Transferred`, `Notice given`, `Checked out`, `Rent revised`) and past/present tenancies.
   - **Rent Agreement Card:** View active agreed rent, due day, effective window, escalation %, and notes, or tap **Set up / Edit** to override default rent rules for the tenancy.
   - **Security Deposit Card:** View Collected / Deducted / Refunded / Balance summary; record **Collect** or **Deduct** entries with reason via `_DepositSheet`, or trigger full **Refund** with confirmation.

---

### Journey D: Monthly Billing, Rent Rules, Payments, UPI QR & Reminders

**Screens:** `InvoicesScreen`, `RentRulesScreen`, `InvoiceDetailScreen`, `invoice_sheets.dart`

1. **Configure Rent Rules (`Billing → menu → Rent rules` or `Properties → menu → Rent rules`):**
   - View rules grouped by **Property default**, **Room overrides**, **Bed overrides**, and **Inactive**.
   - Create/edit rules (`_RentRuleSheet`) with scope (`property`, `room`, `bed`), monthly amount, due day, effective dates, and notes; or deactivate rules.
   - Rent resolution precedence displayed in-app: `tenancy agreement → bed rule → room rule → property rule → bed override → room base rent`.
2. **Monthly Billing Operations (`Billing` tab):**
   - Select billing month via calendar picker (`ActionChip`, defaults to current month) and filter by status (`All`, `Issued`, `Partial`, `Overdue`, `Paid`, `Void`).
   - Summary bar aggregates **Billed**, **Collected**, and **Outstanding** amounts (excluding void invoices).
   - Top-right `PopupMenuButton` actions:
     - **Generate invoices** (requires single property scope): creates invoices for the selected `YYYY-MM` period and reports created vs skipped count.
     - **Apply late fines** (requires single property scope): confirms and applies flat/percent fines to overdue invoices past the property's grace period.
     - **Run reminders**: triggers the org-wide reminder engine for due/overdue invoices and move-out reminders.
     - **Rent rules**: opens `RentRulesScreen` for the selected property.
3. **Invoice Actions & Payment Collection (`InvoiceDetailScreen` & `invoice_sheets.dart`):**
   - View tenant/room header, status, Total / Paid / Balance breakdown, issue & due dates, itemized lines (subtotal, fines, discounts, total), recorded payments, and invoice notes.
   - **Record Payment (`_PaymentSheet`):** Enter amount (pre-filled with remaining balance), choose method (`Cash`, `UPI`, `Bank transfer`, `Card`), optional reference, and save.
   - **Scan to Pay (`showUpiQrSheet`):** Renders scannable UPI QR (`Image.memory`), displays payee VPA & amount, and lets staff **Copy UPI link** to share with the resident.
   - **Payment Receipt (`showReceiptSheet`):** Tapping the receipt icon on any payment opens the formatted receipt (`RCPT-YYYYMM-####`) with **Copy receipt text**.
   - **Send Payment Reminder:** Sends an individual reminder notification for the invoice (handles 409 if already reminded today).
   - **Void Invoice:** Available when `amountPaid == 0` and not already void, behind confirmation dialog.

---

### Journey E: Maintenance Tickets, Work Logs, Costs & SLA

**Screens:** `TicketsScreen`, `TicketDetailScreen`

1. **Triage Ticket Board (`More → Maintenance tickets`):**
   - Filter by status (`All`, `Open`, `In progress`, `Resolved`, `Closed`).
   - Tickets auto-sort by priority (`urgent > high > normal > low`) then newest first.
   - Cards show title, description snippet, status chip, category chip, urgent/priority chip, room number, relative time, and assigned staff name.
2. **Resolve & Log Work (`TicketDetailScreen`):**
   - **Header & Media:** Displays full description, category, priority, room, repair cost, **SLA status** (`SLA overdue` warning chip when past due, or `SLA <date>`), reporter, assignee, resolution date/notes, and attached photo.
   - **Status & Priority Controls:** One-tap `ChoiceChip` transitions for Status (`open`, `in_progress`, `resolved`, `closed`) and Priority (`low`, `normal`, `high`, `urgent`).
   - **Cost & Resolution Dialog:** Edit overall repair cost (`₹`) and resolution notes.
   - **Work Log (`_ActivitySheet`):** Log timestamped maintenance activities (`visit`, `repair`, `part`, `inspection`, `note`) with notes and cost; shows running **Logged cost** total and allows removing entries with confirmation.
   - **Comments & Photos:** Attach a photo from gallery (`ImagePicker`) and post staff comments to the ticket thread.

---

### Journey F: Front-Desk Visitor Management

**Screens:** `VisitorsScreen`, `VisitorDetailScreen`

1. **Front-Desk Board (`More → Visitors`):**
   - Search by visitor name, phone, or vehicle number; filter by pass state (`On site` default, `Expected`, `Checked out`, `All`).
   - Live counters: **On site**, **Expected**, **Left today**.
   - Quick row actions: **Admit** on expected passes, **Check out** (with confirmation) on active on-site visitors.
2. **Walk-in Check-In or Expected Pass Registration (`showVisitorSheet`):**
   - Requires single property scope.
   - Enter visitor name (`*`), phone, resident being visited (dropdown of active tenants in property, or `Not specified`), relation (`friend`, `family`, `parent`, `colleague`, `delivery`, `other`), purpose, ID number, vehicle number, and notes.
   - Toggle **Expected later**:
     - Off → **Check in now** (creates and admits immediately).
     - On → Pick expected date & time → **Register pass** (creates `expected` pass for admission on arrival).
3. **Visitor Pass Detail & Audit Trail (`VisitorDetailScreen`):**
   - Header shows resident/room being visited, pass status chip, blacklist warning badge, vehicle/ID badges, and live stay duration.
   - State transition buttons: **Check in** (if expected), **Check out** (if on site), **Cancel pass** (if expected), **Deny entry** (destructive; permanently blocks admission).
   - Additional controls: **Add / Replace photo** (gallery upload) and **Blacklist / Unblock** toggle (blacklisted visitors cannot be admitted).
   - Full chronological **Activity** log showing every action, note, timestamp, and actor.

---

### Journey G: Notice Board & Staff Inbox

**Screens:** `NoticesScreen`, `MyInboxScreen`

1. **Notice Board Management (`More → Notice board`):**
   - Filter notices by category (`All`, `general`, `rent`, `maintenance`, `rules`, `event`, `emergency`); pinned notices sort to the top; expired notices remain visible to staff with an `expired` badge.
   - **Compose / Edit (`_NoticeSheet`):** Requires single property scope for new notices. Set title, message, category, target audience (`Everyone in the PG` or `Whole property (residents only)`), optional **Publish date** (immediate or scheduled draft), optional **Expiry date**, and **Pin to top** toggle.
   - **Scheduled Drafts:** Notices with a future `publish_at` display a `scheduled` chip and an inline **Publish now** action.
   - Edit or delete existing notices (with confirmation).
2. **Staff Inbox (`More → My inbox`):**
   - Filter between `All messages` and `Unread only`; pull-to-refresh.
   - Displays kind-specific icons/tints (`rent_due`, `rent_overdue`, `payment_received`, `move_in`, `move_out`, `maintenance`, `visitor`, `admission`, `announcement`).
   - Tap any row to mark read, or tap **Mark all read** in the app bar.

---

### Journey H: Meal Planner & Kitchen Headcount

**Screens:** `MealsScreen`

1. **Day-by-Day Menu Planner (`More → Meal planner`):**
   - Step through days with `<` / `>` buttons and a **Today** shortcut.
   - Meals sort in service order (`Breakfast`, `Lunch`, `Dinner`); the day stepper stops at today (no past days).
2. **Publish / Edit / Delete Meals (`_MealSheet`):**
   - Requires single property scope for creation.
   - Configure meal type (`breakfast`, `lunch`, `dinner`), title, menu items, serve time (`serves_at`), notes, and **Publish to residents** switch (drafts stay hidden from `tenant_app`).
   - Past slots are rejected: a meal whose day or serving time has passed cannot be published or rescheduled (blank serve time falls back to 08:00 / 13:00 / 20:00 by type). Editing title/menu/notes of an older meal is still allowed.
3. **RSVP Headcounts & Roster (`_ResponsesSheet`):**
   - Each meal card shows live counts (`joining`, `skipping`, `no reply`).
   - Tap **Who is coming** to open the bottom sheet listing residents sorted by joining first, along with any dietary/meal notes they left.

---

### Journey I: Staff Roster, Permissions, Property Access & Attendance

**Screens:** `StaffScreen`

1. **Directory & Daily Attendance (`More → Staff & attendance`):**
   - Summary KPIs: **Active team** count and **Monthly payroll** total.
   - Toggle visibility of inactive staff in app bar.
   - Each staff card shows role chip, property scope chip (`All properties` / `Home property` / `N properties`), expandable effective permissions list + responsibilities, and one-tap daily attendance `ChoiceChip`s (`Present`, `Leave`, `Absent`).
2. **Add / Edit Staff & Capabilities (`_StaffSheet`):**
   - Requires single property scope when adding.
   - Fields: Full name, email (immutable on edit), phone, designation, monthly salary (`₹`), role (`Warden`, `Cook`, `Cleaner`, `Security guard`, `Maintenance`), responsibilities, joined-on date, **All properties** switch, and per-token permission checkboxes (`PermissionCatalogue.all`, auto-seeded from role defaults when role changes).
3. **Cross-Property Access Grants (`_AccessSheet`):**
   - Accessed via staff card menu → **Property access**.
   - Grant access to additional properties beyond home property, or revoke existing grants.
4. **Deactivate / Restore:**
   - Staff card menu → **Deactivate / Restore** with confirmation (preserves history while disabling or re-enabling login).

---

### Journey J: Expenses, Utilities, Assets & Reports

**Screens:** `ExpensesScreen`, `ExpenseSummaryScreen`, `UtilitiesScreen`, `AssetsScreen`, `ReportsScreen`

1. **Expenses (`More → Expenses`):**
   - Summary card shows **Total logged**, **Unpaid** total, and per-category spend chips; filter by category (`maintenance`, `salary`, `groceries`, `utilities`, `repairs`, `supplies`, `other`).
   - **Add Expense (`_ExpenseSheet`):** Requires single property scope. Set amount, category, description, optional vendor, payment method (`cash`, `upi`, `bank`, `card`, `other`), **Recurring expense** toggle (`weekly`, `monthly`, `yearly`), and spent-on date.
   - Per-expense menu: **Attach bill** (image upload), **Mark paid**, **Log next bill** (for recurring items), **Delete**.
2. **Expense Summary & Cashflow (`More → Expense summary` or `Expenses → insights icon`):**
   - Month picker (`ActionChip`/calendar icon); displays **Total**, **Paid**, **Unpaid** expenses, **Income vs expenses** (`Collected`, `Spent`, `Surplus/Shortfall`), and **By category** breakdown.
3. **Utilities (`More → Utilities`):**
   - Displays **Electricity** and **Water** KPI totals and reading list (with `billed` indicator).
   - **Add Reading (`_UtilitySheet`):** Requires single property scope; select `electricity` or `water`, enter units, rate per unit, and reading date; delete readings with confirmation.
4. **Assets (`More → Assets`):**
   - Displays total **Items** and **Book value** KPIs.
   - **Add Asset (`_AssetSheet`):** Requires single property scope; enter name, category (`furniture`, `appliance`, `electronics`, `vehicle`, `other`), quantity, condition (`good`, `fair`, `damaged`), and unit value; delete with confirmation.
5. **Deep-Dive Reports (`More → Reports`):**
   - **Occupancy tab:** Beds / Occupied / Vacant / Rate stats, Bed status mix bars, and occupancy breakdown by Property, Building, and Room.
   - **Collections tab:** Month stepper (`<` / `>`), Invoiced / Collected / Outstanding / Collection rate stats, 6-month Invoiced-vs-Collected trend, breakdowns by payment method and invoice status, and Overdue invoices list.
   - **Residents tab:** Active / Move-ins / Move-outs / KYC pending stats, Resident snapshot (average rent, average stay days, deposits held, ended tenancies), Active residents list, Status mix, Churn reasons, Upcoming move-outs (next 30 days), and Recent move-outs.

---

### Journey K: Audit Trail & Device Session Management

**Screens:** `ActivityLogScreen`, `SettingsScreen`

1. **Activity Log (`More → Activity log`):**
   - Filter audit entries by verb (`Everything`, `Created`, `Updated`, `Deleted`).
   - Displays actor summary, relative timestamp, IP address, and verb badge (`POST`, `PATCH`, `DELETE`), with paginated **Load older entries** (+100 per tap).
   - Supports record-pinned mode (`Record history`) when instantiated with `entityType` and `entityId`.
2. **App Settings & Active Sessions (`More → App settings`):**
   - Shows signed-in user card (initials, name, email, role chip).
   - **Active Sessions:** Lists rotating refresh-token sessions with device label, last-seen time, IP, and active/revoked state; supports revoking an individual device or **Sign out all devices** (revokes all sessions and signs out locally).
   - **Workspace & About:** Displays property count, active scope label, configured `AppConfig.apiBaseUrl`, and app version (`1.0.0 (MVP+)`).

---

## 3. Complete Feature & Screen Reference

| Module | Screen / File | Key Capabilities |
|---|---|---|
| **Auth** | `login_screen.dart`, `auth_bloc.dart` | Session restore, email/password login, org + owner registration, demo hints |
| **Shell & Scope** | `admin_shell.dart`, `admin_app_bar.dart`, `workspace_bloc.dart` | Permission-gated 5-tab nav (bottom bar / rail), global property switcher |
| **Dashboard** | `dashboard_screen.dart`, `charts.dart` | 6 financial KPIs, 8 inventory/ops KPIs, 6-mo occupancy & revenue line charts, 3-mo forecast, dues aging, churn reasons, property breakdown bars |
| **Properties & Buildings** | `properties_screen.dart`, `buildings_screen.dart` | Property CRUD, type/status/search filters, amenities, due day & late-fee config, activate/deactivate, building CRUD & bed availability banner |
| **Rooms & Beds** | `rooms_screen.dart`, `room_editor.dart` | Floor-grouped bed map, room CRUD, bed creation, bed status (`vacant`/`maintenance`) & deletion |
| **Tenants & Admissions** | `tenants_screen.dart`, `tenant_form.dart`, `tenant_detail_screen.dart`, `tenant_lifecycle_widgets.dart`, `tenancy_finance_widgets.dart` | Search/status filter, 3-step onboarding wizard, KYC doc/photo upload & verify toggle, admit, check-in, transfer, notice, check-out, timeline, rent agreement, deposit ledger |
| **Billing & Rent Rules** | `invoices_screen.dart`, `invoice_detail_screen.dart`, `invoice_sheets.dart`, `rent_rules_screen.dart` | Period/status filters, batch invoice generation, late fines, reminder engine, record payment, UPI QR & intent copy, receipt viewer & copy, void invoice, scoped rent rules |
| **Maintenance** | `tickets_screen.dart`, `ticket_detail_screen.dart` | Priority-sorted board, status/priority updates, SLA overdue badge, cost & resolution notes, work-log activities, photo upload, comments |
| **Visitors** | `visitors_screen.dart`, `visitor_detail_screen.dart` | Status/search board, live stats, walk-in check-in, scheduled pass registration, admit/check-out/cancel/deny, blacklist toggle, photo upload, audit logs |
| **Notices & Inbox** | `notices_screen.dart`, `my_inbox_screen.dart` | Category filters, audience targeting, scheduling, expiry, pinning, immediate publish, staff notification inbox with unread filter & mark-all-read |
| **Meal Planner** | `meals_screen.dart` | Day stepper, breakfast/lunch/dinner CRUD, draft vs published, live RSVP counts, "Who is coming" roster |
| **Staff** | `staff_screen.dart` | Active/inactive roster, payroll KPI, daily attendance (`present`/`leave`/`absent`), role & granular permission editor, cross-property access grants, deactivate/restore |
| **Finance & Inventory** | `expenses_screen.dart`, `expense_summary_screen.dart`, `utilities_screen.dart`, `assets_screen.dart` | Expense CRUD, category filter, recurring roll-forward, bill photo upload, mark paid, income-vs-expense summary, electricity/water meter readings, asset register |
| **Reports & Governance** | `reports_screen.dart`, `activity_log_screen.dart`, `settings_screen.dart` | 3-tab analytics (`Occupancy`, `Collections`, `Residents`), org/record audit log with verb filters, active session management & remote revocation |

---

# Part 2: Tenant Application (`PGMS Resident`)

`apps/tenant_app` is the self-service mobile app for PG residents. It shares the `pgms_core` API client, models, and Material 3 `AppTheme` (light & dark via `ThemeMode.system`) with the Admin Console, scoped exclusively to the signed-in resident's account and active tenancy.

---

## 4. App Shell & Resident Snapshot Architecture

### 4.1 Auth Gate, Persistent Tabs & Parallel Data Loading (`app.dart`, `tenant_shell.dart`, `resident_bloc.dart`)

```mermaid
flowchart TD
    Start([App Launch]) --> AuthStarted[AuthBloc: AuthStarted]
    AuthStarted -->|Token missing / invalid| Login[LoginScreen]
    AuthStarted -->|Token valid| LoadSnapshot[ResidentBloc: ResidentLoadRequested]
    Login -->|Sign in| LoadSnapshot
    LoadSnapshot -->|6 parallel API calls| Shell[TenantShell - 5 Tabs]
    Shell --> Home[HomeScreen]
    Shell --> Payments[LedgerScreen]
    Shell --> Requests[TicketsScreen]
    Shell --> Notices[NotificationsScreen]
    Shell --> Profile[ProfileScreen]
    Home -->|Meals Card| Meals[MealsScreen]
    Home -->|Pay now / Pay rent| Checkout[PayRentSheet]
    Payments -->|Pay invoice| Checkout
    Requests -->|New request FAB| TicketForm[TicketForm]
```

- **Navigation Structure (`TenantShell`):** 5-tab Material 3 `NavigationBar` backed by an `IndexedStack` so tab state is preserved:
  1. `Home` (`HomeScreen`) — switching back to tab `0` automatically triggers `ResidentRefreshRequested`.
  2. `Payments` (`LedgerScreen`)
  3. `Requests` (`TicketsScreen`)
  4. `Notices` (`NotificationsScreen`)
  5. `Profile` (`ProfileScreen`)
  - Signing out resets the selected tab index to `0`.
- **Unified Snapshot (`ResidentBloc`):** On load or refresh, `ResidentBloc` fetches 6 datasets in parallel via `Future.wait`:
  - Active `tenancy`, `invoices`, `tickets`, `notices`, `payments`, and `meals`.
  - Exposes derived state getters used across `HomeScreen` and `LedgerScreen`: `payable`, `outstanding`, `nextDue`, `openTickets`, `latestNotice`, `nextMeal`, and `mealsNeedingRsvp`.

---

## 5. Resident User Journeys

### Journey L: Resident Authentication & Session Restore

**Screens:** `app.dart` (`_AuthGate`), `LoginScreen`

1. **Session Restore:** On launch, `AuthBloc` checks stored credentials via `AuthStarted`. Valid tokens open `TenantShell` and dispatch `ResidentLoadRequested`; invalid/missing sessions show `LoginScreen`.
2. **Sign In (`LoginScreen`):**
   - Form starts with empty email and password fields; no demo credentials are pre-filled or displayed in the UI.
   - Includes validated email and password inputs with show/hide password toggle.
   - Displays inline error feedback if authentication fails.

---

### Journey M: Resident Home & At-a-Glance Status

**Screen:** `HomeScreen` (Entry hub to Payments, Meals, Requests, and Notices)

1. **Greeting & Refresh:** Displays a personalized greeting header and manual refresh action (plus pull-to-refresh).
2. **Dues Hero Card (`_DuesCard`):**
   - Renders an alert-tinted gradient when invoices are payable (showing `outstanding` balance, nearest `nextDue` date chip, and a **`Pay now`** button opening `showPayRentSheet`), or a success green `"All settled"` gradient when dues are zero.
3. **Upcoming Meal Card (`_MealsCard`):**
   - Surfaces `nextMeal` (type, title, serve time, menu preview) along with an indicator if `mealsNeedingRsvp` is non-zero; tapping navigates to `MealsScreen`.
4. **Quick Actions (`_QuickActions`):**
   - 4 direct shortcuts: **`Pay rent`** (switches to Payments or opens checkout), **`Raise issue`** (opens `showTicketForm`), **`Ledger`** (switches to Payments tab), and **`Notices`** (switches to Notices tab).
5. **Stay, Open Requests & Latest Notice Summary Cards:**
   - **`_StayCard`:** Summarizes room number, bed label, monthly rent, security deposit, and move-in date (or an unassigned stay message if no active tenancy exists).
   - **`_RequestsCard`:** Shows up to 2 `openTickets` with **`View all`** switching to the Requests tab.
   - **`_NoticeCard`:** Displays `latestNotice` with **`All notices`** switching to the Notices tab.

---

### Journey N: Rent Ledger, Invoice Breakdown & Checkout Payment

**Screens:** `LedgerScreen`, `PayRentSheet`

1. **Ledger Summary (`_Summary`):** Displays total **Outstanding**, **Paid to date**, and **Invoice count** across the resident's history.
2. **Invoices List & Breakdown:**
   - Lists invoices with status pills (`paid`, `partial`, `overdue`, `pending`), period dates, and an inline **`Pay`** button on payable invoices.
   - Tapping an invoice opens **`_InvoiceDetailSheet`**, displaying line items, subtotal, late fines, discounts, total, amount paid, remaining balance, and notes.
3. **Checkout Flow (`showPayRentSheet`):**
   - Supports **full or partial payments** via an editable amount field (pre-filled with balance due; validated `> 0` and `<= balance + 0.01`).
   - Select payment method (`upi`, `card`, `netbanking` via `ChoiceChip`).
   - Includes a mock-gateway notice (`billing.checkout`).
   - On submission, renders the **`_Success`** confirmation view displaying `receiptNumber`, payment method, and the updated invoice status, then refreshes `ResidentBloc`.
4. **Payment History:** Lists recorded payments below invoices with amount, payment method, timestamp, and transaction reference.

---

### Journey O: Maintenance Requests, Photo Attachments & Updates

**Screens:** `TicketsScreen`, `TicketForm`

1. **Requests Board (`TicketsScreen`):**
   - Displays all resident-submitted tickets sorted newest first, with pull-to-refresh and a **`New request`** FAB.
2. **Create Request (`showTicketForm`):**
   - Requires an active tenancy (`tenancy != null`).
   - Inputs: **Title** (3–160 characters), **Details**, **Category** (`general`, `electrical`, `plumbing`, `wifi`, `cleaning`, `appliance`, `other`), **Priority** (`low`, `normal`, `high`, `urgent`), and optional gallery photo attachment via `ImagePicker` with inline thumbnail preview.
   - Submits the ticket and attempts photo upload afterward (falling back without failing ticket creation if the image upload errors), then refreshes `ResidentBloc`.
3. **Request Details (`_TicketDetailSheet`):**
   - Displays current status, category, priority, attached photo, timestamped staff/resident **comments timeline**, and resolution date/notes once resolved.

---

### Journey P: Notice Board & Personal Notification Inbox

**Screen:** `NotificationsScreen`

1. **Two-Tab Layout:**
   - **`Notice board` tab:** Displays active property/org announcements (expired notices filtered out, pinned notices sorted to the top) with category tinting (`rent`, `maintenance`, `rules`, `event`, `emergency`).
   - **`Inbox` tab:** Displays a live unread `_Badge` counter on the tab header.
2. **Inbox Triage Actions:**
   - Filter between **`All messages`** and **`Unread only`**.
   - Tap a notification card to mark it read (`onMarkRead`), tap **`Mark all read`** (`onMarkAll`), or swipe end-to-start (`Dismissible`) to delete (`onDelete`).
   - Pull-to-refresh and contextual empty states (`"Inbox zero"` vs `"Nothing here yet"`).

---

### Journey Q: Daily Meal Menu & RSVP

**Screen:** `MealsScreen` (launched from `HomeScreen` → `_MealsCard`)

1. **Day-Grouped Menu:** Groups published `MealPlan` items under `Today`, `Tomorrow`, and formatted upcoming date headings, ordered chronologically, with refresh support.
2. **Meal Card & Headcount:** Shows meal type icon (`breakfast`, `lunch`, `dinner`), title, serve time chip, menu description, dietary/kitchen notes, and live kitchen tallies (`joiningCount`, `skippingCount` of `totalTenants`).
3. **RSVP Actions & Cutoff Lock:**
   - While RSVPs are open (`!meal.rsvpClosed`), tap **`Joining`** or **`Skipping`** (`services.meals.rsvp`) to register headcount preference.
   - Tapping the already-selected choice prompts a confirmation (`"Clear your answer?"`) and calls `services.meals.clearRsvp` to revert to no response.
   - Once the cutoff passes (`rsvpClosed`), buttons are replaced with a locked status row showing the recorded choice or `"counted as no response"`.

---

### Journey R: Profile, Stay Summary, Visitors & Sign-Out

**Screens:** `ProfileScreen`, `MyVisitorsCard`

1. **Account & Stay (`_AccountCard`, `_StayCard`):** Shows resident initials avatar, name, email, phone, and active tenancy room/bed, rent, deposit, move-in date, and status.
2. **Documents (`_DocumentsCard`):** Read-only summary showing **Tenant ID**, **Agreement** active date, and **KYC** status (`"Verified by the office"`), directing residents to the PG office for document copies.
3. **Emergency & Support (`_EmergencyCard`, `_SupportCard`):** Emergency `112` safety guidance, pointer to `Requests` for urgent in-building issues, and app info (noting simulated payments).
4. **Visitors Registered Against Room (`MyVisitorsCard`):** Loads `services.visitors.myVisitors()` independently and lists guests/deliveries/service visits with live `"on site now"` / `"on record"` badge, visit type, duration or relative time, and status pill.
5. **Sign Out:** **`Sign out`** button prompts `confirmAction` before dispatching `AuthLogoutRequested` (which clears tokens and resets `TenantShell` to tab `0`).

---

## 6. Tenant App Feature & Screen Reference

| Module | Screen / File | Key Capabilities |
|---|---|---|
| **Auth & App Root** | `app.dart`, `login_screen.dart`, `auth_bloc.dart` | Session restore, email/password sign-in with empty fields, theme mode follow-system |
| **Shell & State** | `tenant_shell.dart`, `resident_bloc.dart` | 5-tab `NavigationBar` (`IndexedStack`), tab-0 auto-refresh, 6-endpoint parallel snapshot + derived dues/meal/ticket state |
| **Home Hub** | `home_screen.dart` | Dues hero card with due chip & pay CTA, next meal + pending RSVP card, 4 quick actions, stay snapshot, open tickets preview, latest notice |
| **Billing & Checkout** | `ledger_screen.dart`, `pay_rent_sheet.dart` | Outstanding/paid KPIs, invoice list & detail breakdown (line items, fines, discounts), partial/full mock checkout (`upi`/`card`/`netbanking`), receipt confirmation, payment history |
| **Maintenance** | `tickets_screen.dart`, `ticket_form.dart` | Newest-first request list, create ticket with category/priority & gallery photo attachment, detail sheet with photo & comment timeline |
| **Notices & Inbox** | `notifications_screen.dart` | Pinned/unexpired notice board, personal inbox with live unread badge, unread filter, mark read / mark all read, swipe-to-delete |
| **Meals** | `meals_screen.dart` | Day-grouped breakfast/lunch/dinner menu, live joining/skipping headcount, join/skip/clear RSVP with confirmation & cutoff lock |
| **Profile & Visitors** | `profile_screen.dart`, `my_visitors_card.dart` | Account card, room/rent/deposit stay details, read-only KYC/agreement summary, emergency info, room visitor log, confirmed sign-out |
