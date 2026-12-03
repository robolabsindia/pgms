from __future__ import annotations

from fastapi.testclient import TestClient


def _tenancy(client: TestClient, auth: dict, room: dict, tenant: dict) -> None:
    response = client.post(
        "/api/v1/tenancies",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": room["beds"][0]["id"],
            "rent_amount": 9000,
            "start_date": "2026-01-01",
        },
    )
    assert response.status_code == 201, response.text


def test_ticket_lifecycle(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    login = client.post(
        "/api/v1/auth/login", json={"email": "tenant@test.dev", "password": "tenant123"}
    ).json()
    tenant_auth = {"Authorization": f"Bearer {login['tokens']['access_token']}"}

    created = client.post(
        "/api/v1/tickets",
        headers=tenant_auth,
        json={
            "property_id": property_id,
            "title": "Leaking tap",
            "description": "Bathroom tap drips",
            "priority": "high",
        },
    )
    assert created.status_code == 201, created.text
    ticket = created.json()
    assert ticket["status"] == "open"
    assert ticket["room_number"] == "101"

    comment = client.post(
        f"/api/v1/tickets/{ticket['id']}/comments",
        headers=tenant_auth,
        json={"body": "It is getting worse"},
    )
    assert comment.status_code == 201

    updated = client.patch(
        f"/api/v1/tickets/{ticket['id']}", headers=auth, json={"status": "resolved"}
    )
    assert updated.status_code == 200
    assert updated.json()["status"] == "resolved"
    assert updated.json()["resolved_at"] is not None
    assert len(updated.json()["comments"]) == 1

    mine = client.get("/api/v1/me/tickets", headers=tenant_auth).json()
    assert len(mine) == 1


def test_tenant_cannot_see_other_tickets(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    ticket = client.post(
        "/api/v1/tickets",
        headers=auth,
        json={"property_id": property_id, "title": "Admin raised issue"},
    ).json()

    other = client.post(
        "/api/v1/tenants",
        headers=auth,
        json={"full_name": "Other Tenant", "email": "other-ticket@test.dev"},
    ).json()
    login = client.post(
        "/api/v1/auth/login", json={"email": "other-ticket@test.dev", "password": "tenant123"}
    ).json()
    other_auth = {"Authorization": f"Bearer {login['tokens']['access_token']}"}

    assert client.get(f"/api/v1/tickets/{ticket['id']}", headers=other_auth).status_code == 404


def test_notices_visible_to_tenants(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Water cut", "body": "Saturday", "pinned": True},
    )
    assert created.status_code == 201

    login = client.post(
        "/api/v1/auth/login", json={"email": "tenant@test.dev", "password": "tenant123"}
    ).json()
    tenant_auth = {"Authorization": f"Bearer {login['tokens']['access_token']}"}
    notices = client.get("/api/v1/notices", headers=tenant_auth).json()
    assert len(notices) == 1
    assert notices[0]["title"] == "Water cut"


def test_staff_and_attendance(
    client: TestClient, auth: dict, property_id: str
) -> None:
    staff = client.post(
        "/api/v1/staff",
        headers=auth,
        json={
            "property_id": property_id,
            "full_name": "Cook One",
            "email": "cook@test.dev",
            "designation": "Cook",
            "salary": 20000,
            "joined_on": "2025-01-01",
        },
    )
    assert staff.status_code == 201, staff.text
    staff_id = staff.json()["id"]

    attendance = client.post(
        "/api/v1/attendance",
        headers=auth,
        json={"staff_id": staff_id, "day": "2026-01-05", "status": "present"},
    )
    assert attendance.status_code == 201

    updated = client.post(
        "/api/v1/attendance",
        headers=auth,
        json={"staff_id": staff_id, "day": "2026-01-05", "status": "leave"},
    )
    assert updated.json()["status"] == "leave"

    records = client.get("/api/v1/attendance", headers=auth).json()
    assert len(records) == 1
