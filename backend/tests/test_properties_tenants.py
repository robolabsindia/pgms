from __future__ import annotations

from fastapi.testclient import TestClient


def test_room_and_bed_crud(client: TestClient, auth: dict, property_id: str, room: dict) -> None:
    assert room["number"] == "101"
    assert len(room["beds"]) == 2

    rooms = client.get(f"/api/v1/properties/{property_id}/rooms", headers=auth)
    assert rooms.status_code == 200
    assert len(rooms.json()) == 1

    bed_id = room["beds"][0]["id"]
    updated = client.patch(
        f"/api/v1/beds/{bed_id}", headers=auth, json={"status": "maintenance"}
    )
    assert updated.status_code == 200
    assert updated.json()["status"] == "maintenance"


def test_tenant_onboarding_and_tenancy(
    client: TestClient, auth: dict, room: dict, tenant: dict
) -> None:
    assert tenant["full_name"] == "Tenant One"

    bed_id = room["beds"][0]["id"]
    tenancy = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": bed_id,
            "rent_amount": 9000,
            "deposit_amount": 9000,
            "start_date": "2026-01-01",
        },
    )
    assert tenancy.status_code == 201, tenancy.text
    assert tenancy.json()["status"] == "active"

    refreshed = client.get(f"/api/v1/tenants/{tenant['id']}", headers=auth).json()
    assert refreshed["active_tenancy_id"] == tenancy.json()["id"]
    assert refreshed["room_number"] == "101"

    duplicate = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": room["beds"][1]["id"],
            "rent_amount": 9000,
            "start_date": "2026-02-01",
        },
    )
    assert duplicate.status_code == 409

    ended = client.post(
        f"/api/v1/tenancies/{tenancy.json()['id']}/end",
        headers=auth,
        json={"end_date": "2026-06-30", "reason": "Relocated"},
    )
    assert ended.status_code == 200
    assert ended.json()["status"] == "ended"


def test_occupied_bed_cannot_be_reassigned(
    client: TestClient, auth: dict, room: dict, tenant: dict
) -> None:
    bed_id = room["beds"][0]["id"]
    client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": bed_id,
            "rent_amount": 9000,
            "start_date": "2026-01-01",
        },
    )
    second = client.post(
        "/api/v1/tenants",
        headers=auth,
        json={"full_name": "Tenant Two", "email": "two@test.dev"},
    ).json()
    response = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": second["id"],
            "bed_id": bed_id,
            "rent_amount": 9000,
            "start_date": "2026-01-01",
        },
    )
    assert response.status_code == 409


def test_org_isolation(client: TestClient, auth: dict, property_id: str) -> None:
    other = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Other Stays",
            "full_name": "Other Owner",
            "email": "other@test.dev",
            "password": "secret123",
        },
    ).json()
    other_auth = {"Authorization": f"Bearer {other['tokens']['access_token']}"}

    assert client.get(f"/api/v1/properties/{property_id}", headers=other_auth).status_code == 404
    assert client.get("/api/v1/properties", headers=other_auth).json() == []
    assert client.get("/api/v1/tenants", headers=other_auth).json() == []


def test_tenant_cannot_access_admin_endpoints(
    client: TestClient, auth: dict, tenant: dict
) -> None:
    login = client.post(
        "/api/v1/auth/login", json={"email": "tenant@test.dev", "password": "tenant123"}
    )
    assert login.status_code == 200
    tenant_auth = {"Authorization": f"Bearer {login.json()['tokens']['access_token']}"}

    assert client.get("/api/v1/properties", headers=tenant_auth).status_code == 403
    assert client.get("/api/v1/dashboard", headers=tenant_auth).status_code == 403
