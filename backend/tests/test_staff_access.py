"""Phase 7: staff permissions, property scoping, revocable sessions and the audit log."""

from __future__ import annotations

from datetime import date

from fastapi.testclient import TestClient


def _staff(client: TestClient, auth: dict, property_id: str, **kw) -> dict:
    payload = {
        "property_id": property_id,
        "full_name": kw.pop("full_name", "Warden Rao"),
        "email": kw.pop("email", "warden@pgms.dev"),
        "phone": "9000000001",
        "password": "warden123",
        "designation": kw.pop("designation", "Warden"),
        "salary": 25000,
        "joined_on": "2025-01-01",
    }
    payload.update(kw)
    resp = client.post("/api/v1/staff", json=payload, headers=auth)
    assert resp.status_code == 201, resp.text
    return resp.json()


def _login(client: TestClient, email: str, password: str) -> tuple[dict, dict]:
    resp = client.post("/api/v1/auth/login", json={"email": email, "password": password})
    assert resp.status_code == 200, resp.text
    body = resp.json()
    return {"Authorization": f"Bearer {body['tokens']['access_token']}"}, body["tokens"]


# ---------- staff CRUD, roles and permissions ----------

def test_create_staff_grants_permissions_and_scope(client, auth, property_id):
    member = _staff(
        client,
        auth,
        property_id,
        permissions=["maintenance.manage", "visitors.manage"],
        responsibilities="Night shift rounds",
    )
    assert member["full_name"] == "Warden Rao"
    assert member["property_name"]
    assert set(member["permissions"]) == {"maintenance.manage", "visitors.manage"}
    assert member["is_active"] is True
    assert member["access_property_ids"] == []


def test_create_staff_rejects_unknown_permission(client, auth, property_id):
    resp = client.post(
        "/api/v1/staff",
        json={
            "property_id": property_id,
            "full_name": "Bad Grant",
            "email": "bad@pgms.dev",
            "password": "badgrant1",
            "joined_on": "2025-01-01",
            "permissions": ["nuclear.launch"],
        },
        headers=auth,
    )
    assert resp.status_code == 400
    assert "nuclear.launch" in resp.json()["detail"]


def test_create_staff_rejects_duplicate_email(client, auth, property_id):
    _staff(client, auth, property_id)
    resp = client.post(
        "/api/v1/staff",
        json={
            "property_id": property_id,
            "full_name": "Second Warden",
            "email": "warden@pgms.dev",
            "password": "warden123",
            "joined_on": "2025-01-01",
        },
        headers=auth,
    )
    assert resp.status_code == 409


def test_update_staff_permissions_and_deactivate(client, auth, property_id):
    member = _staff(client, auth, property_id)

    resp = client.patch(
        f"/api/v1/staff/{member['id']}",
        json={"permissions": ["expenses.manage"], "role": "accountant"},
        headers=auth,
    )
    assert resp.status_code == 200, resp.text
    body = resp.json()
    assert body["permissions"] == ["expenses.manage"]
    assert body["role"] == "accountant"

    resp = client.delete(f"/api/v1/staff/{member['id']}", headers=auth)
    assert resp.status_code == 204

    active = client.get("/api/v1/staff", headers=auth).json()
    assert [row["id"] for row in active] == []

    every = client.get("/api/v1/staff?include_inactive=true", headers=auth).json()
    assert [row["id"] for row in every] == [member["id"]]
    assert every[0]["is_active"] is False


def test_deactivated_staff_cannot_log_in(client, auth, property_id):
    member = _staff(client, auth, property_id)
    client.delete(f"/api/v1/staff/{member['id']}", headers=auth)

    resp = client.post(
        "/api/v1/auth/login", json={"email": "warden@pgms.dev", "password": "warden123"}
    )
    assert resp.status_code == 403


def test_staff_cannot_manage_staff(client, auth, property_id):
    """`staff.manage` is admin-only, so a plain staff token is rejected."""
    _staff(client, auth, property_id, permissions=["maintenance.manage"])
    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")

    resp = client.post(
        "/api/v1/staff",
        json={
            "property_id": property_id,
            "full_name": "Sneaky",
            "email": "sneaky@pgms.dev",
            "password": "sneaky123",
            "joined_on": "2025-01-01",
        },
        headers=staff_auth,
    )
    assert resp.status_code == 403


def test_my_access_reflects_grants(client, auth, property_id):
    owner_access = client.get("/api/v1/permissions", headers=auth).json()
    assert owner_access["role"] == "owner"
    assert owner_access["all_properties"] is True
    assert "staff.manage" in owner_access["permissions"]

    _staff(client, auth, property_id, permissions=["maintenance.manage"])
    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    staff_access = client.get("/api/v1/permissions", headers=staff_auth).json()
    assert staff_access["permissions"] == ["maintenance.manage"]
    assert staff_access["all_properties"] is False
    assert staff_access["property_ids"] == [property_id]


def test_permission_catalogue_lists_labels(client, auth):
    rows = client.get("/api/v1/permissions/catalogue", headers=auth).json()
    keys = {row["key"] for row in rows}
    assert {"rent.manage", "maintenance.manage", "staff.manage"} <= keys
    assert all(row["label"] for row in rows)


# ---------- per-property scoping ----------

def test_property_access_grant_extends_scope(client, auth, property_id, second_property_id):
    member = _staff(client, auth, property_id)

    resp = client.post(
        f"/api/v1/staff/{member['id']}/access",
        json={"property_id": second_property_id, "note": "Covers weekend shift"},
        headers=auth,
    )
    assert resp.status_code == 201, resp.text
    grant = resp.json()
    assert grant["property_id"] == second_property_id

    refreshed = client.get(f"/api/v1/staff/{member['id']}", headers=auth).json()
    assert set(refreshed["access_property_ids"]) == {second_property_id}

    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    scoped = client.get("/api/v1/permissions", headers=staff_auth).json()
    assert set(scoped["property_ids"]) == {property_id, second_property_id}


