from __future__ import annotations

from datetime import date, timedelta

from fastapi.testclient import TestClient


def _setup_tenancy(client: TestClient, auth: dict, room: dict, tenant: dict) -> str:
    response = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": room["beds"][0]["id"],
            "rent_amount": 10000,
            "start_date": "2026-01-01",
        },
    )
    assert response.status_code == 201, response.text
    return response.json()["id"]


def test_generate_invoices_is_idempotent(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)

    first = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    )
    assert first.status_code == 200, first.text
    assert first.json()["created"] == 1
    assert first.json()["invoices"][0]["total"] == 10000

    second = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    )
    assert second.json()["created"] == 0
    assert second.json()["skipped"] == 1


def test_partial_then_full_payment(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    invoice = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    ).json()["invoices"][0]

    partial = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 4000, "method": "cash"},
    )
    assert partial.status_code == 201, partial.text

    after_partial = client.get(f"/api/v1/invoices/{invoice['id']}", headers=auth).json()
    assert after_partial["status"] == "partial"
    assert after_partial["amount_paid"] == 4000

    overpay = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 99999},
    )
    assert overpay.status_code == 409

    final = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 6000, "method": "upi"},
    )
    assert final.status_code == 201
    after_full = client.get(f"/api/v1/invoices/{invoice['id']}", headers=auth).json()
    assert after_full["status"] == "paid"


def test_late_fee_applied_after_grace(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    invoice = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    ).json()["invoices"][0]

    applied = client.post(
        f"/api/v1/properties/{property_id}/invoices/apply-fines", headers=auth
    )
    assert applied.status_code == 200
    assert applied.json()["applied"] == 1

    refreshed = client.get(f"/api/v1/invoices/{invoice['id']}", headers=auth).json()
    assert refreshed["fine_total"] == 100
    assert refreshed["total"] == 10100

    again = client.post(f"/api/v1/properties/{property_id}/invoices/apply-fines", headers=auth)
    assert again.json()["applied"] == 0


def test_tenant_checkout_and_ledger(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    invoice = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    ).json()["invoices"][0]

    login = client.post(
        "/api/v1/auth/login", json={"email": "tenant@test.dev", "password": "tenant123"}
    ).json()
    tenant_auth = {"Authorization": f"Bearer {login['tokens']['access_token']}"}

    mine = client.get("/api/v1/me/invoices", headers=tenant_auth)
    assert mine.status_code == 200
    assert len(mine.json()) == 1

    checkout = client.post(
        "/api/v1/payments/checkout",
        headers=tenant_auth,
        json={"invoice_id": invoice["id"], "amount": 10000, "method": "upi"},
    )
    assert checkout.status_code == 200, checkout.text
    assert checkout.json()["receipt_number"].startswith("MOCKPAY-")
    assert checkout.json()["invoice"]["status"] == "paid"

    ledger = client.get("/api/v1/me/payments", headers=tenant_auth).json()
    assert len(ledger) == 1


def test_tenant_cannot_pay_another_tenants_invoice(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    invoice = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    ).json()["invoices"][0]

    other = client.post(
        "/api/v1/tenants",
        headers=auth,
        json={"full_name": "Other Tenant", "email": "other-tenant@test.dev"},
    ).json()
    login = client.post(
        "/api/v1/auth/login", json={"email": "other-tenant@test.dev", "password": "tenant123"}
    ).json()
    other_auth = {"Authorization": f"Bearer {login['tokens']['access_token']}"}

    response = client.post(
        "/api/v1/payments/checkout",
        headers=other_auth,
        json={"invoice_id": invoice["id"], "amount": 100},
    )
    assert response.status_code == 404


def test_utility_reading_billed_into_invoice(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    reading = client.post(
        "/api/v1/utilities",
        headers=auth,
        json={
            "property_id": property_id,
            "room_id": room["id"],
            "kind": "electricity",
            "units": 50,
            "rate_per_unit": 8,
            "reading_date": "2026-01-05",
        },
    )
    assert reading.status_code == 201, reading.text

    invoice = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    ).json()["invoices"][0]
    assert invoice["total"] == 10400
    kinds = {line["kind"] for line in invoice["lines"]}
    assert kinds == {"rent", "utility"}


def test_dashboard_returns_kpis(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _setup_tenancy(client, auth, room, tenant)
    client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": date.today().strftime("%Y-%m")},
    )
    client.post(
        "/api/v1/expenses",
        headers=auth,
        json={
            "property_id": property_id,
            "category": "maintenance",
            "amount": 1500,
            "spent_on": date.today().isoformat(),
        },
    )

    dashboard = client.get("/api/v1/dashboard", headers=auth)
    assert dashboard.status_code == 200, dashboard.text
    body = dashboard.json()
    assert body["kpis"]["total_beds"] == 2
    assert body["kpis"]["occupied_beds"] == 1
    assert body["kpis"]["occupancy_rate"] == 50.0
    assert body["kpis"]["monthly_expenses"] == 1500
    assert len(body["occupancy_trend"]) == 6
    assert len(body["revenue_forecast"]) == 3
    assert body["property_breakdown"][0]["name"] == "Sunrise"
