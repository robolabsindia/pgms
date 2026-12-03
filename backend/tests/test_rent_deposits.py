from __future__ import annotations

from datetime import date

from fastapi.testclient import TestClient

def _tenancy(client: TestClient, auth: dict, bed_id: str, tenant_id: str, rent: float = 10000) -> str:
    response = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant_id,
            "bed_id": bed_id,
            "rent_amount": rent,
            "start_date": "2026-01-01",
        },
    )
    assert response.status_code == 201, response.text
    return response.json()["id"]

def _invoice(client: TestClient, auth: dict, property_id: str, period: str = "2026-01") -> dict:
    response = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": period},
    )
    assert response.status_code == 200, response.text
    return response.json()["invoices"][0]

# ------------------------------------------------------------------ rent rules

def test_rent_rule_crud(
    client: TestClient, auth: dict, property_id: str, make_rent_rule
) -> None:
    rule = make_rent_rule(property_id, amount=12000, due_day=7)
    assert rule["scope"] == "property"
    assert rule["amount"] == 12000
    assert rule["due_day"] == 7
    assert rule["is_active"] is True

    listed = client.get(
        f"/api/v1/properties/{property_id}/rent-rules", headers=auth
    )
    assert listed.status_code == 200
    assert [row["id"] for row in listed.json()] == [rule["id"]]

    patched = client.patch(
        f"/api/v1/rent-rules/{rule['id']}",
        headers=auth,
        json={"amount": 13000, "is_active": False},
    )
    assert patched.status_code == 200, patched.text
    assert patched.json()["amount"] == 13000
    assert patched.json()["is_active"] is False

    active_only = client.get(
        f"/api/v1/properties/{property_id}/rent-rules",
        headers=auth,
        params={"active_only": True},
    ).json()
    assert active_only == []

def test_rent_rule_scoped_to_room_and_bed(
    client: TestClient, auth: dict, property_id: str, room: dict, make_rent_rule
) -> None:
    bed_id = room["beds"][0]["id"]
    room_rule = make_rent_rule(
        property_id, amount=11000, scope="room", room_id=room["id"]
    )
    assert room_rule["room_number"] == room["number"]

    bed_rule = make_rent_rule(
        property_id, amount=11500, scope="bed", bed_id=bed_id
    )
    assert bed_rule["bed_label"] == room["beds"][0]["label"]

    missing = client.post(
        f"/api/v1/properties/{property_id}/rent-rules",
        headers=auth,
        json={
            "scope": "room",
            "amount": 1,
            "effective_from": "2026-01-01",
        },
    )
    assert missing.status_code == 409

def test_rent_resolution_precedence(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict, make_rent_rule
) -> None:
    bed_id = room["beds"][0]["id"]
    tenancy_id = _tenancy(client, auth, bed_id, tenant["id"], rent=9999)

    # No agreement and no rules -> bed override (unset) -> room base rent.
    first = _invoice(client, auth, property_id, "2026-01")
    assert first["total"] == room["base_rent"]

    # A bed-scoped rule wins over room base rent.
    make_rent_rule(property_id, amount=11500, scope="bed", bed_id=bed_id)
    second = _invoice(client, auth, property_id, "2026-02")
    assert second["total"] == 11500
    assert second["notes"] == "Rent source: rule:bed"

    agreement = client.put(
        f"/api/v1/tenancies/{tenancy_id}/rent-agreement",
        headers=auth,
        json={
            "rent_amount": 12500,
            "due_day": 9,
            "effective_from": "2026-01-01",
        },
    )
    assert agreement.status_code == 200, agreement.text
    assert agreement.json()["rent_amount"] == 12500

    third = _invoice(client, auth, property_id, "2026-03")
    assert third["total"] == 12500
    assert third["notes"] == "Rent source: agreement"
    assert third["due_date"] == "2026-03-09"

def test_rent_rule_from_another_property_is_rejected(
    client: TestClient, auth: dict, property_id: str, second_property_id: str, room: dict
) -> None:
    response = client.post(
        f"/api/v1/properties/{second_property_id}/rent-rules",
        headers=auth,
        json={
            "scope": "room",
            "room_id": room["id"],
            "amount": 5000,
            "effective_from": "2026-01-01",
        },
    )
    assert response.status_code == 404

