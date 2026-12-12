"""TARGET: backend/tests/test_reports.py

Phase 8 — dashboard extras + occupancy / payments / tenant reports.

Run with the usual baseline command:
    cd backend && .venv/bin/python -m pytest -p no:warnings --tb=line

Fixtures come from conftest.py: `client`, `auth`, `owner`, `make_property`,
`property_id`, `second_property_id`, `make_room`, `room`, `make_tenant`,
`tenant`, `make_building`, `make_rent_rule`.

NOTES baked into these tests
----------------------------
* `Room` and `Bed` carry NO `org_id`; ownership flows through `property_id`.
* `Bed.status` vocabulary is `vacant | occupied | reserved | maintenance`.
* Invoice generation is `POST /properties/{id}/invoices/generate` with
  `{"period": "YYYY-MM"}` — there is no bare `/invoices/generate`.
* `Payment.paid_at` is a DateTime; the report compares it against datetime day
  bounds.
* There is no `second_auth` fixture. Cross-org isolation below registers a
  second org inline and asserts the first org's reports stay empty for it.
"""

from __future__ import annotations

import calendar
from datetime import date, timedelta

from fastapi.testclient import TestClient


# --------------------------------------------------------------------- helpers
def _period(day: date | None = None) -> str:
    day = day or date.today()
    return f"{day.year:04d}-{day.month:02d}"


def _month_end(day: date) -> date:
    return date(day.year, day.month, calendar.monthrange(day.year, day.month)[1])


def _beds(client: TestClient, auth: dict, prop, room_id: str | None = None) -> list[dict]:
    """List a room's beds. Accepts either `(property_id, room_id)` or a room dict."""
    if room_id is None:
        prop, room_id = prop["property_id"], prop["id"]
    listing = client.get(f"/api/v1/properties/{prop}/available-beds", headers=auth)
    assert listing.status_code == 200, listing.text
    return [b for b in listing.json() if b["room_id"] == room_id]


def _admit(client: TestClient, auth: dict, tenant: dict, bed_id: str, **overrides) -> dict:
    payload = {
        "tenant_id": tenant["id"],
        "bed_id": bed_id,
        "move_in_date": date.today().isoformat(),
        "deposit_amount": 5000,
        "deposit_paid": 5000,
    }
    payload.update(overrides)
    response = client.post("/api/v1/admissions", headers=auth, json=payload)
    assert response.status_code == 201, response.text
    return response.json()


def _tenancy_of(admission: dict) -> str:
    """`AdmissionOut.tenancy_id` — every lifecycle route keys off the tenancy."""
    tenancy_id = admission.get("tenancy_id")
    assert tenancy_id, f"AdmissionOut has no tenancy_id: {sorted(admission)}"
    return tenancy_id


def _invoice(client: TestClient, auth: dict, prop: str, period: str | None = None) -> dict:
    response = client.post(
        f"/api/v1/properties/{prop}/invoices/generate",
        headers=auth,
        json={"period": period or _period()},
    )
    assert response.status_code == 200, response.text
    invoices = response.json()["invoices"]
    assert invoices, response.text
    return invoices[0]


def _pay(client: TestClient, auth: dict, invoice_id: str, amount: float, method: str = "cash") -> dict:
    response = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice_id, "amount": amount, "method": method},
    )
    assert response.status_code == 201, response.text
    return response.json()


def _reports(client: TestClient, auth: dict, path: str, **params) -> dict:
    response = client.get(f"/api/v1/reports/{path}", headers=auth, params=params)
    assert response.status_code == 200, response.text
    return response.json()


# --------------------------------------------------------------- empty orgs
def test_reports_are_empty_but_well_formed_for_a_fresh_org(client, auth):
    occupancy = _reports(client, auth, "occupancy")
    assert occupancy["summary"] == {
        "properties": 0,
        "rooms": 0,
        "beds": 0,
        "occupied": 0,
        "vacant": 0,
        "reserved": 0,
        "maintenance": 0,
        "occupancy_rate": 0.0,
    }
    assert occupancy["by_property"] == []
    assert occupancy["by_building"] == []
    assert occupancy["by_room"] == []
    assert occupancy["status_mix"] == []

    payments = _reports(client, auth, "payments")
    assert payments["invoiced"] == 0
    assert payments["collected"] == 0
    assert payments["outstanding"] == 0
    assert payments["collection_rate"] == 0.0
    assert payments["overdue"] == []
    # The trend is always six months long, even with no data.
    assert len(payments["trend"]) == 6
    assert all(point["invoiced"] == 0 for point in payments["trend"])

    tenants = _reports(client, auth, "tenants")
    assert tenants["summary"]["active_tenants"] == 0
    assert tenants["summary"]["total_tenancies"] == 0
    assert tenants["active_tenancies"] == []
    assert tenants["churn_reasons"] == []


