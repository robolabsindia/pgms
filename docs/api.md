# API reference

Base URL: `/api/v1`. All endpoints except `POST /auth/register` and `POST /auth/login`
require `Authorization: Bearer <access_token>`.

Errors use FastAPI's shape: `{"detail": "message"}` with a 4xx/5xx status.

## Auth

| Method | Path | Notes |
|---|---|---|
| `POST` | `/auth/register` | Creates an organization and its owner. Body: `org_name`, `full_name`, `email`, `password` |
| `POST` | `/auth/login` | Returns `access_token`, `refresh_token`, `token_type`, `user` |
| `POST` | `/auth/refresh` | Body: `refresh_token` → new token pair. **Rotates**: the presented token is spent and a replay gets `401 Session has been revoked` |
| `GET` | `/auth/me` | Current user |
| `POST` | `/auth/logout` | Body: `refresh_token`. Revokes that session. Idempotent — `204` for an unknown or already-spent token |
| `GET` | `/auth/sessions` | Live and revoked sessions for the caller, newest first |
| `DELETE` | `/auth/sessions/{id}` | Revoke one session (`404` if it belongs to someone else) |
| `DELETE` | `/auth/sessions` | Revoke every session — "sign out everywhere" |

Roles: `owner`, `manager`, `staff`, `tenant`. Owner/manager/staff are "staff users";
owner/manager are "admins". Every query is scoped to the caller's `org_id`.

Every refresh token carries a `jti` and is stored hashed in `refresh_sessions`, so a
session can be listed and killed individually. Rotating without a `jti` would make two
tokens minted in the same second collide on `refresh_sessions.token_hash`.

## Properties, rooms, beds

| Method | Path | Notes |
|---|---|---|
| `GET` | `/properties` | All properties in the org |
| `POST` | `/properties` | `name`, `address`, `city`, `fine_grace_days`, `late_fee_flat`, `late_fee_percent` |
| `GET` | `/properties/{id}` | Detail |
| `PATCH` | `/properties/{id}` | Any of the create fields |
| `DELETE` | `/properties/{id}` | 409 if it still has rooms |
| `GET` | `/properties/{id}/rooms` | Rooms with nested beds |
| `POST` | `/properties/{id}/rooms` | `number`, `floor`, `room_type` (`single`/`shared`), `is_ac`, `base_rent`, `beds: [{label, rent_override?, status?}]` |
| `PATCH` | `/rooms/{id}` | `number`, `floor`, `room_type`, `is_ac`, `base_rent` |
| `DELETE` | `/rooms/{id}` | 409 if any bed is occupied |
| `POST` | `/rooms/{id}/beds` | `label`, `rent_override?` |
| `PATCH` | `/beds/{id}` | `label`, `rent_override`, `status` (`vacant`/`occupied`/`maintenance`) |
| `DELETE` | `/beds/{id}` | 409 if occupied |

## Tenants and tenancies

| Method | Path | Notes |
|---|---|---|
| `GET` | `/tenants` | Optional `search`, `property_id`, `status` (`active`/`notice`/`moved_out`/`inactive`) |
| `POST` | `/tenants` | `full_name`, `email` required; `phone`, `password` (default `tenant123`), `id_type`, `id_number`, `permanent_address`, `occupation`, `emergency_name`, `emergency_phone`, `emergency_relation` |
| `GET` | `/tenants/{id}` | Detail with active tenancy summary |
| `PATCH` | `/tenants/{id}` | Same fields plus `kyc_verified`, `is_active` |
| `POST` | `/tenants/{id}/documents` | Multipart: `id_document`, `photo` |
| `GET` | `/tenancies` | Optional `property_id`, `status` |
| `POST` | `/tenancies` | `tenant_id`, `bed_id`, `rent_amount`, `deposit_amount`, `start_date`, `end_date?` — 409 if the bed is taken or the tenant already has an active tenancy |
| `POST` | `/tenancies/{id}/end` | `end_date`, `reason` — frees the bed |
| `GET` | `/me/tenancy` | Tenant's own active tenancy, or `null` |

### Admissions, transfers and lifecycle

