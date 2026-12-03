from __future__ import annotations

import io
from datetime import date, timedelta

from fastapi.testclient import TestClient

TODAY = date.today()


def _expense(client: TestClient, auth: dict, property_id: str, **overrides) -> dict:
    payload = {
        "property_id": property_id,
        "category": "electricity",
        "description": "Monthly power bill",
        "amount": 2400,
        "spent_on": TODAY.isoformat(),
    }
    payload.update(overrides)
    response = client.post("/api/v1/expenses", headers=auth, json=payload)
    assert response.status_code == 201, response.text
    return response.json()


def test_expense_defaults_and_detail(client: TestClient, auth: dict, property_id: str) -> None:
    expense = _expense(client, auth, property_id)
    assert expense["vendor"] == ""
    assert expense["payment_method"] == "cash"
    assert expense["is_recurring"] is False
    assert expense["recurrence"] is None
    assert expense["next_due_on"] is None
    assert expense["paid_at"] is None
    assert expense["bill_id"] is None


def test_recurring_expense_schedules_next_due(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(
        client, auth, property_id, is_recurring=True, recurrence="monthly", spent_on="2026-01-15"
    )
    assert expense["next_due_on"] == "2026-02-15"


def test_recurring_expense_needs_a_recurrence(
    client: TestClient, auth: dict, property_id: str
) -> None:
    response = client.post(
        "/api/v1/expenses",
        headers=auth,
        json={
            "property_id": property_id,
            "category": "water",
            "amount": 500,
            "spent_on": TODAY.isoformat(),
            "is_recurring": True,
        },
    )
    assert response.status_code == 400, response.text


def test_patch_expense_clears_schedule_when_not_recurring(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(client, auth, property_id, is_recurring=True, recurrence="weekly")
    assert expense["next_due_on"] is not None
    response = client.patch(
        f"/api/v1/expenses/{expense['id']}",
        headers=auth,
        json={"is_recurring": False, "amount": 3000},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["amount"] == 3000
    assert body["next_due_on"] is None


def test_roll_recurring_creates_next_period(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(
        client, auth, property_id, is_recurring=True, recurrence="monthly", spent_on="2026-01-10"
    )
    response = client.post(f"/api/v1/expenses/{expense['id']}/roll-recurring", headers=auth)
    assert response.status_code == 201, response.text
    clone = response.json()
    assert clone["spent_on"] == "2026-02-10"
    assert clone["next_due_on"] == "2026-03-10"
    assert clone["amount"] == expense["amount"]
    assert clone["id"] != expense["id"]


def test_roll_recurring_rejects_one_offs(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(client, auth, property_id)
    response = client.post(f"/api/v1/expenses/{expense['id']}/roll-recurring", headers=auth)
    assert response.status_code == 400, response.text


def test_expense_summary_groups_by_category(
    client: TestClient, auth: dict, property_id: str
) -> None:
    _expense(client, auth, property_id, category="electricity", amount=1000)
    _expense(client, auth, property_id, category="electricity", amount=500)
    _expense(client, auth, property_id, category="water", amount=250)
    response = client.get(
        "/api/v1/expenses/summary",
        headers=auth,
        params={"period": TODAY.strftime("%Y-%m"), "property_id": property_id},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["total"] == 1750
    assert body["count"] == 3
    assert body["unpaid"] == 1750
    categories = {row["category"]: row for row in body["rows"]}
    assert categories["electricity"]["total"] == 1500
    assert categories["electricity"]["count"] == 2


def test_expense_summary_counts_paid(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(client, auth, property_id, amount=800)
    assert client.post(f"/api/v1/expenses/{expense['id']}/mark-paid", headers=auth).status_code == 200
    body = client.get(
        "/api/v1/expenses/summary",
        headers=auth,
        params={"period": TODAY.strftime("%Y-%m"), "property_id": property_id},
    ).json()
    assert body["paid"] == 800
    assert body["unpaid"] == 0


def test_upload_bill_links_document(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(client, auth, property_id)
    response = client.post(
        f"/api/v1/expenses/{expense['id']}/bill",
        headers=auth,
        files={"file": ("bill.pdf", io.BytesIO(b"%PDF-1.4 fake"), "application/pdf")},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["bill_id"]

    docs = client.get(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "expense", "owner_id": expense["id"]},
    ).json()
    assert len(docs) == 1
    assert docs[0]["kind"] == "expense_bill"


def test_expense_filters(client: TestClient, auth: dict, property_id: str) -> None:
    _expense(client, auth, property_id, category="groceries", is_recurring=True, recurrence="monthly")
    _expense(client, auth, property_id, category="maintenance")
    recurring = client.get(
        "/api/v1/expenses", headers=auth, params={"property_id": property_id, "recurring": True}
    ).json()
    assert [row["category"] for row in recurring] == ["groceries"]
    groceries = client.get(
        "/api/v1/expenses", headers=auth, params={"category": "groceries"}
    ).json()
    assert len(groceries) == 1


def test_expense_cross_org_is_404(
    client: TestClient, auth: dict, property_id: str
) -> None:
    expense = _expense(client, auth, property_id)
    other = client.post(
        "/api/v1/auth/register",
        json={"org_name": "Other Org", "full_name": "Other Owner", "email": "o@x.dev", "password": "secret123"},
    )
    assert other.status_code == 201, other.text
    other_auth = {"Authorization": f"Bearer {other.json()['tokens']['access_token']}"}
    assert client.patch(
        f"/api/v1/expenses/{expense['id']}", headers=other_auth, json={"amount": 1}
    ).status_code == 404


def test_ticket_cost_rolls_up_from_activities(
    client: TestClient, auth: dict, property_id: str
) -> None:
    ticket = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Leaking tap", "category": "plumbing"},
    ).json()
    assert ticket["cost"] == 0
    assert ticket["sla_due_at"] is None

    first = client.post(
        f"/api/v1/tickets/{ticket['id']}/activities",
        headers=auth,
        json={"action": "visit", "notes": "Replaced washer", "cost": 250},
    )
    assert first.status_code == 201, first.text
    assert first.json()["staff_name"]

    second = client.post(
        f"/api/v1/tickets/{ticket['id']}/activities",
        headers=auth,
        json={"action": "part", "notes": "New tap", "cost": 750},
    )
    assert second.status_code == 201, second.text

    detail = client.get(f"/api/v1/tickets/{ticket['id']}", headers=auth).json()
    assert detail["cost"] == 1000

    timeline = client.get(f"/api/v1/tickets/{ticket['id']}/activities", headers=auth).json()
    assert [row["cost"] for row in timeline] == [250, 750]


def test_ticket_patch_accepts_cost_and_resolution(
    client: TestClient, auth: dict, property_id: str
) -> None:
    ticket = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Broken fan", "category": "electrical"},
    ).json()
    response = client.patch(
        f"/api/v1/tickets/{ticket['id']}",
        headers=auth,
        json={
            "status": "resolved",
            "cost": 420,
            "resolution_notes": "Replaced regulator",
            "sla_due_at": (TODAY + timedelta(days=2)).isoformat() + "T10:00:00",
        },
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["cost"] == 420
    assert body["resolution_notes"] == "Replaced regulator"
    assert body["sla_due_at"].startswith((TODAY + timedelta(days=2)).isoformat())
    assert body["resolved_at"]


def test_delete_activity_reverses_ticket_cost(
    client: TestClient, auth: dict, property_id: str
) -> None:
    ticket = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Wiring fault", "category": "electrical"},
    ).json()
    activity = client.post(
        f"/api/v1/tickets/{ticket['id']}/activities",
        headers=auth,
        json={"action": "repair", "cost": 600},
    ).json()
    assert client.get(f"/api/v1/tickets/{ticket['id']}", headers=auth).json()["cost"] == 600
    assert (
        client.delete(
            f"/api/v1/tickets/{ticket['id']}/activities/{activity['id']}", headers=auth
        ).status_code
        == 204
    )
    assert client.get(f"/api/v1/tickets/{ticket['id']}", headers=auth).json()["cost"] == 0


def test_income_expense_reconciles(client: TestClient, auth: dict, property_id: str) -> None:
    _expense(client, auth, property_id, category="electricity", amount=1200, spent_on="2026-01-05")
    _expense(client, auth, property_id, category="water", amount=300, spent_on="2026-02-05")
    response = client.get(
        "/api/v1/reports/income-expense",
        headers=auth,
        params={"date_from": "2026-01-01", "date_to": "2026-02-28", "property_id": property_id},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["expense"] == 1500
    assert body["income"] == 0
    assert body["net"] == -1500
    buckets = {row["label"]: row for row in body["buckets"]}
    assert buckets["2026-01"]["expense"] == 1200
    assert buckets["2026-02"]["expense"] == 300
    categories = {row["category"]: row["total"] for row in body["expense_by_category"]}
    assert categories == {"electricity": 1200, "water": 300}


def test_maintenance_report_buckets_costs(
    client: TestClient, auth: dict, property_id: str
) -> None:
    first = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Fan fault", "category": "electrical"},
    ).json()
    second = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Tap leak", "category": "plumbing"},
    ).json()
    client.patch(f"/api/v1/tickets/{first['id']}", headers=auth, json={"cost": 400})
    client.patch(
        f"/api/v1/tickets/{second['id']}", headers=auth, json={"status": "resolved", "cost": 150}
    )

    body = client.get(
        "/api/v1/reports/maintenance",
        headers=auth,
        params={"property_id": property_id},
    ).json()
    assert body["total_cost"] == 550
    assert body["open_tickets"] == 1
    assert body["resolved_tickets"] == 1
    costs = {row["category"]: row["total"] for row in body["by_category"]}
    assert costs == {"electrical": 400, "plumbing": 150}
    assert body["by_staff"] == []


def test_expense_summary_rejects_bad_period(
    client: TestClient, auth: dict, property_id: str
) -> None:
    response = client.get("/api/v1/expenses/summary", headers=auth, params={"period": "nope"})
    assert response.status_code == 404