# ---------------------------------------------------------------- occupancy
def test_occupancy_counts_beds_and_buckets_every_level(client, auth, make_property, make_room):
    first = make_property("Alpha")
    second = make_property("Beta")
    make_room(first, "101", beds=["A", "B", "C"])
    make_room(second, "201", beds=["A", "B"])

    report = _reports(client, auth, "occupancy")
    summary = report["summary"]
    assert summary["properties"] == 2
    assert summary["rooms"] == 2
    assert summary["beds"] == 5
    assert summary["vacant"] == 5
    assert summary["occupied"] == 0
    assert summary["occupancy_rate"] == 0.0

    assert len(report["by_property"]) == 2
    assert sum(row["beds"] for row in report["by_property"]) == summary["beds"]
    assert len(report["by_room"]) == 2
    assert sum(row["beds"] for row in report["by_room"]) == summary["beds"]

    # Unassigned rooms get their own "Unassigned" building bucket, so the
    # building roll-up still reconciles with the top-level total.
    assert sum(row["beds"] for row in report["by_building"]) == summary["beds"]

    labels = {point["label"]: point["value"] for point in report["status_mix"]}
    assert labels["Vacant"] == 5
    assert labels["Occupied"] == 0


def test_occupancy_moves_to_occupied_after_admission(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    _admit(client, auth, tenant, beds[0]["bed_id"])

    summary = _reports(client, auth, "occupancy")["summary"]
    assert summary["occupied"] == 1
    assert summary["vacant"] == 1
    assert summary["occupancy_rate"] == 50.0


def test_occupancy_counts_reserved_and_maintenance_beds(client, auth, property_id, room):
    beds = _beds(client, auth, property_id, room["id"])
    assert client.post(f"/api/v1/beds/{beds[0]['bed_id']}/reserve", headers=auth).status_code == 200
    # There is no dedicated /maintenance route — a bed leaves the pool via PATCH.
    patched = client.patch(
        f"/api/v1/beds/{beds[1]['bed_id']}", headers=auth, json={"status": "maintenance"}
    )
    assert patched.status_code == 200, patched.text

    summary = _reports(client, auth, "occupancy")["summary"]
    assert summary["reserved"] == 1
    assert summary["maintenance"] == 1
    assert summary["vacant"] == 0
    assert summary["occupied"] == 0


def test_occupancy_filters_to_one_property(client, auth, make_property, make_room):
    first = make_property("Alpha")
    second = make_property("Beta")
    make_room(first, "101", beds=["A"])
    make_room(second, "201", beds=["A", "B"])

    narrowed = _reports(client, auth, "occupancy", property_id=first)
    assert narrowed["summary"]["properties"] == 1
    assert narrowed["summary"]["beds"] == 1
    assert [row["property_name"] for row in narrowed["by_property"]] == ["Alpha"]


# ----------------------------------------------------------------- payments
def test_payments_report_splits_invoiced_collected_outstanding(
    client, auth, property_id, room, tenant
):
    beds = _beds(client, auth, property_id, room["id"])
    _admit(client, auth, tenant, beds[0]["bed_id"])
    # Generate for next month so due_date (day 5) is always in the future
    # regardless of today's day-of-month.
    future = date.today().replace(day=1) + timedelta(days=32)
    future_period = _period(future)
    invoice = _invoice(client, auth, property_id, period=future_period)
    _pay(client, auth, invoice["id"], 4000, method="cash")

    report = _reports(client, auth, "payments", period=future_period)
    assert report["period"] == future_period
    assert report["invoice_count"] == 1
    assert report["payment_count"] == 1
    assert report["invoiced"] == invoice["total"]
    assert report["collected"] == 4000
    assert report["outstanding"] == invoice["total"] - 4000
    assert 0 < report["collection_rate"] < 100

    methods = {point["label"]: point["value"] for point in report["by_method"]}
    assert methods == {"cash": 4000}
    assert sum(point["value"] for point in report["by_method"]) == report["collected"]

    # A balance is due in the future, so nothing is overdue yet.
    assert report["overdue"] == []


def test_payments_report_lists_overdue_invoices_with_days_overdue(
    client, auth, property_id, room, tenant
):
    beds = _beds(client, auth, property_id, room["id"])
    # Admit this month so invoice generation covers the current period, then
    # report on a period whose due date has already passed.
    prior = date.today().replace(day=1) - timedelta(days=40)
    _admit(client, auth, tenant, beds[0]["bed_id"], move_in_date=prior.isoformat())
    invoice = _invoice(client, auth, property_id, period=_period(prior))

    report = _reports(client, auth, "payments", period=_period(prior))
    assert report["period"] == _period(prior)
    assert len(report["overdue"]) == 1
    row = report["overdue"][0]
    assert row["invoice_id"] == invoice["id"]
    assert row["balance"] == invoice["total"]
    assert row["days_overdue"] == (date.today() - date.fromisoformat(invoice["due_date"])).days
    assert row["days_overdue"] > 0


def test_payments_report_settled_invoice_is_not_overdue(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    prior = date.today().replace(day=1) - timedelta(days=40)
    _admit(client, auth, tenant, beds[0]["bed_id"], move_in_date=prior.isoformat())
    invoice = _invoice(client, auth, property_id, period=_period(prior))
    _pay(client, auth, invoice["id"], invoice["total"], method="bank")

    report = _reports(client, auth, "payments", period=_period(prior))
    assert report["overdue"] == []
    assert report["outstanding"] == 0
    assert report["collection_rate"] == 100.0


def test_payments_trend_covers_six_months_and_ends_with_this_month(client, auth):
    report = _reports(client, auth, "payments")
    labels = [point["label"] for point in report["trend"]]
    assert len(labels) == 6
    assert labels[-1] == _period()
    assert labels == sorted(labels)


# ------------------------------------------------------------------ tenants
def test_tenants_report_counts_active_tenancies_and_deposits(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])

    # `deposits_held` reads DepositLedger, which an admission does NOT populate.
    collected = client.post(
        f"/api/v1/tenancies/{_tenancy_of(admission)}/deposit",
        headers=auth,
        json={"kind": "collected", "amount": 5000, "reason": "Security deposit"},
    )
    assert collected.status_code == 201, collected.text

    report = _reports(client, auth, "tenants")
    summary = report["summary"]
    assert summary["active_tenants"] == 1
    assert summary["total_tenancies"] == 1
    assert summary["ended_tenancies"] == 0
    assert summary["deposits_held"] == 5000
    assert summary["kyc_pending"] == 1

    assert len(report["active_tenancies"]) == 1
    row = report["active_tenancies"][0]
    assert row["tenant_id"] == tenant["id"]
    assert row["tenant_name"] == tenant["full_name"]
    assert row["property_name"] == "Sunrise"
    assert row["rent_amount"] == 10000
    assert row["status"] == "active"


def test_tenants_report_records_move_out_and_churn_reason(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])

    response = client.post(
        f"/api/v1/tenancies/{_tenancy_of(admission)}/check-out",
        headers=auth,
        json={"end_date": date.today().isoformat(), "exit_reason": "Job relocation"},
    )
    assert response.status_code == 200, response.text

    report = _reports(client, auth, "tenants")
    assert report["summary"]["active_tenants"] == 0
    assert report["summary"]["ended_tenancies"] == 1
    assert [row["tenant_id"] for row in report["recent_move_outs"]] == [tenant["id"]]
    reasons = {point["label"]: point["value"] for point in report["churn_reasons"]}
    assert reasons == {"Job relocation": 1}


