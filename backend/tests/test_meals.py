from __future__ import annotations

from datetime import date, datetime, time, timedelta

import pytest
from fastapi.testclient import TestClient

from app.api.v1 import operations


@pytest.fixture(autouse=True)
def _early_meal_clock(monkeypatch: pytest.MonkeyPatch) -> None:
    """Keep today's lunch in the future so existing scenarios are time-independent."""
    monkeypatch.setattr(
        operations, "_meal_now", lambda: datetime.combine(date.today(), time(0, 1))
    )

def _tenancy(client: TestClient, auth: dict, bed_id: str, tenant_id: str) -> None:
    response = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant_id,
            "bed_id": bed_id,
            "rent_amount": 9000,
            "start_date": "2026-01-01",
        },
    )
    assert response.status_code == 201, response.text

def _tenant_auth(client: TestClient, email: str = "tenant@test.dev") -> dict[str, str]:
    login = client.post(
        "/api/v1/auth/login", json={"email": email, "password": "tenant123"}
    ).json()
    return {"Authorization": f"Bearer {login['tokens']['access_token']}"}

def _meal(client: TestClient, auth: dict, property_id: str, **overrides) -> dict:
    payload = {
        "property_id": property_id,
        "served_on": date.today().isoformat(),
        "meal_type": "lunch",
        "title": "South Indian thali",
        "menu": "Rice\nSambar\nCurd",
        "serves_at": "13:00",
    }
    payload.update(overrides)
    response = client.post("/api/v1/meals", headers=auth, json=payload)
    assert response.status_code == 201, response.text
    return response.json()