| Method | Path | Notes |
|---|---|---|
| `GET` | `/properties/{id}/available-beds` | `with_reserved=true` includes reserved beds; returns resolved rent per bed |
| `GET` | `/admissions` | Optional `property_id`, `tenant_id`, `status` |
| `POST` | `/admissions` | `tenant_id`, `bed_id`, `move_in_date`, `rent_amount?`, `deposit_amount`, `check_in_now`, `notes` — 409 on a taken bed or a tenant who is already active |
| `GET` | `/admissions/{id}` | Detail with tenant name, room number and bed label |
| `POST` | `/admissions/{id}/cancel` | Frees the bed; 409 if already cancelled or completed |
| `POST` | `/tenancies/{id}/transfer` | `to_bed_id`, `effective_date`, `reason`, `rent_amount?` — 409 unless the target bed is free |
| `GET` | `/tenancies/{id}/transfers` | Transfer history |
| `POST` | `/tenancies/{id}/check-in` | Sets `checked_in_at`, emits `checked_in` |
| `POST` | `/tenancies/{id}/notice` | `notice_days`, `expected_move_out_date`, `reason` — moves status to `notice` |
| `POST` | `/tenancies/{id}/check-out` | Body optional: `checked_out_at`, `end_date`, `exit_reason`, `exit_notes`, `deposit_refund` |
| `GET` | `/tenancies/{id}/events` | Ordered tenancy timeline |
| `GET` | `/tenants/{id}/history` | All tenancies, newest first |
| `GET` | `/tenants/{id}/allocation` | Current bed + room + property for a tenant |

## Billing

| Method | Path | Notes |
|---|---|---|
| `GET` | `/invoices` | Optional `property_id`, `status`, `period` (`YYYY-MM`), `tenant_id` |
| `GET` | `/invoices/{id}` | Detail with lines and payments |
| `POST` | `/properties/{id}/invoices/generate` | Body: `period`, `due_day`. Idempotent per (tenancy, period) |
| `POST` | `/properties/{id}/invoices/apply-fines` | Applies the property's late-fee rule; returns `{applied: n}` |
| `POST` | `/invoices/{id}/void` | 409 if any payment is recorded |
| `POST` | `/payments` | Manual payment: `invoice_id`, `amount`, `method`, `reference?` |
| `GET` | `/payments` | Optional `invoice_id` |
| `POST` | `/payments/checkout` | Mock gateway: `invoice_id`, `amount`, `method` → `payment`, `invoice`, `receipt_number` |
| `GET` | `/me/invoices` | Tenant's own invoices |
| `GET` | `/me/payments` | Tenant's own payments |

Invoice status is derived: `issued` → `partial` → `paid`, or `overdue` once past the due
date with a balance. `void` is terminal. Every payment stores a `receipt_number`
(`RCPT-YYYYMM-####`, sequential per org and month).

### Rent rules, deposits and reminders

| Method | Path | Notes |
|---|---|---|
| `GET` | `/properties/{id}/rent-rules` | Optional `scope` (`property`/`room`/`bed`), `include_inactive` |
| `POST` | `/properties/{id}/rent-rules` | `scope`, `amount`, `due_day`, `effective_from`, `effective_to?`, `room_id?`, `bed_id?`, `notes` — 409 when the scope id is missing, 404 when the room/bed belongs to another property |
| `PATCH` | `/rent-rules/{id}` | Any create field plus `is_active` |
| `DELETE` | `/rent-rules/{id}` | Soft-deactivates the rule |
| `GET` | `/tenancies/{id}/rent-agreement` | Current agreement or `null` |
| `PUT` | `/tenancies/{id}/rent-agreement` | Upserts: `rent_amount`, `due_day`, `escalation_percent`, `effective_from`, `effective_to?`, `document_id?`, `notes`. 409 on a closed tenancy |
| `GET` | `/tenancies/{id}/deposit` | `deposit_amount`, `collected`, `deducted`, `refunded`, `balance`, `entries[]` |
| `POST` | `/tenancies/{id}/deposit` | `kind` (`collected`/`deducted`/`refunded`), `amount`, `reason`, `occurred_on?` |
| `POST` | `/tenancies/{id}/deposit/refund` | Optional `amount` (defaults to the full balance); 409 when it exceeds the balance |
| `GET` | `/deposits` | Optional `property_id` — flat ledger view |
| `GET` | `/invoices/{id}/upi-qr` | `upi_intent`, `qr_payload`, `qr_svg`, `qr_png` (base64 data URI); 409 when the invoice is `paid` or `void` |
| `GET` | `/payments/{id}/receipt` | `receipt_number`, `paid_on`, `lines[]`, tenant and property details |
| `GET` | `/reminders` | Optional `invoice_id` |
| `POST` | `/invoices/{id}/remind` | `channel` (default `in_app`), `message` — 409 when already sent today or the invoice is settled |
| `POST` | `/reminders/run` | Sends every reminder that is due (overdue + upcoming). Idempotent per invoice/day; returns `{sent, skipped}` |

