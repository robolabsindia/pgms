# PGMS — Feature Inventory & End-to-End Test Guide

This document is the single source of truth for **what is built** and **how to test it**.
Use it for manual QA, demo walkthroughs, and regression passes.

- [1. How to read the status column](#1-how-to-read-the-status-column)
- [2. Feature inventory](#2-feature-inventory)
- [3. Test environment setup](#3-test-environment-setup)
- [4. Demo accounts and seeded data](#4-demo-accounts-and-seeded-data)
- [5. End-to-end test scenarios](#5-end-to-end-test-scenarios)
- [6. API smoke tests](#6-api-smoke-tests)
- [7. Automated test suites](#7-automated-test-suites)
- [8. Known gaps](#8-known-gaps)

---

## 1. How to read the status column

| Status | Meaning |
|---|---|
| **E2E** | Backend endpoint + shared Dart model/repository + UI screen all exist and are wired together. Testable by clicking through the app. |
| **API only** | Backend endpoint works and is covered by tests, but no screen consumes it yet. Testable with `curl` or `/docs`. |
| **Partial** | Works, but with a documented limitation (see the Notes column). |
| **Not built** | Explicitly out of scope for v1. |

---

## 2. Feature inventory

### 2.1 Platform & authentication

| Feature | Status | Where | Notes |
|---|---|---|---|
| JWT login with access + refresh tokens | **E2E** | `POST /auth/login`, `POST /auth/refresh` | Both apps have a login screen; tokens persist via `TokenStore` |
| Self-service registration | **API only** | `POST /auth/register` | Creates an owner + org. No signup screen in either app |
| Current-user profile | **E2E** | `GET /auth/me` | Shown on admin Settings and tenant Profile |
| Role-based access control | **E2E** | `app/api/deps.py` | `owner` / `manager` / `staff` / `tenant`. Enforced server-side |
| Multi-tenant org scoping | **E2E** | `scoped_org_id()` | Every query is filtered by `org_id` |
| Sign out | **E2E** | Both apps | Clears the stored token and returns to login |

### 2.2 Properties, buildings, rooms and beds

| Feature | Status | Where | Notes |
|---|---|---|---|
| List / create / edit / delete properties | **E2E** | `/properties`, admin → More → Properties | Type, amenities, contacts, rent/notice/occupancy defaults all editable |
| Property types (Boys / Girls / Co-living) | **E2E** | `Property.property_type` | Filter chips on the properties screen, dropdown in the editor |
| Property contact details | **E2E** | `contact_name` / `contact_phone` / `contact_email` | Contact block in the property editor |
| Property facilities and amenities | **E2E** | `Property.amenities` (JSON list) | `kAmenityOptions` chips in the property editor |
| Property operational status | **E2E** | `POST /properties/{id}/activate|deactivate` | Action menu; inactive properties dim in the list |
| Property search and type filtering | **E2E** | `GET /properties?search=&property_type=&status=` | Search box + type chips + "include inactive" toggle |
| Property switcher (global scope) | **E2E** | `WorkspaceBloc` + `AdminAppBar` | "All properties" scope sends no `property_id` |
| Buildings (blocks) per property | **E2E** | `/properties/{id}/buildings`, `buildings_screen.dart` | Create/edit/deactivate/reactivate/delete; reached from the property action menu |
| Unique building codes | **E2E** | `POST /properties/{id}/buildings` | Duplicate code in a property returns **409** |
| Room list per property | **E2E** | `GET/POST /properties/{id}/rooms` | Admin → Rooms tab |
| Room create / edit / delete | **E2E** | `/rooms/{id}` | `room_editor.dart` |
| Unique room codes | **E2E** | `Room.code` | Auto-suffixed (`101` → `101-2`) on collision |
| Room occupancy type and max occupants | **E2E** | `Room.occupancy_type` / `max_occupants` | Defaults come from the property config |
| Room availability filtering | **E2E** | `GET /properties/{id}/rooms?available=true` | Also `building_id`, `status`, `search`, `include_inactive` |
| Bed map with occupancy | **E2E** | `POST /rooms/{id}/beds`, `PATCH /beds/{id}` | Bed status: `vacant` / `occupied` / `reserved` / `maintenance` |
| Unique bed codes | **E2E** | `Bed.code` | Derived as `<room code>-<label>`, e.g. `101-A` |
| Bed reserve / release | **E2E** | `POST /beds/{id}/reserve|release` | Occupied beds cannot be deactivated |
| Bed and room availability rollup | **E2E** | `GET /properties/{id}/availability` | Totals per property, per room and per active building |

### 2.3 Tenants and tenancies

| Feature | Status | Where | Notes |
|---|---|---|---|
| Tenant list with search | **E2E** | `GET /tenants` | Admin → Tenants tab |
| Tenant onboarding (KYC fields) | **E2E** | `POST /tenants` | `tenant_form.dart` — name, email, phone, ID type/number, address, occupation, emergency contact |
| Tenant detail + edit | **E2E** | `GET/PATCH /tenants/{id}` | `tenant_detail_screen.dart` |
| Document upload | **E2E** | `POST /tenants/{id}/documents` | Multipart; `image_picker` in the admin app |
| Create tenancy (assign bed) | **E2E** | `POST /tenancies` | Creates an `Admission` + `admitted` event, sets bed to `occupied` |
| Admit with admission number | **E2E** | `POST /admissions` | `ADM-YYYYMM-####`, rent/deposit, optional `check_in_now` |
| Available beds for admission | **E2E** | `GET /properties/{id}/available-beds` | Vacant/reserved beds with resolved rent |
| Cancel an admission | **API only** | `POST /admissions/{id}/cancel` | Marks admission `cancelled`, frees the bed |
| Room/bed transfer | **E2E** | `POST /tenancies/{id}/transfer` | `TenancyTransfer` row, events on both beds |
| Check-in / notice / check-out | **E2E** | `POST /tenancies/{id}/check-in`, `/notice`, `/check-out` | Check-out is idempotent-safe, optionally refunds the deposit |
| Tenancy timeline | **E2E** | `GET /tenancies/{id}/events` | Rendered by `TenancyHistoryCard` |
| Tenant history + allocation | **E2E** | `GET /tenants/{id}/history`, `/allocation` | Past and present stays |
| End tenancy (legacy) | **E2E** | `POST /tenancies/{id}/end` | Still supported; also completes the admission and marks the profile `moved_out` |
| Tenant status filter | **E2E** | `GET /tenants?status=` | `active`, `notice`, `moved_out`, `inactive` chips on the Tenants tab |
| Tenant's own tenancy view | **E2E** | `GET /me/tenancy` | Tenant Home → "Your stay" card |

### 2.4 Billing

| Feature | Status | Where | Notes |
|---|---|---|---|
| Invoice generation for a period | **E2E** | `POST /properties/{id}/invoices/generate` | Body `{period: "YYYY-MM", due_day}`. Skips tenants already invoiced |
| Late-fee application | **E2E** | `POST /properties/{id}/invoices/apply-fines` | Uses the property's grace days + flat/percent rules |
| Invoice list with filters | **E2E** | `GET /invoices` | Filter by `property_id`, `status`, `period`, `tenant_id` |
| Invoice detail | **E2E** | `GET /invoices/{id}` | `invoice_detail_screen.dart` |
| Void an invoice | **E2E** | `POST /invoices/{id}/void` | Rejected if any payment exists |
| Record a payment (staff) | **E2E** | `POST /payments` | Methods: `mock` / `upi` / `card` / `bank` / `cash` |
| Resident self-checkout | **E2E** | `POST /payments/checkout` | Mock gateway; returns payment + updated invoice + receipt number |
| Resident invoice list | **E2E** | `GET /me/invoices` | Tenant → Payments tab |
| Resident payment history | **E2E** | `GET /me/payments` | |
| Outstanding dues calculation | **E2E** | Client-side in `ResidentBloc` | Sums payable invoices |
| Property rent rules | **E2E** | `/properties/{id}/rent-rules` | Property / room / bed scope, amount, due day, effective window. Admin → Properties → **Rent rules**, or Billing → menu → **Rent rules** |
| Per-tenant rent agreement | **E2E** | `PUT /tenancies/{id}/rent-agreement` | Overrides every rule for the tenancy; due day, escalation %, notes. Shown on the tenant's **Rent** card |
| Rent resolution precedence | **E2E** | `services/rent.resolve_rent` | Agreement → bed rule → room rule → property rule → bed override → room base → tenancy. Source stamped into `Invoice.notes` |
| Per-tenancy due dates | **E2E** | `POST /properties/{id}/invoices/generate` | `due_day` is optional; each invoice falls back to the agreement's due day, then the property's `rent_due_day` |
| Security deposit ledger | **E2E** | `GET/POST /tenancies/{id}/deposit` | Collect / deduct / refund entries with running balance. Tenant detail → **Deposit** card |
| Deposit refund on check-out | **E2E** | `POST /tenancies/{id}/check-out` | `deposit_refund` writes a `refunded` ledger entry and `Admission.deposit_refunded` |
| Payment receipts | **E2E** | `GET /payments/{id}/receipt` | `RCPT-YYYYMM-####`, sequential per org and month. Receipt icon on each payment row |
| UPI QR for an invoice | **E2E** | `GET /invoices/{id}/upi-qr` | Returns the `upi://pay?...` intent plus `qr_svg` and a `qr_png` data URI (rendered with `Image.memory`) |
| Payment reminders | **E2E** | `POST /invoices/{id}/remind` | Idempotent per invoice / day / channel; `409` when already sent today |
| Reminder engine | **E2E** | `POST /reminders/run` | Sends every due reminder (overdue + upcoming). Admin → Billing → menu → **Run reminders** |

### 2.5 Operations

| Feature | Status | Where | Notes |
|---|---|---|---|
| Raise a maintenance ticket | **E2E** | `POST /tickets` | Tenants get property/room derived from the active tenancy |
| Ticket list + filters | **E2E** | `GET /tickets` | Filter by `property_id`, `status` |
| Ticket detail with comments | **E2E** | `GET /tickets/{id}`, `POST /tickets/{id}/comments` | |
| Ticket status / assignment | **E2E** | `PATCH /tickets/{id}` | `open` / `in_progress` / `resolved` / `closed` |
| Ticket photo upload | **E2E** | `POST /tickets/{id}/photo` | Multipart |
| Ticket cost and resolution | **E2E** | `PATCH /tickets/{id}` | `cost`, `resolution_notes`, `sla_due_at`; editable from Ticket detail → Cost & resolution |
| Maintenance activities | **E2E** | `GET/POST /tickets/{id}/activities`, `DELETE /tickets/{id}/activities/{activity_id}` | `visit` / `repair` / `part` / `inspection` / `note`; posting an activity rolls its cost into `Ticket.cost`, deleting reverses it (floored at 0) |
| Work log timeline | **E2E** | Admin `TicketDetailScreen` | Activities with staff name, cost and a running logged-cost total |
| SLA indicator | **E2E** | `Ticket.sla_due_at` | Chip shows `SLA overdue` once past and unresolved |
| Resident's own tickets | **E2E** | `GET /me/tickets` | Tenant → Requests tab |
| **Notice board** | **E2E** | `/notices` (6 endpoints) | Audience targeting, scheduling, expiry — see [2.5b](#25b-notices-and-notifications) |
| **In-app inbox** | **E2E** | `/me/notifications` (5 endpoints) | Rent dues, ticket updates, visitor alerts — see [2.5b](#25b-notices-and-notifications) |
| Staff directory | **E2E** | `GET/POST /staff`, `DELETE /staff/{id}` | Delete deactivates the linked user |
| Staff attendance | **E2E** | `GET/POST /attendance` | Upserts per (staff, day). Status: `present` / `leave` / `absent` |
| **Visitor register** | **E2E** | `/visitors` (14 endpoints) | See [2.5a](#25a-visitor-management) |
| **Meal planner** | **E2E** | `/meals` (9 endpoints) | See [2.6](#26-meal-planner-food-availability) |

### 2.5a Visitor management

A single `Visitor` row carries the pass state; `VisitorLog` is an append-only trail of every
transition, which is what the detail screen renders as a timeline.

| Feature | Status | Where | Notes |
|---|---|---|---|
| Register an expected pass | **E2E** | `POST /visitors` | Creates as `expected` with an optional `expected_at` |
| Walk-in check-in | **E2E** | `POST /visitors/check-in` | Registers and admits in one call |
| Admit an expected pass | **E2E** | `POST /visitors/{id}/check-in` | `409` if already in/out/denied, `403` when blacklisted |
| Check out | **E2E** | `POST /visitors/{id}/check-out` | `409` unless `checked_in`; closes the pass for good |
| Deny entry | **E2E** | `POST /visitors/{id}/deny` | Terminal — the pass can never be admitted afterwards |
| Cancel an expected pass | **E2E** | `POST /visitors/{id}/cancel` | `409` unless `expected` |
| Blacklist a visitor | **E2E** | `PATCH /visitors/{id}` | `is_blacklisted`; blocks future check-in |
| Visitor photo | **E2E** | `POST /visitors/{id}/photo` | Stores a `Document` with `owner_type='visitor'` |
| Activity trail | **E2E** | `GET /visitors/{id}/logs` | `action`, `note`, `actor_name`, ordered |
| Front-desk board | **E2E** | Admin `VisitorsScreen` | On site / Expected / Checked out / All chips, search, stat tiles, per-row check-out |
| Visitor detail | **E2E** | Admin `VisitorDetailScreen` | Badges, details, timeline, admit/check-out/deny/cancel/blacklist/photo |
| Resident's visitors | **E2E** | `GET /me/visitors` | Read-only card on the tenant Profile tab; `403` for staff |

### 2.5b Notices and notifications

`Notice` is the shared board row; every notice or domain event that targets a resident
also writes a `Notification` row into that person's inbox. `read_at IS NULL` means unread.

| Feature | Status | Where | Notes |
|---|---|---|---|
| Post a notice | **E2E** | `POST /notices` | Returns `{notice, notified}` so the composer can say how many inboxes it reached |
| Audience targeting | **E2E** | `audience` + `audience_id` | `all` / `property` / `room` / `tenant`; a room notice reaches only its current residents |
| Notice categories | **E2E** | `kind` | `general` / `rent` / `maintenance` / `rules` / `event` / `emergency`, each with its own icon and tint |
| Schedule a notice | **E2E** | `publish_at` | A future `publish_at` keeps it off the board until `POST /notices/{id}/publish` |
| Expire a notice | **E2E** | `expires_at` | Resident app hides expired rows; staff can still see them with `include_expired=true` |
| Pin to top | **E2E** | `pinned` | Sorts above everything else in both apps |
| Edit a notice | **E2E** | `PATCH /notices/{id}` | Does not re-fan-out; use `/publish` for that |
| Publish a draft now | **E2E** | `POST /notices/{id}/publish` | `409` while `publish_at` is still in the future |
| Delete a notice | **E2E** | `DELETE /notices/{id}` | Inbox rows already delivered stay |
| Resident inbox | **E2E** | `GET /me/notifications` | `unread`, `kind`, `limit` filters; newest first |
| Unread badge | **E2E** | `GET /me/notifications/unread-count` | Drives the count on the tenant **Inbox** tab |
| Mark one read | **E2E** | `POST /me/notifications/{id}/read` | Idempotent; `404` on someone else's row |
| Mark all read | **E2E** | `POST /me/notifications/read-all` | Returns `{marked}` |
| Delete an inbox row | **E2E** | `DELETE /me/notifications/{id}` | Swipe-to-dismiss in the resident app |
| Staff fan-out | **E2E** | `POST /notifications` | Direct push to one or more users; `404` on an unknown or other-org user |
| Auto: ticket updates | **E2E** | `PATCH /tickets/{id}` | Fires on `in_progress` / `resolved` / `closed` |
| Auto: rent reminders | **E2E** | `POST /reminders/run` | `rent_due` or `rent_overdue` per invoice |
| Auto: move-out reminders | **E2E** | `POST /reminders/run` | `move_out`, at most once per tenancy per day |
| Auto: visitor alerts | **E2E** | visitor check-in / check-out | `visitor`, skipped for walk-ins with no host |
| Auto: admission confirmation | **E2E** | `POST /admissions` | `admission` on the tenant's first day |
| Admin notice board | **E2E** | Admin `NoticesScreen` | Category filter chips, audience + schedule + expiry in the composer, inline **Publish now** for drafts |
| Resident notices + inbox | **E2E** | Tenant `NotificationsScreen` | Two tabs: **Notice board** (expired hidden) and **Inbox** with unread badge, filter chip, mark-all-read and swipe-to-delete |

### 2.6 Meal planner (food availability)

The feature that lets a PG publish what the kitchen is cooking so residents can RSVP and
the kitchen cooks the right quantity.

| Feature | Status | Where | Notes |
|---|---|---|---|
| Publish a meal (type, title, menu, serve time, notes) | **E2E** | `POST /meals` | Admin → More → Meal planner → **Add meal**; past days/serving times return `409` (blank serve time defaults to 08:00 / 13:00 / 20:00 by type) |
| One meal per property / day / type | **E2E** | DB unique constraint | Duplicate slot returns `409` |
| Draft vs published | **E2E** | `is_published` | Drafts are invisible to residents |
| Day-by-day planner view | **E2E** | Admin `MealsScreen` | Previous / next day stepper + "Today" shortcut |
| Edit a meal | **E2E** | `PATCH /meals/{id}` | Popup menu → Edit; scheduling changes into the past return `409`, other fields stay editable |
| Delete a meal | **E2E** | `DELETE /meals/{id}` | Cascades its RSVPs |
| Resident sees today's + upcoming menu | **E2E** | `GET /meals` | Scoped to the resident's property, published only |
| One-tap RSVP (joining / skipping) | **E2E** | `PUT /meals/{id}/rsvp` | Upserts on repeat |
| Change or clear an RSVP | **E2E** | `DELETE /meals/{id}/rsvp` | Tapping the selected answer again clears it |
| RSVP deadline enforcement | **E2E** | `rsvp_deadline` | Past the deadline returns `409`; UI shows "RSVP closed" |
| Live headcount (joining / skipping / no reply) | **E2E** | `GET /meals/headcount` | Admin tiles + resident cards |
| "Who is coming" roster | **E2E** | `GET /meals/{id}/responses` | Admin → **Who is coming** |
| Home-screen meal card with pending badge | **E2E** | Tenant `_MealsCard` | Badge counts meals still needing an answer |
| Non-tenants cannot RSVP | **E2E** | Role guard | Returns `403` |

### 2.6a Staff, permissions and access

| Feature | Status | Where | Notes |
|---|---|---|---|
| Staff roster | **E2E** | `GET /staff` · `StaffScreen` | Role, designation, salary, `joined_on` |
| Add / edit staff | **E2E** | `POST`/`PATCH /staff` · `_StaffSheet` | Password defaults to `staff123` |
| Deactivate / restore | **E2E** | `DELETE /staff/{id}` · `PATCH /staff/{id}` | Soft delete keeps attendance and audit authors |
| Staff roles | **E2E** | `StaffRoles` | `warden`, `cook`, `cleaner`, `guard`, `maintenance` |
| Capability tokens | **E2E** | `PERMISSIONS` · `PermissionCatalogue` | Ten tokens; owner holds all implicitly |
| Role default bundles | **E2E** | `DEFAULT_PERMISSIONS` · `roleDefaults` | Manager gets 8, staff gets 2, tenant none |
| Per-staff permission override | **E2E** | `StaffProfile.permissions` | Non-empty list beats the role default; unknown token is `400` |
| Cross-property grants | **E2E** | `/staff/{id}/access` · `_AccessSheet` | Grant and revoke per property |
| "All properties" flag | **E2E** | `all_properties` | `allowed_properties()` → `None` means every property |
| Attendance marking | **E2E** | `/attendance` · `_StaffCard` | `present` / `leave` / `absent`, upserted per day |
| Revocable sessions | **E2E** | `/auth/sessions` · `SettingsScreen` | Rotating refresh tokens with a `jti` |
| Session list and revoke | **E2E** | `GET`/`DELETE /auth/sessions` | Per-device revoke plus "sign out everywhere" |
| Server-side logout | **E2E** | `POST /auth/logout` | Idempotent `204`; kills the `RefreshSession` row |
| Activity log | **E2E** | `GET /activity` · `ActivityLogScreen` | Verb, entity and actor filters |
| Audit capture | **E2E** | `AuditMiddleware` | Records verb, entity, before/after, IP, user agent |
| Menu gating by permission | **E2E** | `MoreScreen` | `staff.manage`, `reports.view`, `settings.manage` |
| Permission enforcement | **Partial** | `staff.py` only | Eight routes gated; other routers still role-check |

### 2.7 Finance (non-billing)

| Feature | Status | Where | Notes |
|---|---|---|---|
| Expenses | **E2E** | `GET/POST /expenses`, `DELETE /expenses/{id}` | Admin → More → Expenses |
| Vendor and payment method | **E2E** | `GET/POST /expenses` | `vendor`, `payment_method` (`cash`/`upi`/`bank`/`card`/`other`) |
| Recurring expenses | **E2E** | `POST /expenses`, `POST /expenses/{id}/roll-recurring` | `is_recurring` + `recurrence`; `next_due_on` derived by `services/finance.next_due` (weekly / monthly / yearly, month-end clamped) |
| Edit an expense | **E2E** | `PATCH /expenses/{id}` | Clearing `is_recurring` clears the schedule too |
| Mark an expense paid | **E2E** | `POST /expenses/{id}/mark-paid` | Stamps `paid_at`; paid/unpaid split shown in the ledger |
| Expense bills | **E2E** | `POST /expenses/{id}/bill` | Multipart upload registers a `Document` on owner type `expense` and links `bill_id` |
| Expense filters | **E2E** | `GET /expenses` | `property_id`, `category`, `recurring` |
| Expense summary | **E2E** | `GET /expenses/summary` | Admin → More → Expense summary; `period=YYYY-MM`, totals split paid/unpaid, per-category breakdown |
| Income vs expenses | **E2E** | `GET /reports/income-expense` | Collected rent versus logged expenses for the same window, with per-property buckets |
| Maintenance report | **E2E** | `GET /reports/maintenance` | Open/resolved counts, ticket cost by category, activity cost by staff |
| Utility readings | **E2E** | `GET/POST /utilities`, `DELETE /utilities/{id}` | Electricity / water |
| Assets register | **E2E** | `GET/POST /assets`, `DELETE /assets/{id}` | Furniture, appliances, bicycles |

### 2.8 Reporting and dashboard

| Feature | Status | Where | Notes |
|---|---|---|---|
| KPI dashboard | **E2E** | `GET /dashboard` | 11 core KPIs |
| Headline extras | **E2E** | `GET /dashboard` → `extras` | 13 more: properties, rooms, reserved beds, deposits held, pending vs overdue rent, move-ins/outs, complaint counts |
| Charts | **E2E** | Admin `DashboardScreen` | `fl_chart` |
| Occupancy report | **E2E** | `GET /reports/occupancy` · `ReportsScreen` | Summary, by property/building/room, status mix |
| Payment report | **E2E** | `GET /reports/payments` · `ReportsScreen` | Invoiced vs collected, method and status split, overdue list, 6-month trend |
| Tenant report | **E2E** | `GET /reports/tenants` · `ReportsScreen` | Census, status mix, churn, roster, upcoming and recent move-outs |
| Dues aging | **E2E** | `ReportsScreen` | Buckets by days overdue |
| Income vs expenses | **E2E** | `GET /reports/income-expense` · `ExpenseSummaryScreen` | Jan 1 → end of current month by default |
| Maintenance report | **E2E** | `GET /reports/maintenance` · `ExpenseSummaryScreen` | Complaint counts and cost rollup |
| Revenue / occupancy trend | **E2E** | `ReportsScreen` | Last 6 months |
| Property performance | **E2E** | `ReportsScreen` | |

### 2.9 Not built (v1 scope boundary)

| Feature | Status |
|---|---|
| Geofenced staff attendance | Not built |
| Visitor / gate passes | Not built |
| AI chatbot | Not built |
| Push notifications (FCM/APNs) | Not built — the meal feature uses an in-app badge instead |
| Real payment gateway | Not built — `gateway.charge()` is a mock |
| Resident-side meal cancellation after deadline | Not built — deadline is a hard stop |

---

## 3. Test environment setup

### 3.1 Start the backend

```bash
cd /path/to/pgms
./scripts/start-backend.sh
```

This syncs dependencies, runs migrations, seeds demo data, and serves on `0.0.0.0:8000`.
It prints your LAN IP and a ready-to-paste `flutter run` command.

| Flag | Effect |
|---|---|
| `--port <n>` | Serve on a different port (default `8000`) |
| `--host <addr>` | Bind address (default `0.0.0.0`) |
| `--reset` | Delete `pgms.db`, re-migrate, re-seed |
| `--no-reload` | Disable auto-reload |

> **Use `--reset` before a full regression pass.** The seed is idempotent, so an existing
> database will not pick up newly added demo rows (for example the meal plans).

### 3.2 Run the Flutter apps

| Target | Command |
|---|---|
| Android emulator | `cd apps/admin_app && flutter run` (uses `10.0.2.2:8000` automatically) |
| iOS simulator | `cd apps/admin_app && flutter run` (uses `127.0.0.1:8000` automatically) |
| Physical device | `flutter run --dart-define=PGMS_API_BASE_URL=http://<LAN-IP>:8000/api/v1` |

The start script prints the exact physical-device command. Swap `admin_app` for
`tenant_app` to run the resident app.

### 3.3 Interactive API docs

<http://127.0.0.1:8000/docs> — every endpoint with a request/response schema. Use the
**Authorize** button with a token from `POST /auth/login` to try calls by hand.

---

## 4. Demo accounts and seeded data

### 4.1 Accounts

| Role | Email | Password |
|---|---|---|
| Owner | `owner@pgms.dev` | `owner123` |
| Manager | `manager@pgms.dev` | `manager123` |
| Staff (cook) | `cook@pgms.dev` | `staff123` |
| Staff (guard) | `guard@pgms.dev` | `staff123` |
| Tenant | `aarav@example.com` | `tenant123` |

Other tenants: `diya@`, `kabir@`, `meera@`, `rohan@`, `sara@`, `vikram@`, `ananya@` —
all `@example.com`, all `tenant123`. There is also `left@example.com` (a former tenant
used for churn reporting).

### 4.2 Seeded data

| Entity | Count | Detail |
|---|---|---|
| Organization | 1 | Sunrise Stays |
| Properties | 2 | **Sunrise Residency** (Indiranagar), **Lakeview PG** (Koramangala) |
| Rooms | 7 | Sunrise: 101, 102, 201, 202 · Lakeview: A1, A2, B1 |
| Beds | 12 | Mixed single/shared, AC/non-AC |
| Tenants | 8 active | All at **Sunrise Residency**; plus `left@example.com`, a former tenant used for churn reporting |
| Meal plans | 6 | Today + tomorrow × breakfast/lunch/dinner, all at **Sunrise Residency** |
| Meal RSVPs | 4 | 3 on today's lunch, 1 on today's dinner |
| Buildings | 2 | One per property, with generated codes |
| Room / bed codes | 7 / 12 | Generated as `<building>-<room>` and `<room>-<bed>` |
| Admissions | 9 | Numbered `ADM-YYYYMM-####`; one tenancy is on `notice` |
| Tenancy events | 19 | Timeline rows for admitted / checked_in / transferred / notice / checked_out |
| Rent rules | 5 | Sunrise property baseline 7500 (+ annual revision 8200), a room rule 9500, a bed rule 10500, Lakeview property rule 6800 |
| Rent agreements | 1 | 9800 with due day 2 and 8% escalation on the first tenancy |
| Deposit ledger | 6 | Collected on three tenancies, a 1200 deduction, plus a collected + refunded pair on the churn tenancy |
| Overdue invoices | 2 | Backdated 12–13 days past the due date |
| Payment reminders | 2 | One per overdue invoice |
| Payment receipts | 5 | Sequential `RCPT-YYYYMM-0001` … `0005` |
| Visitors | 5 | 2 on site, 1 checked out, 1 expected, 1 denied — all at **Sunrise Residency** |
| Visitor logs | 7 | `registered` / `checked_in` / `checked_out` / `denied` trail |
| Notices | 5 | Mixed kinds (`maintenance`, `rent`, `event`, `rules`); one is a scheduled draft 12 days out |
| Notifications | 6 | 4 unread for the demo resident, 1 for the manager, 1 already-read for the owner |

> **Important for meal testing:** all seeded tenants live at **Sunrise Residency**. A meal
> created on **Lakeview PG** will not appear in the resident app. Always pick Sunrise
> Residency when testing the resident side.

---

## 5. End-to-end test scenarios

Each scenario lists the steps and the expected result. Run them in order — later
scenarios reuse data created by earlier ones.

### E2E-01 · Admin sign-in

1. Launch `apps/admin_app`.
2. Sign in as `owner@pgms.dev` / `owner123`.

**Expected:** lands on the Dashboard with KPI cards and charts populated. The property
switcher in the app bar shows "Sunrise Residency".

### E2E-02 · Property scope switching

1. Tap the property switcher in the app bar.
2. Select **Lakeview PG**, then **All properties**.

**Expected:** every list (Rooms, Tenants, Billing) refilters. "All properties" shows data
from both buildings and disables property-specific actions.

### E2E-03 · Room and bed map

1. Go to the **Rooms** tab.
2. Open room `201`.

**Expected:** three beds listed with occupancy status. Vacant beds are visually distinct.

### E2E-04 · Tenant onboarding

1. Go to **Tenants** → **Add tenant**.
2. Fill name, email, phone, ID type/number, occupation, emergency contact.
3. Save.

**Expected:** the tenant appears in the list. Signing in as that tenant with the default
password works.

### E2E-05 · Assign a bed (create tenancy)

1. Open the tenant from E2E-04.
2. Create a tenancy: pick a vacant bed, set rent and deposit, set the start date.

**Expected:** the bed flips to `occupied`, the tenant shows an active tenancy, and the
dashboard's occupancy KPI increases.

### E2E-06 · Generate invoices

1. Go to **Billing**.
2. Trigger invoice generation for the current period.

**Expected:** one invoice per active tenancy. Re-running the same period reports
`created: 0` and skips existing invoices.

### E2E-07 · Apply late fees

1. On a property with an overdue invoice, run **Apply fines**.

**Expected:** the response reports how many invoices were fined. The invoice amount grows
by the flat fee plus the percentage, and only past the grace period.

### E2E-08 · Record a payment (staff side)

1. Open an invoice → **Record payment**.
2. Enter a partial amount with method `cash`.

**Expected:** invoice status becomes `partial`, `amount_paid` increases, and a payment row
appears in the ledger.

### E2E-09 · Resident pays rent

1. Launch `apps/tenant_app`, sign in as `aarav@example.com` / `tenant123`.
2. On **Home**, tap **Pay now** on the dues card.
3. Complete the mock checkout.

**Expected:** a receipt number is shown, the dues card decreases, and the invoice appears
as `paid` in the **Payments** tab.

### E2E-10 · Resident raises a maintenance request

1. In the tenant app, go to **Requests** → **New request**.
2. Add a title, description, category, priority, and attach a photo.

**Expected:** the ticket appears with status `open`. In the admin app it shows under
**More → Maintenance tickets** with the photo attached.

### E2E-11 · Admin resolves the ticket

1. Admin → **More → Maintenance tickets** → open the ticket from E2E-10.
2. Change status to `in_progress`, add a comment, then set `resolved`.

**Expected:** the resident's Requests tab reflects each status change and shows the
comment.

### E2E-12 · Notice board

1. Admin → **More → Notice board** → publish a notice for Sunrise Residency.
2. In the tenant app, open **Notices**.

**Expected:** the notice appears for Sunrise Residency tenants only. A Lakeview tenant
does not see it.

### E2E-13 · **Meal planner — publish a meal**

1. Admin → **More → Meal planner**.
2. Confirm the property switcher is on **Sunrise Residency**.
3. Tap **Add meal**. Choose `Dinner`, title "Paneer thali", menu
   "Roti, paneer, dal, salad", served at `20:00`. Leave **Publish to residents** on.
4. Save.

**Expected:** the meal appears in the day list with `0 joining`, `0 skipping`, and a
no-reply count equal to the number of active tenants at that property.

### E2E-14 · **Meal planner — resident RSVP**

1. In the tenant app (signed in as `aarav@example.com`), return to **Home**.
2. The **Meals** card shows a badge with the number of meals awaiting an answer.
3. Tap the card → the meals screen opens, grouped by Today / Tomorrow.
4. On the dinner meal, tap **Joining**.

**Expected:** the button becomes selected, the card shows "You are joining", and the
headcount increments.

### E2E-15 · **Meal planner — headcount reflects the RSVP**

1. Back in the admin app, refresh the Meal planner.

**Expected:** the dinner tile shows `1 joining`, `0 skipping`, and the no-reply count
decremented by one.

### E2E-16 · **Meal planner — who is coming**

1. On the dinner tile, tap **Who is coming**.

**Expected:** a sheet lists Aarav Sharma under joining, with any note he left.

### E2E-17 · **Meal planner — change and clear an RSVP**

1. In the tenant app, tap **Skipping** on the same meal.

**Expected:** the answer switches to skipping; admin headcount moves from joining to
skipping.

2. Tap **Skipping** again and confirm the prompt.

**Expected:** the RSVP is cleared, the meal returns to "Tell us if you are in", and the
pending badge reappears.

### E2E-18 · **Meal planner — drafts stay hidden**

1. Admin → Meal planner → **Add meal** for tomorrow, but turn **Publish to residents** off.
2. Save.
3. In the tenant app, pull to refresh the meals screen.

**Expected:** the draft shows a `Draft` chip in the admin list and does **not** appear in
the resident app.

### E2E-19 · **Meal planner — duplicate slot rejected**

1. Admin → Meal planner → **Add meal** with the same day and meal type as an existing one.

**Expected:** an error snackbar explains the slot is taken (`409` from the API).

### E2E-20 · **Meal planner — RSVP deadline**

1. Create a meal with `rsvp_deadline` in the past (use `/docs` or `curl`).
2. Open it in the tenant app.

**Expected:** the card shows "RSVP closed" and the answer buttons are disabled. A direct
`PUT /meals/{id}/rsvp` returns `409`.

### E2E-21 · **Meal planner — property isolation**

1. Create a meal on **Lakeview PG**.
2. Sign in to the tenant app as a Sunrise Residency tenant.

**Expected:** the Lakeview meal is not visible. This is the most important negative test
for the feature.

### E2E-22 · **Meal planner — delete cascades**

1. Admin → Meal planner → delete a meal that has RSVPs.

**Expected:** the meal disappears and its RSVPs are removed with it (no orphan rows).

### E2E-23 · Reports

1. Admin → **More → Reports**.

**Expected:** occupancy, dues aging, churn reasons, revenue trend, occupancy trend, and
property performance all render with seeded data.

### E2E-24 · Sign out

1. Sign out from either app.

**Expected:** returns to the login screen; relaunching the app stays signed out.

---

## 6. API smoke tests

Run these against a freshly started backend to confirm the whole surface is alive.

```bash
BASE=http://127.0.0.1:8000/api/v1

# Health
curl -s $BASE/../health

# Owner login — note the token is nested under "tokens"
TOKEN=$(curl -s -X POST $BASE/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"email":"owner@pgms.dev","password":"owner123"}' \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["tokens"]["access_token"])')

# Every top-level resource endpoint should return 200
for path in properties tenants invoices payments expenses utilities \
            assets tickets notices staff attendance meals meals/headcount dashboard; do
  printf '%-22s %s\n' "$path" \
    "$(curl -s -o /dev/null -w '%{http_code}' $BASE/$path -H "Authorization: Bearer $TOKEN")"
done

# Rooms are nested under a property
PROP=$(curl -s $BASE/properties -H "Authorization: Bearer $TOKEN" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)[0]["id"])')
printf '%-22s %s\n' "properties/$PROP/rooms" \
  "$(curl -s -o /dev/null -w '%{http_code}' $BASE/properties/$PROP/rooms -H "Authorization: Bearer $TOKEN")"
```

### Meal flow in isolation

```bash
BASE=http://127.0.0.1:8000/api/v1
PROP=8dde330f7e4c4f9193aa0b2c3473548e   # Sunrise Residency — tenants live here
TODAY=$(date +%F)

# 1. Publish a meal
MEAL=$(curl -s -X POST $BASE/meals -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' \
  -d "{\"property_id\":\"$PROP\",\"served_on\":\"$TODAY\",\"meal_type\":\"dinner\",
       \"title\":\"Paneer thali\",\"menu\":\"Roti, paneer, dal\",\"serves_at\":\"20:00\"}" \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["id"])')

# 2. Resident RSVPs
TTOKEN=$(curl -s -X POST $BASE/auth/login -H 'Content-Type: application/json' \
  -d '{"email":"aarav@example.com","password":"tenant123"}' \
  | python3 -c 'import sys,json;print(json.load(sys.stdin)["tokens"]["access_token"])')

curl -s -X PUT $BASE/meals/$MEAL/rsvp -H "Authorization: Bearer $TTOKEN" \
  -H 'Content-Type: application/json' -d '{"status":"joining","note":"extra roti"}'

# 3. Staff sees the headcount
curl -s "$BASE/meals/headcount?property_id=$PROP" -H "Authorization: Bearer $TOKEN"

# 4. Clean up
curl -s -X DELETE $BASE/meals/$MEAL -H "Authorization: Bearer $TOKEN"
```

> The property ID above is from a seeded database. If you ran `--reset`, read the real ID
> from `GET /properties` first.

---

## 7. Automated test suites

| Suite | Command | Expected |
|---|---|---|
| Backend | `cd backend && uv run pytest` | **176 passed** |
| Shared package | `cd packages/pgms_core && flutter analyze` | No issues found |
| Admin app | `cd apps/admin_app && flutter analyze && flutter test` | No issues, **19 passed** |
| Tenant app | `cd apps/tenant_app && flutter analyze && flutter test` | No issues, **12 passed** |

Backend coverage by file:

| File | Tests | Covers |
|---|---|---|
| `test_auth.py` | 5 | Login, refresh, bad credentials, role guards |
| `test_billing.py` | 7 | Invoice generation, fines, payments, void, checkout |
| `test_documents.py` | 4 | Upload, list per owner, download, owner-type guard |
| `test_audit.py` | 3 | Mutation logging, secret redaction, read-only skip |
| `test_meals.py` | 13 | Visibility, RSVP upsert, headcount, drafts, property scoping, role guard, duplicate slot, deadline, update/delete, past-day and past-serving-time rejection, reschedule guard, `HH:MM` validation |
| `test_operations.py` | 4 | Tickets, notices, staff, attendance |
| `test_properties_tenants.py` | 5 | Properties, rooms, beds, tenants, tenancies |
| `test_admissions_lifecycle.py` | 15 | Available beds, admit/cancel, transfer, check-in, notice, check-out with deposit refund, tenancy events, tenant history, allocation view, double-admit 409, occupied-bed 409, role guards |
| `test_properties_buildings.py` | 14 | Type/status filters, search, activate/deactivate, settings round-trip, building CRUD + duplicate code, room code uniqueness, room filters, cross-property building 409, bed reserve/release, occupied-bed guard, availability rollup, delete guards, cross-org isolation |
| `test_rent_deposits.py` | 16 | Rent rule CRUD, room/bed scoping, rent precedence, cross-property rule 404, agreement upsert, closed-tenancy 409, deposit collect/refund, over-refund 409, checkout deposit refund, sequential receipts, receipt payload, UPI intent + SVG, paid-invoice 409, per-day reminder idempotency, reminder run idempotency, settled-invoice 409, cross-org guards |
| `test_visitors.py` | 15 | Walk-in check-in, expected→admit flow, double check-in 409, check-out requires check-in, check-out log trail, deny blocks re-admission, blacklist 403, cancel scope 409, list filters + stats, update, photo creates Document, delete, resident scope + staff 403, cross-org invisibility |
| `test_notifications.py` | 26 | Audience fan-out (`all`/`property`/`room`/`tenant`), notice CRUD + schedule + publish, inbox list/count/mark-read/mark-all/delete, cross-user 404, staff fan-out, ticket-update auto-notify, rent-reminder auto-notify, move-out once-per-day, visitor check-in auto-notify, admission auto-notify |
| `test_staff_access.py` | 20 | Permission catalogue and role defaults, staff CRUD, deactivate/restore/purge, cross-property grants, attendance upsert, session list/revoke, rotating refresh reject, idempotent logout, activity filters, permission gating, cross-org isolation |
| `test_reports.py` | 17 | Occupancy summary and buckets, room-level rate, payment invoiced/collected/outstanding, invoice-attributed collection rate, overdue days, method and status split, tenant census, churn reasons, upcoming move-outs incl. `notice`, deposit totals, empty-org defaults, property scoping, role guard |

> `pgms_core` has no `test/` directory, so `flutter test` there reports "no tests" — that
> is expected, not a failure.

---

## 8. Known gaps

| Gap | Impact | Workaround |
|---|---|---|
| No push notifications | Residents only see new meals when they open the app | The home card badge surfaces pending RSVPs |
| No resident-side cancellation after the deadline | A resident who already answered cannot change their mind | Staff can edit the meal or extend the deadline |
| Seed is idempotent, not additive | New demo rows (like meals) do not appear in an existing DB | Run `./scripts/start-backend.sh --reset` |
| No `pgms_core` unit tests | Shared model parsing is only covered indirectly | Covered by both apps' widget tests |
| Single-org seed | Multi-org isolation is enforced but not demoed | Create a second org via `POST /auth/register` |
| No Alembic migrations | New columns are not added to existing tables | `Base.metadata.create_all()` only creates new tables — run `./scripts/start-backend.sh --reset` after schema changes |
| No real payment gateway | Payments are recorded but no money moves | Keep the mock gateway; UPI QR only carries the intent |
| Reminders are in-app only | Nothing is emailed or pushed | `POST /reminders/run` writes in-app rows that the apps read |
| Rent escalation is stored, not applied | `escalation_percent` on an agreement is informational | Re-save the agreement with the new amount, or set an `effective_to` and a new rule |
| Receipts are data, not PDFs | `GET /payments/{id}/receipt` returns JSON, not a document | The app renders it in a sheet and supports copy-to-clipboard |
| Permission enforcement is partial | Only `staff.py` checks capability tokens; other routers still role-check | Treat `PERMISSIONS` as advisory outside the staff module |