def test_meal_visible_to_resident(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    meal = _meal(client, auth, property_id)
    assert meal["joining_count"] == 0
    assert meal["total_tenants"] == 1

    tenant_auth = _tenant_auth(client)
    meals = client.get("/api/v1/meals", headers=tenant_auth).json()
    assert len(meals) == 1
    assert meals[0]["title"] == "South Indian thali"
    assert meals[0]["my_response"] is None

def test_rsvp_upsert_and_headcount(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    meal = _meal(client, auth, property_id)
    tenant_auth = _tenant_auth(client)

    joined = client.put(
        f"/api/v1/meals/{meal['id']}/rsvp",
        headers=tenant_auth,
        json={"status": "joining", "note": "On my way"},
    )
    assert joined.status_code == 200, joined.text
    assert joined.json()["joining_count"] == 1
    assert joined.json()["my_response"]["status"] == "joining"

    switched = client.put(
        f"/api/v1/meals/{meal['id']}/rsvp",
        headers=tenant_auth,
        json={"status": "skipping", "note": "Eating out"},
    )
    assert switched.status_code == 200
    assert switched.json()["joining_count"] == 0
    assert switched.json()["skipping_count"] == 1
    assert switched.json()["my_response"]["note"] == "Eating out"

    headcount = client.get(
        "/api/v1/meals/headcount", headers=auth, params={"day": date.today().isoformat()}
    ).json()
    assert len(headcount) == 1
    assert headcount[0]["joining"] == 0
    assert headcount[0]["skipping"] == 1
    assert headcount[0]["no_response"] == 0

    responses = client.get(f"/api/v1/meals/{meal['id']}/responses", headers=auth).json()
    assert len(responses) == 1
    assert responses[0]["tenant_name"] == "Tenant One"

    cleared = client.delete(f"/api/v1/meals/{meal['id']}/rsvp", headers=tenant_auth)
    assert cleared.status_code == 204
    assert client.get(f"/api/v1/meals/{meal['id']}", headers=auth).json()["skipping_count"] == 0

def test_unpublished_meal_hidden_from_residents(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    meal = _meal(client, auth, property_id, is_published=False)
    tenant_auth = _tenant_auth(client)

    assert client.get("/api/v1/meals", headers=tenant_auth).json() == []
    assert client.get(f"/api/v1/meals/{meal['id']}", headers=tenant_auth).status_code == 404
    assert len(client.get("/api/v1/meals", headers=auth).json()) == 1

def test_meal_scoped_to_resident_property(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    other_property = client.post(
        "/api/v1/properties",
        headers=auth,
        json={"name": "Lakeview", "city": "Bengaluru", "late_fee_flat": 100, "fine_grace_days": 0},
    ).json()
    other_meal = _meal(client, auth, other_property["id"], meal_type="dinner", title="Chapati")

    tenant_auth = _tenant_auth(client)
    assert client.get("/api/v1/meals", headers=tenant_auth).json() == []
    assert client.get(f"/api/v1/meals/{other_meal['id']}", headers=tenant_auth).status_code == 404

def test_resident_cannot_manage_meals(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    tenant_auth = _tenant_auth(client)
    response = client.post(
        "/api/v1/meals",
        headers=tenant_auth,
        json={
            "property_id": property_id,
            "served_on": date.today().isoformat(),
            "meal_type": "lunch",
            "title": "Sneaky lunch",
        },
    )
    assert response.status_code == 403

def test_duplicate_meal_slot_conflicts(
    client: TestClient, auth: dict, property_id: str
) -> None:
    _meal(client, auth, property_id)
    duplicate = client.post(
        "/api/v1/meals",
        headers=auth,
        json={
            "property_id": property_id,
            "served_on": date.today().isoformat(),
            "meal_type": "lunch",
            "title": "Second lunch",
        },
    )
    assert duplicate.status_code == 409

def test_rsvp_closed_after_deadline(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room["beds"][0]["id"], tenant["id"])
    meal = _meal(client, auth, property_id, rsvp_deadline="2020-01-01T00:00:00")
    tenant_auth = _tenant_auth(client)
    response = client.put(
        f"/api/v1/meals/{meal['id']}/rsvp", headers=tenant_auth, json={"status": "joining"}
    )
    assert response.status_code == 409

def test_meal_update_and_delete(
    client: TestClient, auth: dict, property_id: str
) -> None:
    meal = _meal(client, auth, property_id)
    tomorrow = (date.today() + timedelta(days=1)).isoformat()
    updated = client.patch(
        f"/api/v1/meals/{meal['id']}",
        headers=auth,
        json={"served_on": tomorrow, "title": "Thali (updated)"},
    )
    assert updated.status_code == 200, updated.text
    assert updated.json()["served_on"] == tomorrow
    assert updated.json()["title"] == "Thali (updated)"

    assert client.delete(f"/api/v1/meals/{meal['id']}", headers=auth).status_code == 204
    assert client.get(f"/api/v1/meals/{meal['id']}", headers=auth).status_code == 404


def test_cannot_plan_a_meal_for_a_past_day(
    client: TestClient, auth: dict, property_id: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(operations, "_meal_now", lambda: datetime(2026, 12, 3, 20, 0))
    response = client.post(
        "/api/v1/meals",
        headers=auth,
        json={
            "property_id": property_id,
            "served_on": "2026-12-02",
            "meal_type": "dinner",
            "title": "Yesterday's dinner",
            "serves_at": "20:00",
        },
    )
    assert response.status_code == 409
    assert "past" in response.json()["detail"].lower()


def test_cannot_plan_breakfast_or_lunch_after_serving_time(
    client: TestClient, auth: dict, property_id: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(operations, "_meal_now", lambda: datetime(2026, 12, 3, 20, 0))
    for meal_type, serves_at in (("breakfast", "08:00"), ("lunch", "13:00"), ("breakfast", "")):
        response = client.post(
            "/api/v1/meals",
            headers=auth,
            json={
                "property_id": property_id,
                "served_on": "2026-12-03",
                "meal_type": meal_type,
                "title": f"Late {meal_type}",
                "serves_at": serves_at,
            },
        )
        assert response.status_code == 409, response.text
        assert "past" in response.json()["detail"].lower()


def test_can_plan_a_later_slot_today_or_any_slot_tomorrow(
    client: TestClient, auth: dict, property_id: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(operations, "_meal_now", lambda: datetime(2026, 12, 3, 20, 0))
    dinner = _meal(
        client,
        auth,
        property_id,
        served_on="2026-12-03",
        meal_type="dinner",
        serves_at="21:00",
    )
    assert dinner["serves_at"] == "21:00"
    breakfast = _meal(
        client,
        auth,
        property_id,
        served_on="2026-12-04",
        meal_type="breakfast",
        serves_at="08:00",
    )
    assert breakfast["served_on"] == "2026-12-04"


def test_cannot_reschedule_a_meal_into_the_past(
    client: TestClient, auth: dict, property_id: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(operations, "_meal_now", lambda: datetime(2026, 12, 3, 20, 0))
    meal = _meal(
        client,
        auth,
        property_id,
        served_on="2026-12-04",
        meal_type="dinner",
        serves_at="20:00",
    )

    monkeypatch.setattr(operations, "_meal_now", lambda: datetime(2026, 12, 5, 20, 0))
    reschedule = client.patch(
        f"/api/v1/meals/{meal['id']}", headers=auth, json={"serves_at": "18:00"}
    )
    assert reschedule.status_code == 409

    # Editing non-scheduling fields of an older meal remains possible.
    edit = client.patch(
        f"/api/v1/meals/{meal['id']}", headers=auth, json={"title": "Dinner (edited)"}
    )
    assert edit.status_code == 200


def test_rejects_invalid_serves_at_format(
    client: TestClient, auth: dict, property_id: str
) -> None:
    response = client.post(
        "/api/v1/meals",
        headers=auth,
        json={
            "property_id": property_id,
            "served_on": (date.today() + timedelta(days=1)).isoformat(),
            "meal_type": "lunch",
            "title": "Invalid time",
            "serves_at": "25:00",
        },
    )
    assert response.status_code == 422