def test_tenants_report_flags_upcoming_move_outs(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])

    # Notice is given on the tenancy, which is what `remind_move_outs` reads.
    notice = date.today() + timedelta(days=10)
    response = client.post(
        f"/api/v1/tenancies/{_tenancy_of(admission)}/notice",
        headers=auth,
        json={"expected_move_out_date": notice.isoformat()},
    )
    assert response.status_code == 200, response.text

    report = _reports(client, auth, "tenants")
    assert report["summary"]["upcoming_move_outs"] == 1
    assert [row["tenant_id"] for row in report["upcoming_move_outs"]] == [tenant["id"]]


def test_tenants_report_filters_by_property(client, auth, make_property, make_room, make_tenant):
    first = make_property("Alpha")
    second = make_property("Beta")
    first_room = make_room(first, "101", beds=["A"])
    second_room = make_room(second, "201", beds=["A"])
    alpha_tenant = make_tenant("Alpha Tenant", "alpha@test.dev")
    beta_tenant = make_tenant("Beta Tenant", "beta@test.dev")
    _admit(client, auth, alpha_tenant, _beds(client, auth, first, first_room["id"])[0]["bed_id"])
    _admit(client, auth, beta_tenant, _beds(client, auth, second, second_room["id"])[0]["bed_id"])

    assert _reports(client, auth, "tenants")["summary"]["active_tenants"] == 2
    narrowed = _reports(client, auth, "tenants", property_id=first)
    assert narrowed["summary"]["active_tenants"] == 1
    assert [row["property_name"] for row in narrowed["active_tenancies"]] == ["Alpha"]