def test_rent_agreement_is_upserted(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    tenancy_id = _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])

    empty = client.get(f"/api/v1/tenancies/{tenancy_id}/rent-agreement", headers=auth)
    assert empty.status_code == 200
    assert empty.json() is None

    first = client.put(
        f"/api/v1/tenancies/{tenancy_id}/rent-agreement",
        headers=auth,
        json={"rent_amount": 10000, "effective_from": "2026-01-01"},
    ).json()
    second = client.put(
        f"/api/v1/tenancies/{tenancy_id}/rent-agreement",
        headers=auth,
        json={
            "rent_amount": 11000,
            "effective_from": "2026-01-01",
            "escalation_percent": 5,
        },
    ).json()
    assert second["id"] == first["id"]
    assert second["rent_amount"] == 11000
    assert second["escalation_percent"] == 5

def test_closed_tenancy_rejects_agreement(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    tenancy_id = _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    ended = client.post(
        f"/api/v1/tenancies/{tenancy_id}/end",
        headers=auth,
        json={"reason": "moved", "end_date": "2026-02-01"},
    )
    assert ended.status_code == 200, ended.text

    response = client.put(
        f"/api/v1/tenancies/{tenancy_id}/rent-agreement",
        headers=auth,
        json={"rent_amount": 9000, "effective_from": "2026-02-01"},
    )
    assert response.status_code == 409

# ------------------------------------------------------------------ deposits

def test_deposit_collect_and_refund(
    client: TestClient, auth: dict, room: dict, tenant: dict
) -> None:
    tenancy_id = _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])

    empty = client.get(f"/api/v1/tenancies/{tenancy_id}/deposit", headers=auth).json()
    assert empty["balance"] == 0
    assert empty["entries"] == []

    collected = client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit",
        headers=auth,
        json={"kind": "collected", "amount": 10000, "reason": "Security deposit"},
    )
    assert collected.status_code == 201, collected.text
    assert collected.json()["balance"] == 10000
    assert collected.json()["deposit_amount"] == 10000

    deducted = client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit",
        headers=auth,
        json={"kind": "deducted", "amount": 1500, "reason": "Broken fan"},
    )
    assert deducted.json()["balance"] == 8500

    refunded = client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit/refund",
        headers=auth,
        json={"reason": "Move-out settlement"},
    )
    assert refunded.status_code == 200, refunded.text
    assert refunded.json()["balance"] == 0
    assert refunded.json()["refunded"] == 8500

def test_deposit_refund_cannot_exceed_balance(
    client: TestClient, auth: dict, room: dict, tenant: dict
) -> None:
    tenancy_id = _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit",
        headers=auth,
        json={"kind": "collected", "amount": 1000},
    )
    response = client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit/refund",
        headers=auth,
        json={"amount": 5000},
    )
    assert response.status_code == 409

def test_checkout_refunds_deposit(
    client: TestClient, auth: dict, room: dict, tenant: dict
) -> None:
    tenancy_id = _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    client.post(
        f"/api/v1/tenancies/{tenancy_id}/deposit",
        headers=auth,
        json={"kind": "collected", "amount": 10000},
    )

    checked_out = client.post(
        f"/api/v1/tenancies/{tenancy_id}/check-out",
        headers=auth,
        json={"exit_reason": "Relocated", "deposit_refund": 10000},
    )
    assert checked_out.status_code == 200, checked_out.text

    admission = client.get(
        "/api/v1/admissions", headers=auth, params={"tenant_id": tenant["id"]}
    ).json()[0]
    assert admission["status"] == "completed"
    assert admission["deposit_refunded"] == 10000
    assert admission["actual_move_out_date"] is not None

# ------------------------------------------------------------------ receipts

