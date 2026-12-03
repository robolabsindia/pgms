from __future__ import annotations

from datetime import date, timedelta

from fastapi.testclient import TestClient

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
