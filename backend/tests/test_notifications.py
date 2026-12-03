from __future__ import annotations

from datetime import date, timedelta

from fastapi.testclient import TestClient

def _tenancy(client: TestClient, auth: dict, room: dict, tenant: dict) -> dict:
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
    return response.json()


def _tenant_auth(client: TestClient, email: str = "tenant@test.dev") -> dict:
    login = client.post(
        "/api/v1/auth/login", json={"email": email, "password": "tenant123"}
    ).json()
    return {"Authorization": f"Bearer {login['tokens']['access_token']}"}


def _inbox(client: TestClient, headers: dict, **params) -> list[dict]:
    response = client.get("/api/v1/me/notifications", headers=headers, params=params)
    assert response.status_code == 200, response.text
    return response.json()


def _unread(client: TestClient, headers: dict) -> int:
    response = client.get("/api/v1/me/notifications/unread-count", headers=headers)
    assert response.status_code == 200, response.text
    return response.json()["unread"]


# --------------------------------------------------------------- notice fan-out


def test_notice_reaches_every_resident(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Water cut", "body": "Saturday 9-12"},
    )
    assert created.status_code == 201, created.text
    body = created.json()
    assert body["notified"] == 1
    assert body["notice"]["audience"] == "all"
    assert body["notice"]["audience_label"] == "Everyone"

    inbox = _inbox(client, _tenant_auth(client))
    assert len(inbox) == 1
    assert inbox[0]["kind"] == "notice"
    assert inbox[0]["title"] == "Water cut"
    assert inbox[0]["related_type"] == "notice"
    assert inbox[0]["related_id"] == body["notice"]["id"]
    assert inbox[0]["is_read"] is False


def test_notice_notify_false_skips_inbox(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Draft only", "notify": False},
    )
    assert created.status_code == 201, created.text
    assert created.json()["notified"] == 0
    assert _inbox(client, _tenant_auth(client)) == []


def test_tenant_audience_notifies_only_that_resident(
    client: TestClient, auth: dict, property_id: str, make_room, make_tenant, make_visitor
) -> None:
    first_room = make_room(property_id, number="101")
    second_room = make_room(property_id, number="102")
    alice = make_tenant("Alice", "alice@test.dev")
    bob = make_tenant("Bob", "bob@test.dev")
    _tenancy(client, auth, first_room, alice)
    _tenancy(client, auth, second_room, bob)

    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={
            "property_id": property_id,
            "title": "Your parcel arrived",
            "audience": "tenant",
            "audience_id": alice["id"],
        },
    )
    assert created.status_code == 201, created.text
    assert created.json()["notified"] == 1
    assert created.json()["notice"]["audience_label"] == "Alice"

    assert len(_inbox(client, _tenant_auth(client, "alice@test.dev"))) == 1
    assert _inbox(client, _tenant_auth(client, "bob@test.dev")) == []


def test_room_audience_targets_room_residents_only(
    client: TestClient, auth: dict, property_id: str, make_room, make_tenant
) -> None:
    first_room = make_room(property_id, number="101")
    second_room = make_room(property_id, number="102")
    insider = make_tenant("Insider", "insider@test.dev")
    outsider = make_tenant("Outsider", "outsider@test.dev")
    _tenancy(client, auth, first_room, insider)
    _tenancy(client, auth, second_room, outsider)

    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={
            "property_id": property_id,
            "title": "Room 101 cleaning",
            "audience": "room",
            "audience_id": first_room["id"],
        },
    )
    assert created.status_code == 201, created.text
    assert created.json()["notified"] == 1
    assert created.json()["notice"]["audience_label"] == "Room 101"

    assert len(_inbox(client, _tenant_auth(client, "insider@test.dev"))) == 1
    assert _inbox(client, _tenant_auth(client, "outsider@test.dev")) == []

    # and the notice list is filtered the same way
    listed = client.get("/api/v1/notices", headers=_tenant_auth(client, "outsider@test.dev"))
    assert listed.json() == []


def test_audience_id_required_for_scoped_audience(
    client: TestClient, auth: dict, property_id: str
) -> None:
    response = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Broken", "audience": "room"},
    )
    assert response.status_code == 400, response.text