def test_revoking_property_access_shrinks_scope(client, auth, property_id, second_property_id):
    member = _staff(client, auth, property_id)
    grant = client.post(
        f"/api/v1/staff/{member['id']}/access",
        json={"property_id": second_property_id},
        headers=auth,
    ).json()

    resp = client.delete(f"/api/v1/staff/{member['id']}/access/{grant['id']}", headers=auth)
    assert resp.status_code == 204

    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    scoped = client.get("/api/v1/permissions", headers=staff_auth).json()
    assert scoped["property_ids"] == [property_id]


def test_all_properties_flag_removes_scoping(client, auth, property_id):
    _staff(client, auth, property_id, all_properties=True)
    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    scoped = client.get("/api/v1/permissions", headers=staff_auth).json()
    assert scoped["all_properties"] is True
    assert scoped["property_ids"] == []


# ---------- revocable sessions ----------

def test_refresh_rotates_and_logout_revokes(client, auth):
    refresh_token = client.post(
        "/api/v1/auth/login",
        json={"email": "owner@test.dev", "password": "secret123"},
    ).json()["tokens"]["refresh_token"]

    rotated = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_token})
    assert rotated.status_code == 200, rotated.text
    new_token = rotated.json()["refresh_token"]
    assert new_token != refresh_token

    # The old token is spent, so replaying it fails.
    replay = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_token})
    assert replay.status_code == 401

    resp = client.post("/api/v1/auth/logout", json={"refresh_token": new_token})
    assert resp.status_code == 204

    after_logout = client.post("/api/v1/auth/refresh", json={"refresh_token": new_token})
    assert after_logout.status_code == 401
    assert "revoked" in after_logout.json()["detail"].lower()


def test_logout_is_idempotent_for_unknown_tokens(client, auth):
    resp = client.post("/api/v1/auth/logout", json={"refresh_token": "not-a-real-token"})
    assert resp.status_code == 204


def test_list_and_revoke_sessions(client, auth):
    sessions = client.get("/api/v1/auth/sessions", headers=auth).json()
    assert sessions
    assert all(session["is_active"] for session in sessions)

    target = sessions[0]["id"]
    resp = client.delete(f"/api/v1/auth/sessions/{target}", headers=auth)
    assert resp.status_code == 204

    refreshed = client.get("/api/v1/auth/sessions", headers=auth).json()
    revoked = next(session for session in refreshed if session["id"] == target)
    assert revoked["is_active"] is False
    assert revoked["revoked_at"] is not None


def test_revoke_all_sessions(client, auth):
    client.delete("/api/v1/auth/sessions", headers=auth)
    sessions = client.get("/api/v1/auth/sessions", headers=auth).json()
    assert sessions
    assert not any(session["is_active"] for session in sessions)


def test_cannot_revoke_someone_elses_session(client, auth, property_id):
    _staff(client, auth, property_id)
    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    staff_session = client.get("/api/v1/auth/sessions", headers=staff_auth).json()[0]

    resp = client.delete(f"/api/v1/auth/sessions/{staff_session['id']}", headers=auth)
    assert resp.status_code == 404


# ---------- activity log ----------

def test_activity_log_records_and_filters(client, auth, property_id):
    client.post(
        "/api/v1/expenses",
        json={
            "property_id": property_id,
            "category": "electricity",
            "amount": 4200,
            "spent_on": date.today().isoformat(),
            "note": "November bill",
        },
        headers=auth,
    )

    rows = client.get("/api/v1/activity?entity_type=expenses", headers=auth).json()
    assert rows, "the middleware should have logged the expense POST"
    assert rows[0]["action"] == "post"
    assert rows[0]["actor_name"] == "Owner One"

    # A path-parameter route records the affected row, so the trail can be drilled into.
    member = _staff(client, auth, property_id)
    client.patch(f"/api/v1/staff/{member['id']}", json={"salary": 27000}, headers=auth)

    narrowed = client.get(
        f"/api/v1/activity?entity_type=staff&entity_id={member['id']}&action=patch",
        headers=auth,
    ).json()
    assert len(narrowed) == 1
    assert narrowed[0]["entity_id"] == member["id"]
    assert narrowed[0]["action"] == "patch"

    missing = client.get("/api/v1/activity?entity_type=nothing", headers=auth).json()
    assert missing == []


def test_activity_log_hides_secrets(client, auth):
    rows = client.get("/api/v1/activity?entity_type=auth", headers=auth).json()
    for row in rows:
        for blob in (row["before"], row["after"]):
            if blob:
                assert "password" not in blob
                assert "refresh_token" not in blob


def test_activity_log_requires_admin(client, auth, property_id):
    _staff(client, auth, property_id, permissions=["reports.view"])
    staff_auth, _ = _login(client, "warden@pgms.dev", "warden123")
    resp = client.get("/api/v1/activity", headers=staff_auth)
    assert resp.status_code == 403


def test_activity_log_is_org_scoped(client, auth, property_id):
    """A second org must never see the first org's trail."""
    resp = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Rival Stays",
            "full_name": "Rival Owner",
            "email": "rival@pgms.dev",
            "password": "rival123",
        },
    )
    rival = {"Authorization": f"Bearer {resp.json()['tokens']['access_token']}"}

    client.post(
        "/api/v1/expenses",
        json={
            "property_id": property_id,
            "category": "water",
            "amount": 900,
            "spent_on": date.today().isoformat(),
        },
        headers=auth,
    )

    rival_rows = client.get("/api/v1/activity", headers=rival).json()
    assert rival_rows == []