Rent is resolved in this order, first match wins:
`RentAgreement` in force → bed `RentRule` → room `RentRule` → property `RentRule` →
`Bed.rent_override` → `Room.base_rent` → `Tenancy.rent_amount`. The resolved source is
written to `Invoice.notes` as `Rent source: <source>`. When `generate` omits `due_day`,
each invoice takes its due day from the tenancy's agreement, else the property's
`rent_due_day`.

## Finance

| Method | Path | Notes |
|---|---|---|
| `GET`/`POST` | `/expenses` | `property_id`, `category`, `amount`, `description`, `spent_on`; filters `property_id`, `category`, `recurring`; optional `vendor`, `payment_method`, `is_recurring`, `recurrence` |
| `GET` | `/expenses/summary` | `period=YYYY-MM` (required), optional `property_id`; totals split paid/unpaid plus per-category rows |
| `PATCH` | `/expenses/{id}` | Partial update; clearing `is_recurring` also clears the schedule |
| `DELETE` | `/expenses/{id}` | |
| `POST` | `/expenses/{id}/bill` | Multipart `file`; registers a `Document` and links `bill_id` |
| `POST` | `/expenses/{id}/mark-paid` | Stamps `paid_at` |
| `POST` | `/expenses/{id}/roll-recurring` | Clones the expense onto its next due date and advances the schedule |
| `GET`/`POST` | `/utilities` | `property_id`, `kind` (`electricity`/`water`), `units`, `rate_per_unit`, `reading_date` |
| `DELETE` | `/utilities/{id}` | |
| `GET`/`POST` | `/assets` | `property_id`, `name`, `category`, `condition`, `quantity`, `unit_value` |
| `DELETE` | `/assets/{id}` | |

### Recurring expenses and income versus expenses

Expenses carry `vendor`, `payment_method`, `is_recurring`, `recurrence`
(`weekly`/`monthly`/`yearly`), the derived `next_due_on`, `paid_at` and `bill_id`.
`POST /expenses` returns **400** when `is_recurring=true` has no `recurrence`.
`roll-recurring` returns **400** for a one-off expense and **201** with the clone.

Tickets carry a rollup `cost`, free-text `resolution_notes` and an optional
`sla_due_at`; work is tracked as `MaintenanceActivity` rows that add to and
subtract from the ticket cost as they are created and deleted.

| Method | Path | Notes |
|---|---|---|
| `GET`/`POST` | `/tickets/{id}/activities` | `action` (`visit`/`repair`/`part`/`inspection`/`note`), `notes`, `cost`, optional `staff_id`, `occurred_at` |
| `DELETE` | `/tickets/{id}/activities/{activity_id}` | Reverses that activity's cost from the ticket |

## Operations