def test_payment_gets_a_sequential_receipt_number(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    invoice = _invoice(client, auth, property_id)

    first = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 4000, "method": "cash"},
    )
    assert first.status_code == 201, first.text
    assert first.json()["receipt_number"].startswith(
        f"RCPT-{date.today():%Y%m}-"
    )

    second = client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 6000, "method": "upi"},
    )
    assert second.json()["receipt_number"] != first.json()["receipt_number"]

    receipt = client.get(
        f"/api/v1/payments/{first.json()['id']}/receipt", headers=auth
    )
    assert receipt.status_code == 200, receipt.text
    body = receipt.json()
    assert body["receipt_number"] == first.json()["receipt_number"]
    assert body["amount"] == 4000
    assert body["invoice_period"] == "2026-01"
    assert body["issued_to"] == tenant["full_name"]
    assert [line["kind"] for line in body["lines"]] == ["rent"]

# ------------------------------------------------------------------ UPI QR

def test_upi_qr_payload(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    invoice = _invoice(client, auth, property_id)
    client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": 2500, "method": "cash"},
    )

    qr = client.get(f"/api/v1/invoices/{invoice['id']}/upi-qr", headers=auth)
    assert qr.status_code == 200, qr.text
    body = qr.json()
    assert body["amount"] == 7500
    assert body["currency"] == "INR"
    assert body["upi_intent"].startswith("upi://pay?")
    assert "pa=" in body["upi_intent"]
    assert "am=7500.00" in body["upi_intent"]
    assert body["qr_svg"].startswith("<svg")

def test_upi_qr_refuses_a_paid_invoice(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    invoice = _invoice(client, auth, property_id)
    client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": invoice["total"], "method": "upi"},
    )
    response = client.get(f"/api/v1/invoices/{invoice['id']}/upi-qr", headers=auth)
    assert response.status_code == 409

# ------------------------------------------------------------------ reminders

def test_manual_reminder_is_once_per_day(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    invoice = _invoice(client, auth, property_id)

    first = client.post(
        f"/api/v1/invoices/{invoice['id']}/remind", headers=auth, json={}
    )
    assert first.status_code == 200, first.text
    assert first.json()["channel"] == "in_app"
    assert "₹" in first.json()["message"]

    again = client.post(
        f"/api/v1/invoices/{invoice['id']}/remind", headers=auth, json={}
    )
    assert again.status_code == 409

    other_channel = client.post(
        f"/api/v1/invoices/{invoice['id']}/remind",
        headers=auth,
        json={"channel": "sms", "message": "Please pay"},
    )
    assert other_channel.status_code == 200, other_channel.text

    listed = client.get(
        "/api/v1/reminders", headers=auth, params={"invoice_id": invoice["id"]}
    ).json()
    assert len(listed) == 2

def test_reminder_run_is_idempotent(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    _invoice(client, auth, property_id)

    first = client.post("/api/v1/reminders/run", headers=auth)
    assert first.status_code == 200, first.text
    assert first.json()["sent"] + first.json()["skipped"] >= 1

    second = client.post("/api/v1/reminders/run", headers=auth).json()
    assert second["sent"] == 0

def test_reminder_refused_for_settled_invoice(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    invoice = _invoice(client, auth, property_id)
    client.post(
        "/api/v1/payments",
        headers=auth,
        json={"invoice_id": invoice["id"], "amount": invoice["total"], "method": "upi"},
    )
    response = client.post(
        f"/api/v1/invoices/{invoice['id']}/remind", headers=auth, json={}
    )
    assert response.status_code == 409

# ------------------------------------------------------------------ guards

def test_rent_endpoints_reject_other_org(
    client: TestClient, auth: dict, property_id: str, make_rent_rule
) -> None:
    rule = make_rent_rule(property_id)
    outsider = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Other Org",
            "full_name": "Other Owner",
            "email": "other-rent@example.com",
            "password": "secret123",
        },
    )
    assert outsider.status_code == 201, outsider.text
    other_auth = {"Authorization": f"Bearer {outsider.json()['tokens']['access_token']}"}

    assert client.get(
        f"/api/v1/properties/{property_id}/rent-rules", headers=other_auth
    ).status_code == 404
    assert client.patch(
        f"/api/v1/rent-rules/{rule['id']}", headers=other_auth, json={"amount": 1}
    ).status_code == 404