# -------------------------------------------------------- dashboard extras
def test_dashboard_exposes_extras_block(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])
    assert client.post(f"/api/v1/beds/{beds[1]['bed_id']}/reserve", headers=auth).status_code == 200
    collected = client.post(
        f"/api/v1/tenancies/{_tenancy_of(admission)}/deposit",
        headers=auth,
        json={"kind": "collected", "amount": 5000, "reason": "Security deposit"},
    )
    assert collected.status_code == 201, collected.text

    response = client.get("/api/v1/dashboard", headers=auth)
    assert response.status_code == 200, response.text
    body = response.json()
    assert "extras" in body, "DashboardOut.extras missing — wire reporting.dashboard_extras()"

    extras = body["extras"]
    assert extras["total_properties"] == 1
    assert extras["total_rooms"] == 1
    assert extras["total_beds"] == 2
    assert extras["reserved_beds"] == 1
    assert extras["maintenance_beds"] == 0
    assert extras["security_deposits"] == 5000
    assert extras["open_complaints"] == 0
    assert extras["complaints_this_month"] == 0
    assert extras["maintenance_cost_this_month"] == 0.0


def test_dashboard_extras_rent_split_stays_consistent(client, auth, property_id, room, tenant):
    """`pending_rent` + `overdue_rent` must never exceed the existing KPI.

    analytics.py computes `outstanding_dues` as
        sum(total - amount_paid for invoices if status != "paid")
    while dashboard_extras splits on balance and due date, so the two are only
    equal when every open invoice carries a balance. Assert the safe direction.
    """
    beds = _beds(client, auth, property_id, room["id"])
    prior = date.today().replace(day=1) - timedelta(days=40)
    _admit(client, auth, tenant, beds[0]["bed_id"], move_in_date=prior.isoformat())
    _invoice(client, auth, property_id, period=_period(prior))
    _invoice(client, auth, property_id, period=_period())

    body = client.get("/api/v1/dashboard", headers=auth).json()
    extras, kpis = body["extras"], body["kpis"]
    assert extras["pending_rent"] >= 0
    assert extras["overdue_rent"] > 0
    assert extras["pending_rent"] + extras["overdue_rent"] <= kpis["outstanding_dues"] + 0.01


def test_dashboard_extras_counts_complaints(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    _admit(client, auth, tenant, beds[0]["bed_id"])
    response = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={
            "property_id": property_id,
            "room_id": room["id"],
            "title": "Leaking tap",
            "category": "plumbing",
            "priority": "high",
        },
    )
    assert response.status_code == 201, response.text

    extras = client.get("/api/v1/dashboard", headers=auth).json()["extras"]
    assert extras["open_complaints"] == 1
    assert extras["complaints_this_month"] == 1


# ------------------------------------------------------- cross-org isolation
def test_reports_never_leak_rows_across_orgs(client, auth, property_id, room, tenant):
    beds = _beds(client, auth, property_id, room["id"])
    _admit(client, auth, tenant, beds[0]["bed_id"])
    assert _reports(client, auth, "occupancy")["summary"]["beds"] == 2

    registration = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Rival Stays",
            "full_name": "Rival Owner",
            "email": "rival@test.dev",
            "password": "secret123",
        },
    )
    assert registration.status_code == 201, registration.text
    rival = {"Authorization": f"Bearer {registration.json()['tokens']['access_token']}"}

    assert _reports(client, rival, "occupancy")["summary"]["beds"] == 0
    assert _reports(client, rival, "tenants")["summary"]["active_tenants"] == 0
    assert _reports(client, rival, "payments")["invoiced"] == 0

    rival_extras = client.get("/api/v1/dashboard", headers=rival).json()["extras"]
    assert rival_extras["total_properties"] == 0
    assert rival_extras["security_deposits"] == 0