def test_publish_endpoint_fans_out_existing_notice(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Later", "notify": False},
    ).json()
    assert created["notified"] == 0

    published = client.post(f"/api/v1/notices/{created['notice']['id']}/publish", headers=auth)
    assert published.status_code == 200, published.text
    assert published.json()["notified"] == 1
    assert len(_inbox(client, _tenant_auth(client))) == 1


def test_publish_rejects_future_schedule(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={
            "property_id": property_id,
            "title": "Scheduled",
            "notify": False,
            "publish_at": "2099-01-01T00:00:00",
        },
    ).json()
    response = client.post(f"/api/v1/notices/{created['notice']['id']}/publish", headers=auth)
    assert response.status_code == 409, response.text


def test_expired_notice_hidden_from_residents(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    client.post(
        "/api/v1/notices",
        headers=auth,
        json={
            "property_id": property_id,
            "title": "Past event",
            "expires_at": "2020-01-01T00:00:00",
            "notify": False,
        },
    )
    assert client.get("/api/v1/notices", headers=_tenant_auth(client)).json() == []
    # admins can still see it when they ask for it
    everything = client.get(
        "/api/v1/notices", headers=auth, params={"include_expired": True}
    ).json()
    assert len(everything) == 1


def test_notice_update_and_delete(
    client: TestClient, auth: dict, property_id: str
) -> None:
    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Original", "notify": False},
    ).json()["notice"]

    patched = client.patch(
        f"/api/v1/notices/{created['id']}",
        headers=auth,
        json={"title": "Renamed", "kind": "maintenance", "pinned": True},
    )
    assert patched.status_code == 200, patched.text
    assert patched.json()["title"] == "Renamed"
    assert patched.json()["kind"] == "maintenance"
    assert patched.json()["pinned"] is True

    assert client.delete(f"/api/v1/notices/{created['id']}", headers=auth).status_code == 204
    assert client.get(f"/api/v1/notices/{created['id']}", headers=auth).status_code == 404


# ---------------------------------------------------------------- inbox basics


def test_mark_read_is_idempotent_and_counts(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    headers = _tenant_auth(client)
    # a draft that should NOT reach the inbox
    client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Draft", "notify": False},
    )
    client.post("/api/v1/notices", headers=auth, json={"property_id": property_id, "title": "Alpha"})
    client.post("/api/v1/notices", headers=auth, json={"property_id": property_id, "title": "Beta"})
    assert _unread(client, headers) == 2

    first = _inbox(client, headers)[0]
    assert client.post(f"/api/v1/me/notifications/{first['id']}/read", headers=headers).status_code == 200
    assert _unread(client, headers) == 1

    # second call on the same row is a no-op, not an error
    again = client.post(f"/api/v1/me/notifications/{first['id']}/read", headers=headers)
    assert again.status_code == 200
    assert again.json()["is_read"] is True
    assert _unread(client, headers) == 1

    all_read = client.post("/api/v1/me/notifications/read-all", headers=headers)
    assert all_read.json()["marked"] == 1
    assert _unread(client, headers) == 0


def test_unread_filter_and_kind_filter(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    headers = _tenant_auth(client)
    client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Notice one", "kind": "rules"},
    )
    client.post(
        "/api/v1/notifications",
        headers=auth,
        json={
            "user_ids": [tenant["id"]],
            "kind": "announcement",
            "title": "Direct hello",
            "property_id": property_id,
        },
    )

    assert len(_inbox(client, headers)) == 2
    assert len(_inbox(client, headers, kind="notice")) == 1
    assert len(_inbox(client, headers, kind="announcement")) == 1

    first = _inbox(client, headers)[0]
    client.post(f"/api/v1/me/notifications/{first['id']}/read", headers=headers)
    assert len(_inbox(client, headers, unread=True)) == 1


def test_cannot_read_someone_elses_notification(
    client: TestClient, auth: dict, property_id: str, make_tenant
) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    bob = make_tenant("Bob", "bob@test.dev")
    sent = client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "For Alice"},
    )
    assert sent.status_code == 201, sent.text
    notification_id = sent.json()[0]["id"]

    bob_headers = _tenant_auth(client, "bob@test.dev")
    assert (
        client.post(f"/api/v1/me/notifications/{notification_id}/read", headers=bob_headers).status_code
        == 404
    )
    assert client.delete(f"/api/v1/me/notifications/{notification_id}", headers=bob_headers).status_code == 404


