from __future__ import annotations

from datetime import date, timedelta

from fastapi.testclient import TestClient

BASE = "/api/v1/visitors"


def _check_in(client: TestClient, auth: dict, property_id: str, tenant_id: str, **overrides) -> dict:
    payload = {
        "property_id": property_id,
        "tenant_id": tenant_id,
        "full_name": "Guest One",
        "phone": "9000000001",
        "relation": "friend",
        "purpose": "Study group",
    }
    payload.update(overrides)
    response = client.post(f"{BASE}/check-in", headers=auth, json=payload)
    assert response.status_code == 201, response.text
    return response.json()


def test_check_in_sets_status_and_timestamp(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    assert visitor["status"] == "checked_in"
    assert visitor["checked_in_at"] is not None
    assert visitor["checked_out_at"] is None
    assert visitor["tenant_name"] == tenant["full_name"]


def test_check_in_unknown_property_is_404(client, auth, tenant):
    response = client.post(
        f"{BASE}/check-in",
        headers=auth,
        json={"property_id": "nope", "tenant_id": tenant["id"], "full_name": "Guest"},
    )
    assert response.status_code == 404


def test_register_expected_then_check_in(client, auth, property_id, tenant):
    response = client.post(
        BASE,
        headers=auth,
        json={
            "property_id": property_id,
            "tenant_id": tenant["id"],
            "full_name": "Expected Guest",
            "expected_at": "2026-12-24T18:00:00",
        },
    )
    assert response.status_code == 201, response.text
    visitor = response.json()
    assert visitor["status"] == "expected"
    assert visitor["checked_in_at"] is None

    admitted = client.post(f"{BASE}/{visitor['id']}/check-in", headers=auth)
    assert admitted.status_code == 200, admitted.text
    assert admitted.json()["status"] == "checked_in"

    again = client.post(f"{BASE}/{visitor['id']}/check-in", headers=auth)
    assert again.status_code == 409


def test_double_check_in_conflicts(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    response = client.post(f"{BASE}/{visitor['id']}/check-in", headers=auth)
    assert response.status_code == 409


def test_check_out_requires_check_in(client, auth, property_id, tenant):
    response = client.post(
        BASE,
        headers=auth,
        json={"property_id": property_id, "tenant_id": tenant["id"], "full_name": "Ghost"},
    )
    pending = response.json()
    refused = client.post(f"{BASE}/{pending['id']}/check-out", headers=auth)
    assert refused.status_code == 409


def test_check_out_closes_the_visit(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    response = client.post(
        f"{BASE}/{visitor['id']}/check-out", headers=auth, json={"note": "Left at 8pm"}
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["status"] == "checked_out"
    assert body["checked_out_at"] is not None

    logs = client.get(f"{BASE}/{visitor['id']}/logs", headers=auth).json()
    actions = [entry["action"] for entry in logs]
    assert actions == ["checked_in", "checked_out"]
    assert logs[-1]["note"] == "Left at 8pm"
    assert logs[-1]["actor_name"] is not None


def test_deny_blocks_later_check_in(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    denied = client.post(f"{BASE}/{visitor['id']}/deny", headers=auth, json={"note": "No ID"})
    assert denied.status_code == 200
    assert denied.json()["status"] == "denied"

    retry = client.post(f"{BASE}/{visitor['id']}/check-in", headers=auth)
    assert retry.status_code == 409


def test_blacklisted_visitor_cannot_be_admitted(client, auth, property_id, tenant):
    response = client.post(
        BASE,
        headers=auth,
        json={"property_id": property_id, "tenant_id": tenant["id"], "full_name": "Repeat"},
    )
    pending = response.json()
    client.patch(f"{BASE}/{pending['id']}", headers=auth, json={"is_blacklisted": True})
    blocked = client.post(f"{BASE}/{pending['id']}/check-in", headers=auth)
    assert blocked.status_code == 403


def test_cancel_only_applies_to_expected(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    response = client.post(f"{BASE}/{visitor['id']}/cancel", headers=auth)
    assert response.status_code == 409

    created = client.post(
        BASE,
        headers=auth,
        json={"property_id": property_id, "tenant_id": tenant["id"], "full_name": "Later"},
    ).json()
    cancelled = client.post(f"{BASE}/{created['id']}/cancel", headers=auth)
    assert cancelled.status_code == 200
    assert cancelled.json()["status"] == "cancelled"


def test_list_filters_and_stats(client, auth, property_id, tenant, second_property_id):
    on_site = _check_in(client, auth, property_id, tenant["id"], full_name="On Site")
    left = _check_in(client, auth, property_id, tenant["id"], full_name="Left")
    client.post(f"{BASE}/{left['id']}/check-out", headers=auth, json={})
    _check_in(client, auth, second_property_id, tenant["id"], full_name="Other Property")

    everything = client.get(BASE, headers=auth).json()
    assert {row["full_name"] for row in everything} == {"On Site", "Left", "Other Property"}

    scoped = client.get(BASE, headers=auth, params={"property_id": property_id}).json()
    assert len(scoped) == 2

    checked_in = client.get(BASE, headers=auth, params={"status": "checked_in"}).json()
    assert {row["full_name"] for row in checked_in} == {"On Site", "Other Property"}

    found = client.get(BASE, headers=auth, params={"search": "site"}).json()
    assert [row["id"] for row in found] == [on_site["id"]]

    today = date.today().isoformat()
    on_day = client.get(BASE, headers=auth, params={"on": today}).json()
    assert len(on_day) == 3

    stats = client.get(f"{BASE}/stats", headers=auth, params={"property_id": property_id}).json()
    assert stats["on_site"] == 1
    assert stats["checked_out_today"] == 1
    assert stats["total"] == 2


def test_update_visitor_details(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    response = client.patch(
        f"{BASE}/{visitor['id']}",
        headers=auth,
        json={"purpose": "Interview", "vehicle_no": "KA01AB1234", "badge_no": "V-12"},
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["purpose"] == "Interview"
    assert body["vehicle_no"] == "KA01AB1234"
    assert body["badge_no"] == "V-12"

    logs = client.get(f"{BASE}/{visitor['id']}/logs", headers=auth).json()
    assert [entry["action"] for entry in logs] == ["checked_in", "updated"]


def test_photo_upload_records_a_document(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    response = client.post(
        f"{BASE}/{visitor['id']}/photo",
        headers=auth,
        files={"file": ("guest.png", b"\x89PNG\r\n\x1a\n fake", "image/png")},
    )
    assert response.status_code == 200, response.text
    assert response.json()["photo_url"]

    docs = client.get(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "visitor", "owner_id": visitor["id"]},
    )
    assert docs.status_code == 200, docs.text
    assert len(docs.json()) == 1


def test_delete_removes_visitor_and_logs(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    deleted = client.delete(f"{BASE}/{visitor['id']}", headers=auth)
    assert deleted.status_code == 204

    assert client.get(f"{BASE}/{visitor['id']}", headers=auth).status_code == 404


def test_resident_sees_only_their_own_visitors(client, auth, property_id, tenant, make_tenant):
    mine = _check_in(client, auth, property_id, tenant["id"], full_name="My Guest")
    other_tenant = make_tenant("Second Tenant", "tenant2@test.dev")
    _check_in(client, auth, property_id, other_tenant["id"], full_name="Their Guest")

    login = client.post(
        "/api/v1/auth/login",
        json={"email": tenant["email"], "password": "tenant123"},
    )
    assert login.status_code == 200, login.text
    resident = {"Authorization": f"Bearer {login.json()['tokens']['access_token']}"}

    response = client.get("/api/v1/me/visitors", headers=resident)
    assert response.status_code == 200, response.text
    rows = response.json()
    assert [row["id"] for row in rows] == [mine["id"]]

    denied = client.get("/api/v1/me/visitors", headers=auth)
    assert denied.status_code == 403


def test_visitor_from_another_org_is_invisible(client, auth, property_id, tenant):
    visitor = _check_in(client, auth, property_id, tenant["id"])
    other = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Rival Stays",
            "full_name": "Other Owner",
            "email": "rival@test.dev",
            "password": "secret123",
        },
    )
    assert other.status_code == 201, other.text
    rival = {"Authorization": f"Bearer {other.json()['tokens']['access_token']}"}

    assert client.get(f"{BASE}/{visitor['id']}", headers=rival).status_code == 404
    assert client.get(BASE, headers=rival).json() == []