| Method | Path | Notes |
|---|---|---|
| `GET` | `/tickets` | Optional `property_id`, `status` |
| `POST` | `/tickets` | `property_id`, `room_id?`, `title`, `description`, `category`, `priority` (`low`/`normal`/`high`/`urgent`). For tenants, property and room are derived from the active tenancy |
| `GET` | `/tickets/{id}` | Detail with comments |
| `PATCH` | `/tickets/{id}` | `status` (`open`/`in_progress`/`resolved`/`closed`), `assigned_to`, `priority` |
| `POST` | `/tickets/{id}/comments` | `body` |
| `POST` | `/tickets/{id}/photo` | Multipart `photo` |
| `GET` | `/me/tickets` | Tenant's own tickets |
| `GET` | `/notices` | See [Notices & notifications](#notices--notifications) |
| `GET` | `/staff` | Optional `property_id` |
| `POST` | `/staff` | `property_id`, `full_name`, `email`, `phone`, `designation`, `salary`, `joined_on`, `password` (default `staff123`) |
| `DELETE` | `/staff/{id}` | Deactivates the linked user account |
| `GET` | `/attendance` | Optional `staff_id`, `day` |
| `POST` | `/attendance` | `staff_id`, `day`, `status` (`present`/`leave`/`absent`), `note?` — upserts per (staff, day) |
| `GET` | `/meals` | Optional `property_id`, `from`, `to`. Tenants see only published meals at their property from today onward |
| `GET` | `/meals/headcount` | Optional `day`, `property_id` — joining / skipping / no-reply counts per meal |
| `GET` | `/meals/{id}` | Detail with the caller's own RSVP |
| `POST` | `/meals` | `property_id`, `served_on`, `meal_type` (`breakfast`/`lunch`/`dinner`), `title`, `menu`, `notes`, `serves_at` (`HH:MM`), `rsvp_deadline?`, `is_published`. One meal per property/day/type; `409` if the serving day/time has already passed (blank `serves_at` defaults to 08:00 / 13:00 / 20:00 by type) |
| `PATCH` | `/meals/{id}` | Any of the create fields; `409` if a scheduling change moves the meal into the past |
| `DELETE` | `/meals/{id}` | Also removes its RSVPs |
| `PUT` | `/meals/{id}/rsvp` | `status` (`joining`/`skipping`), `note?` — upserts; `409` past `rsvp_deadline` |
| `DELETE` | `/meals/{id}/rsvp` | Clears the caller's RSVP |
| `GET` | `/meals/{id}/responses` | Staff view of who is joining or skipping |

## Visitors

| Method | Path | Notes |
|---|---|---|
| `GET` | `/visitors` | Optional `property_id`, `status`, `search` (name/phone/vehicle), `on=YYYY-MM-DD` |
| `GET` | `/visitors/stats` | Optional `property_id` — `on_site`, `expected_today`, `checked_out_today`, `total` |
| `POST` | `/visitors` | Registers a pass as `expected`. Body as check-in plus `expected_at` |
| `POST` | `/visitors/check-in` | Registers **and** admits in one call. `property_id`, `tenant_id?`, `full_name`, `phone`, `relation`, `purpose`, `id_type`, `id_number`, `vehicle_no`, `badge_no`, `notes` |
| `GET` | `/visitors/{id}` | Detail with `property_name`, `tenant_name`, `tenant_room` |
| `PATCH` | `/visitors/{id}` | Any create field plus `is_blacklisted` |
| `POST` | `/visitors/{id}/check-in` | Admits an `expected` pass. `409` if already in/out/denied/cancelled, `403` if blacklisted |
| `POST` | `/visitors/{id}/check-out` | Optional `note`. `409` unless `checked_in` |
| `POST` | `/visitors/{id}/deny` | Optional `note`. Closes the pass — it can never be admitted afterwards |
| `POST` | `/visitors/{id}/cancel` | `409` unless `expected` |
| `POST` | `/visitors/{id}/photo` | Multipart `file`; stores a `Document` with `owner_type='visitor'` and sets `photo_url` |
| `GET` | `/visitors/{id}/logs` | Ordered activity trail (`action`, `note`, `actor_name`) |
| `DELETE` | `/visitors/{id}` | Admin only; also deletes the log rows |
| `GET` | `/me/visitors` | Resident's own visitors. `403` for staff |

Lifecycle: `expected` → `checked_in` → `checked_out`. `denied` and `cancelled` are
terminal and only reachable from `expected`/`checked_in`. Every transition appends a
`VisitorLog` row, which is what `/visitors/{id}/logs` renders.

## Notices & notifications

Notices are the shared board; notifications are the per-person inbox rows a notice
or a domain event fans out into. `audience` decides who gets a row.

### Notices

| Method | Path | Notes |
|---|---|---|
| `GET` | `/notices` | Optional `property_id`, `kind`, `include_expired`. Tenants get only notices targeted at them (`visible_notices`) |
| `POST` | `/notices` | `property_id`, `title`, `body`, `pinned`, `audience` (`all`/`property`/`room`/`tenant`), `audience_id`, `kind` (`general`/`rent`/`maintenance`/`rules`/`event`/`emergency`), `publish_at`, `expires_at`, `notify` (default `true`). Returns `NoticePublishResult` = `{notice, notified}` |
| `GET` | `/notices/{id}` | Detail with `property_name` and `audience_label` |
| `PATCH` | `/notices/{id}` | Any create field. Editing does not re-fan-out |
| `POST` | `/notices/{id}/publish` | Fans an existing draft out to its audience. `409` while `publish_at` is still in the future |
| `DELETE` | `/notices/{id}` | |

Audience semantics: `tenant` → that one user; `room` → every resident whose active
or notice-period tenancy sits in a bed of that room; `all` and `property` → every
active/notice tenancy at the property. A `publish_at` in the future makes the notice
a draft — `is_scheduled` on the Dart side — and it stays off the board until published.

### Inbox (self-service)

| Method | Path | Notes |
|---|---|---|
| `GET` | `/me/notifications` | Optional `unread=true`, `kind`, `limit` (default 100, max 200). Newest first |
| `GET` | `/me/notifications/unread-count` | `{unread}` — what the tab badge reads |
| `POST` | `/me/notifications/{id}/read` | Idempotent; `404` for someone else's row |
| `POST` | `/me/notifications/read-all` | `{marked}` |
| `DELETE` | `/me/notifications/{id}` | |

### Staff-side fan-out

| Method | Path | Notes |
|---|---|---|
| `GET` | `/notifications` | Optional `property_id`, `kind`, `limit`. Admin only |
| `POST` | `/notifications` | `user_ids`, `kind`, `title`, `body`, `property_id?`, `related_type?`, `related_id?`. `404` on an unknown or other-org user. Returns the created rows |
| `DELETE` | `/notifications/{id}` | Admin only |

Domain events that write into the inbox automatically:

| Event | Kind |
|---|---|
| Ticket moves to `in_progress`/`resolved`/`closed` | `maintenance` |
| `POST /reminders/run` sends a rent reminder | `rent_due` or `rent_overdue` |
| `POST /reminders/run` sees a tenancy inside its move-out window | `move_out` (at most one per tenancy per day) |
| Visitor check-in / check-out | `visitor` |
| `POST /admissions` confirms a move-in | `admission` |

## Staff, permissions & activity

Capability tokens (`PERMISSIONS` in `app/models/access.py`):

`tenants.manage` · `properties.manage` · `rent.manage` · `expenses.manage` ·
`maintenance.manage` · `visitors.manage` · `notices.manage` · `staff.manage` ·
`reports.view` · `settings.manage`

`DEFAULT_PERMISSIONS` gives a `manager` everything except `staff.manage` and
`settings.manage`; `staff` gets `maintenance.manage` + `visitors.manage`; `tenant` gets
none. `StaffProfile.permissions` overrides the role default when non-empty; an unknown
token is a `400`. Owners implicitly hold every permission and always see every
property, so `allowed_properties()` returning `None` means "all".

| Method | Path | Notes |
|---|---|---|
| `GET` | `/staff` | Optional `property_id`, `include_inactive`. Each row carries `role`, `permissions`, `all_properties` and `access_property_ids` |
| `POST` | `/staff` | `property_id`, `full_name`, `email`, `password`, `joined_on`, plus `phone`, `designation`, `salary`, `role`, `responsibilities`, `permissions`, `all_properties`. Requires `staff.manage` |
| `GET` | `/staff/{id}` | Detail |
| `PATCH` | `/staff/{id}` | Any create field except `property_id` and `email`; also `is_active` and `password` |
| `DELETE` | `/staff/{id}` | Soft-deactivate — attendance and audit rows keep their author |
| `DELETE` | `/staff/{id}/purge` | Hard delete |
| `GET` | `/staff/{id}/access` | Cross-property grants |
| `POST` | `/staff/{id}/access` | `property_id`, `can_manage`, `note` |
| `DELETE` | `/staff/{id}/access/{access_id}` | Revoke a grant |
| `GET` | `/attendance` | Optional `staff_id`, `day`. One row per staff per day |
| `POST` | `/attendance` | `staff_id`, `day`, `status` (`present`/`leave`/`absent`), `note`. Upserts |
| `GET` | `/activity` | Optional `user_id`, `entity_type`, `entity_id`, `action`, `since`, `limit`. Requires `staff.manage` |
| `GET` | `/permissions` | `MyAccessOut` — the caller's `role`, `permissions`, `all_properties`, `property_ids`. What the admin app reads to gate its menu |

`ActivityLog.action` is the raw lowercase HTTP verb (`post`, `patch`, `delete`).
`AuditMiddleware` prefers a real path parameter for `entity_id` (any `*_id` key in
`request.path_params`) and falls back to `segments[3]`; `entity_type` is
`segments[2]`. That matters for collection-level writes such as `POST /expenses`,
which record `entity_id = null`.

**Known gap:** permission enforcement is wired in `staff.py` only. Every other router
still uses `require_admin` / `require_staff` plus `_check_property`.

## Reports

| Method | Path | Notes |
|---|---|---|
| `GET` | `/reports/occupancy` | Optional `property_id`. `summary` (properties, rooms, beds, occupied, vacant, reserved, maintenance, occupancy rate) plus `by_property`, `by_building`, `by_room` and `status_mix` |
| `GET` | `/reports/payments` | Optional `property_id`, `period` (`YYYY-MM`, defaults to the current month). `invoiced`, `collected`, `outstanding`, `collection_rate`, `invoice_count`, `payment_count`, `by_method`, `by_status`, an `overdue` list with `days_overdue`, and a six-month `trend` |
| `GET` | `/reports/tenants` | Optional `property_id`. `summary` (active tenants, ended tenancies, move-ins/outs this month, upcoming move-ins/outs, average rent, average stay, deposits held, KYC pending), `status_mix`, `churn_reasons`, `active_tenancies`, `upcoming_move_outs`, `recent_move_outs` |
| `GET` | `/reports/income-expense` | Optional `date_from`, `date_to`, `property_id`. Defaults to Jan 1 → end of the current month |
| `GET` | `/reports/maintenance` | Optional `date_from`, `date_to`, `property_id`. Defaults to the current month, bucketed by `Ticket.created_at` |

`payments_report` attributes a collection to the **invoice's `period`**, not to
`paid_at`. A late payment for August therefore lifts August's `collection_rate`, which
keeps the trend readable when residents pay after the due date.

## Dashboard

`GET /dashboard?property_id=` returns:

- `kpis` — `total_beds`, `occupied_beds`, `vacant_beds`, `occupancy_rate`,
  `active_tenants`, `monthly_revenue`, `collected_this_month`, `outstanding_dues`,
  `open_tickets`, `monthly_expenses`, `net_profit`
- `extras` — `total_properties`, `total_rooms`, `total_beds`, `reserved_beds`,
  `maintenance_beds`, `pending_rent`, `overdue_rent`, `security_deposits`,
  `upcoming_move_ins`, `upcoming_move_outs`, `open_complaints`, `complaints_this_month`,
  `maintenance_cost_this_month`
- `occupancy_trend`, `revenue_trend` — six months of `{label, value}` where label is `YYYY-MM`
- `revenue_forecast` — three forward months
- `dues_aging` — buckets `0-15 days`, `16-30 days`, `31-60 days`, `60+ days`
- `churn_reasons` — `{label, value}` counts from ended tenancies
- `property_breakdown` — `property_id`, `name`, `beds`, `occupied`, `occupancy_rate`,
  `monthly_revenue`

`extras.pending_rent` and `extras.overdue_rent` split the balance on **days past the due
date**, while `kpis.outstanding_dues` sums `total - amount_paid` for every invoice whose
`status != "paid"`. The two do not reconcile exactly — treat
`pending_rent + overdue_rent <= outstanding_dues` as the invariant, not equality.

## Health

`GET /health` → `{"status": "ok", "service": "PGMS API"}` (outside `/api/v1`).