def test_inbox_is_per_user(
    client: TestClient, auth: dict, make_tenant
) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    make_tenant("Bob", "bob@test.dev")
    client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "Only Alice"},
    )
    assert len(_inbox(client, _tenant_auth(client, "alice@test.dev"))) == 1
    assert _inbox(client, _tenant_auth(client, "bob@test.dev")) == []


def test_delete_own_notification(
    client: TestClient, auth: dict, make_tenant
) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    notification_id = client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "Temp"},
    ).json()[0]["id"]

    headers = _tenant_auth(client, "alice@test.dev")
    assert client.delete(f"/api/v1/me/notifications/{notification_id}", headers=headers).status_code == 204
    assert _inbox(client, headers) == []


# ------------------------------------------------------------------ fan-in hooks


def test_ticket_status_change_notifies_raiser(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    headers = _tenant_auth(client)
    ticket = client.post(
        "/api/v1/tickets",
        headers=headers,
        json={"property_id": property_id, "title": "Leaking tap", "priority": "high"},
    ).json()

    assert _unread(client, headers) == 0
    patched = client.patch(
        f"/api/v1/tickets/{ticket['id']}",
        headers=auth,
        json={"status": "resolved", "resolution_notes": "Replaced washer"},
    )
    assert patched.status_code == 200, patched.text

    inbox = _inbox(client, headers)
    assert len(inbox) == 1
    assert inbox[0]["kind"] == "maintenance"
    assert "resolved" in inbox[0]["title"]
    assert inbox[0]["body"] == "Replaced washer"
    assert inbox[0]["related_type"] == "ticket"


def test_visitor_check_in_notifies_host(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict, make_visitor
) -> None:
    _tenancy(client, auth, room, tenant)
    make_visitor(property_id, tenant["id"], name="Kiran")

    inbox = _inbox(client, _tenant_auth(client))
    assert len(inbox) == 1
    assert inbox[0]["kind"] == "visitor"
    assert "Kiran" in inbox[0]["title"]


def test_walk_in_visitor_without_host_sends_nothing(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    registered = client.post(
        "/api/v1/visitors/check-in",
        headers=auth,
        json={"property_id": property_id, "full_name": "Unknown caller", "phone": "900"},
    )
    assert registered.status_code == 201, registered.text
    assert _inbox(client, _tenant_auth(client)) == []


def test_admission_notifies_the_new_resident(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    created = client.post(
        "/api/v1/admissions",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": room["beds"][0]["id"],
            "move_in_date": "2026-01-01",
            "rent_amount": 9000,
            "deposit_amount": 18000,
        },
    )
    assert created.status_code == 201, created.text

    inbox = _inbox(client, _tenant_auth(client))
    assert len(inbox) == 1
    assert inbox[0]["kind"] == "admission"
    assert "ADM-" in inbox[0]["body"]
    assert inbox[0]["related_type"] == "admission"


def test_reminder_run_creates_rent_notification(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    _tenancy(client, auth, room, tenant)
    generated = client.post(
        f"/api/v1/properties/{property_id}/invoices/generate",
        headers=auth,
        json={"period": "2026-01"},
    )
    assert generated.status_code == 200, generated.text

    headers = _tenant_auth(client)
    before = _unread(client, headers)

    run = client.post("/api/v1/reminders/run", headers=auth)
    assert run.status_code == 200, run.text
    assert run.json()["sent"] >= 1

    kinds = {row["kind"] for row in _inbox(client, headers)}
    assert "rent_due" in kinds or "rent_overdue" in kinds
    assert _unread(client, headers) > before

    # second run the same day must not duplicate the notification
    count = len(_inbox(client, headers))
    client.post("/api/v1/reminders/run", headers=auth)
    assert len(_inbox(client, headers)) == count


def test_move_out_reminder_is_once_per_day(
    client: TestClient, auth: dict, property_id: str, room: dict, tenant: dict
) -> None:
    tenancy = _tenancy(client, auth, room, tenant)
    move_out_on = date.today() + timedelta(days=10)
    client.post(
        f"/api/v1/tenancies/{tenancy['id']}/notice",
        headers=auth,
        json={
            "expected_move_out_date": move_out_on.isoformat(),
            "notice_given_on": date.today().isoformat(),
            "reason": "job change",
        },
    )

    headers = _tenant_auth(client)
    client.post("/api/v1/reminders/run", headers=auth)
    move_out = [row for row in _inbox(client, headers) if row["kind"] == "move_out"]
    assert len(move_out) == 1

    client.post("/api/v1/reminders/run", headers=auth)
    move_out = [row for row in _inbox(client, headers) if row["kind"] == "move_out"]
    assert len(move_out) == 1


# ------------------------------------------------------------- staff-side admin


def test_admin_list_and_delete_notifications(
    client: TestClient, auth: dict, make_tenant
) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    sent = client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "Hello"},
    )
    assert sent.status_code == 201, sent.text
    notification_id = sent.json()[0]["id"]

    listed = client.get("/api/v1/notifications", headers=auth, params={"user_id": alice["id"]})
    assert listed.status_code == 200
    assert len(listed.json()) == 1

    by_kind = client.get("/api/v1/notifications", headers=auth, params={"kind": "announcement"})
    assert len(by_kind.json()) == 1

    assert client.delete(f"/api/v1/notifications/{notification_id}", headers=auth).status_code == 204
    assert client.get("/api/v1/notifications", headers=auth).json() == []


def test_admin_send_notifications_is_staff_only(
    client: TestClient, auth: dict, make_tenant
) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    response = client.post(
        "/api/v1/notifications",
        headers=_tenant_auth(client, "alice@test.dev"),
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "Nope"},
    )
    assert response.status_code == 403, response.text


def test_admin_send_rejects_unknown_user(
    client: TestClient, auth: dict
) -> None:
    response = client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": ["does-not-exist"], "kind": "announcement", "title": "Ghost"},
    )
    assert response.status_code == 404, response.text


def test_notices_are_org_scoped(
    client: TestClient, auth: dict, property_id: str
) -> None:
    outsider = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Other Org",
            "full_name": "Other Owner",
            "email": "other-notify@example.com",
            "password": "secret123",
        },
    )
    assert outsider.status_code == 201, outsider.text
    second_auth = {"Authorization": f"Bearer {outsider.json()['tokens']['access_token']}"}

    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Private", "notify": False},
    ).json()["notice"]

    assert client.get(f"/api/v1/notices/{created['id']}", headers=second_auth).status_code == 404
    assert client.get("/api/v1/notices", headers=second_auth).json() == []
    assert client.get("/api/v1/notifications", headers=second_auth).json() == []


def test_announcement_sent_to_all_residents_of_a_property(
    client: TestClient, auth: dict, property_id: str, second_property_id: str, make_room, make_tenant
) -> None:
    here = make_room(property_id, number="101")
    elsewhere = make_room(second_property_id, number="301")
    local = make_tenant("Local", "local@test.dev")
    remote = make_tenant("Remote", "remote@test.dev")
    _tenancy(client, auth, here, local)
    _tenancy(client, auth, elsewhere, remote)

    created = client.post(
        "/api/v1/notices",
        headers=auth,
        json={"property_id": property_id, "title": "Only here"},
    )
    assert created.status_code == 201, created.text
    assert created.json()["notified"] == 1

    assert len(_inbox(client, _tenant_auth(client, "local@test.dev"))) == 1
    assert _inbox(client, _tenant_auth(client, "remote@test.dev")) == []


def test_notification_rows_persist_with_org_id(client: TestClient, auth: dict, make_tenant) -> None:
    alice = make_tenant("Alice", "alice@test.dev")
    client.post(
        "/api/v1/notifications",
        headers=auth,
        json={"user_ids": [alice["id"]], "kind": "announcement", "title": "Persisted"},
    )
    assert client.get("/api/v1/notifications", headers=auth).json()[0]["title"] == "Persisted"
