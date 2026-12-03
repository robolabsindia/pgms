from __future__ import annotations

from datetime import date, timedelta

from fastapi.testclient import TestClient

def _beds(client: TestClient, auth: dict, room: dict) -> list[dict]:
    response = client.get(f"/api/v1/properties/{room['property_id']}/availability", headers=auth)
    assert response.status_code == 200, response.text
    holder = next(r for r in response.json()["rooms"] if r["room_id"] == room["id"])
    assert holder["beds"]["total"] >= 2
    listing = client.get(
        f"/api/v1/properties/{room['property_id']}/available-beds", headers=auth
    )
    assert listing.status_code == 200, listing.text
    return [b for b in listing.json() if b["room_id"] == room["id"]]

def _admit(client: TestClient, auth: dict, tenant: dict, bed_id: str, **overrides) -> dict:
    payload = {
        "tenant_id": tenant["id"],
        "bed_id": bed_id,
        "move_in_date": date.today().isoformat(),
        "deposit_amount": 5000,
        "deposit_paid": 5000,
    }
    payload.update(overrides)
    response = client.post("/api/v1/admissions", headers=auth, json=payload)
    assert response.status_code == 201, response.text
    return response.json()

def test_available_beds_lists_only_vacant(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    assert len(beds) == 2
    assert all(b["status"] == "vacant" for b in beds)
    assert all(b["rent"] == 10000 for b in beds)

    _admit(client, auth, tenant, beds[0]["bed_id"])
    after = _beds(client, auth, room)
    assert [b["bed_id"] for b in after] == [beds[1]["bed_id"]]

def test_available_beds_respects_reserved_flag(client, auth, room):
    beds = _beds(client, auth, room)
    bed_id = beds[0]["bed_id"]
    assert client.post(f"/api/v1/beds/{bed_id}/reserve", headers=auth).status_code == 200

    assert len(_beds(client, auth, room)) == 1
    with_reserved = client.get(
        f"/api/v1/properties/{room['property_id']}/available-beds",
        headers=auth,
        params={"with_reserved": True},
    )
    assert with_reserved.status_code == 200
    ids = [b["bed_id"] for b in with_reserved.json() if b["room_id"] == room["id"]]
    assert bed_id in ids

def test_admission_creates_number_and_timeline(client, auth, room, tenant):
    bed = _beds(client, auth, room)[0]
    admission = _admit(client, auth, tenant, bed["bed_id"])

    assert admission["admission_number"].startswith("ADM-")
    assert admission["status"] == "active"
    assert admission["rent_amount"] == 10000
    assert admission["tenant_name"] == tenant["full_name"]
    assert admission["bed_label"] == bed["bed_label"]

    fetched = client.get(f"/api/v1/admissions/{admission['id']}", headers=auth)
    assert fetched.status_code == 200
    assert fetched.json()["admission_number"] == admission["admission_number"]

    events = client.get(
        f"/api/v1/tenancies/{admission['tenancy_id']}/events", headers=auth
    )
    assert events.status_code == 200
    assert [e["kind"] for e in events.json()] == ["admitted"]

def test_second_admission_number_increments(client, auth, make_room, make_tenant, property_id):
    room = make_room(property_id, number="201")
    first_tenant = make_tenant("Alpha", "a@test.dev")
    second_tenant = make_tenant("Bravo", "b@test.dev")
    beds = _beds(client, auth, room)

    first = _admit(client, auth, first_tenant, beds[0]["bed_id"])
    second = _admit(client, auth, second_tenant, beds[1]["bed_id"])
    assert first["admission_number"].endswith("0001")
    assert second["admission_number"].endswith("0002")

def test_admission_rejects_occupied_bed(client, auth, room, make_tenant):
    beds = _beds(client, auth, room)
    _admit(client, auth, make_tenant("Alpha", "a@test.dev"), beds[0]["bed_id"])
    clash = client.post(
        "/api/v1/admissions",
        headers=auth,
        json={
            "tenant_id": make_tenant("Bravo", "b@test.dev")["id"],
            "bed_id": beds[0]["bed_id"],
            "move_in_date": date.today().isoformat(),
        },
    )
    assert clash.status_code == 409
    assert "occupied" in clash.json()["detail"].lower()

def test_admission_rejects_tenant_with_live_tenancy(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    _admit(client, auth, tenant, beds[0]["bed_id"])
    again = client.post(
        "/api/v1/admissions",
        headers=auth,
        json={
            "tenant_id": tenant["id"],
            "bed_id": beds[1]["bed_id"],
            "move_in_date": date.today().isoformat(),
        },
    )
    assert again.status_code == 409

def test_cancel_admission_frees_bed(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])

    cancelled = client.post(f"/api/v1/admissions/{admission['id']}/cancel", headers=auth)
    assert cancelled.status_code == 200
    assert cancelled.json()["status"] == "cancelled"

    assert len(_beds(client, auth, room)) == 2
    assert client.post(f"/api/v1/admissions/{admission['id']}/cancel", headers=auth).status_code == 409

def test_transfer_moves_tenant_between_beds(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    admission = _admit(client, auth, tenant, beds[0]["bed_id"])
    tenancy_id = admission["tenancy_id"]

    moved = client.post(
        f"/api/v1/tenancies/{tenancy_id}/transfer",
        headers=auth,
        json={
            "to_bed_id": beds[1]["bed_id"],
            "effective_date": date.today().isoformat(),
            "reason": "Room change",
            "rent_amount": 12000,
        },
    )
    assert moved.status_code == 200, moved.text
    assert moved.json()["bed_id"] == beds[1]["bed_id"]
    assert moved.json()["rent_amount"] == 12000

    transfers = client.get(f"/api/v1/tenancies/{tenancy_id}/transfers", headers=auth)
    assert transfers.status_code == 200
    body = transfers.json()
    assert len(body) == 1
    assert body[0]["from_bed_id"] == beds[0]["bed_id"]
    assert body[0]["to_bed_id"] == beds[1]["bed_id"]
    assert body[0]["rent_before"] == 10000
    assert body[0]["rent_after"] == 12000

    kinds = [
        e["kind"]
        for e in client.get(f"/api/v1/tenancies/{tenancy_id}/events", headers=auth).json()
    ]
    assert kinds == ["admitted", "transferred", "rent_changed"]

def test_transfer_rejects_occupied_target(client, auth, make_room, make_tenant, property_id):
    room = make_room(property_id, number="301")
    beds = _beds(client, auth, room)
    first = _admit(client, auth, make_tenant("Alpha", "a@test.dev"), beds[0]["bed_id"])
    _admit(client, auth, make_tenant("Bravo", "b@test.dev"), beds[1]["bed_id"])

    blocked = client.post(
        f"/api/v1/tenancies/{first['tenancy_id']}/transfer",
        headers=auth,
        json={"to_bed_id": beds[1]["bed_id"], "effective_date": date.today().isoformat()},
    )
    assert blocked.status_code == 409

def test_check_in_then_notice_then_check_out(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    tenancy_id = _admit(client, auth, tenant, beds[0]["bed_id"])["tenancy_id"]

    checked_in = client.post(f"/api/v1/tenancies/{tenancy_id}/check-in", headers=auth)
    assert checked_in.status_code == 200
    assert checked_in.json()["checked_in_at"] is not None
    assert client.post(f"/api/v1/tenancies/{tenancy_id}/check-in", headers=auth).status_code == 409

    leaving = date.today() + timedelta(days=30)
    notice = client.post(
        f"/api/v1/tenancies/{tenancy_id}/notice",
        headers=auth,
        json={"expected_move_out_date": leaving.isoformat(), "reason": "Job relocation"},
    )
    assert notice.status_code == 200
    assert notice.json()["status"] == "notice"
    assert notice.json()["expected_move_out_date"] == leaving.isoformat()
    assert notice.json()["notice_given_on"] is not None

    out = client.post(
        f"/api/v1/tenancies/{tenancy_id}/check-out",
        headers=auth,
        json={"exit_reason": "Job relocation", "exit_notes": "Settled deposit"},
    )
    assert out.status_code == 200, out.text
    closed = out.json()
    assert closed["status"] == "ended"
    assert closed["checked_out_at"] is not None
    assert closed["exit_reason"] == "Job relocation"
    assert closed["exit_notes"] == "Settled deposit"
    assert client.post(f"/api/v1/tenancies/{tenancy_id}/check-out", headers=auth, json={}).status_code == 409

    assert len(_beds(client, auth, room)) == 2
    kinds = [
        e["kind"] for e in client.get(f"/api/v1/tenancies/{tenancy_id}/events", headers=auth).json()
    ]
    assert kinds == ["admitted", "checked_in", "notice_given", "checked_out"]

def test_check_out_marks_tenant_moved_out(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    tenancy_id = _admit(client, auth, tenant, beds[0]["bed_id"])["tenancy_id"]
    assert client.get(f"/api/v1/tenants/{tenant['id']}", headers=auth).json()["status"] == "active"

    client.post(f"/api/v1/tenancies/{tenancy_id}/check-out", headers=auth, json={})

    detail = client.get(f"/api/v1/tenants/{tenant['id']}", headers=auth).json()
    assert detail["status"] == "moved_out"
    assert detail["moved_out_at"] is not None
    assert detail["active_tenancy_id"] is None

    moved_out = client.get("/api/v1/tenants", headers=auth, params={"status": "moved_out"})
    assert [t["id"] for t in moved_out.json()] == [tenant["id"]]

def test_tenant_history_and_allocation(client, auth, make_room, make_tenant, property_id):
    room = make_room(property_id, number="401")
    tenant = make_tenant("Hist", "hist@test.dev")
    beds = _beds(client, auth, room)

    first_id = _admit(client, auth, tenant, beds[0]["bed_id"])["tenancy_id"]
    client.post(f"/api/v1/tenancies/{first_id}/check-out", headers=auth, json={})
    second_id = _admit(client, auth, tenant, beds[1]["bed_id"])["tenancy_id"]

    history = client.get(f"/api/v1/tenants/{tenant['id']}/history", headers=auth)
    assert history.status_code == 200
    assert [t["id"] for t in history.json()] == [second_id, first_id]

    allocation = client.get(f"/api/v1/tenants/{tenant['id']}/allocation", headers=auth)
    assert allocation.status_code == 200
    assert allocation.json()["id"] == second_id
    assert allocation.json()["bed_id"] == beds[1]["bed_id"]

def test_legacy_tenancy_endpoint_still_closes_lifecycle(client, auth, room, tenant):
    beds = _beds(client, auth, room)
    tenancy_id = _admit(client, auth, tenant, beds[0]["bed_id"])["tenancy_id"]

    ended = client.post(
        f"/api/v1/tenancies/{tenancy_id}/end",
        headers=auth,
        json={"end_date": date.today().isoformat(), "reason": "Voluntary"},
    )
    assert ended.status_code == 200
    assert ended.json()["status"] == "ended"

    admission = client.get("/api/v1/admissions", headers=auth).json()[0]
    assert admission["status"] == "completed"
    assert client.get(f"/api/v1/tenants/{tenant['id']}", headers=auth).json()["status"] == "moved_out"

def test_available_beds_unknown_property_is_404(client, auth):
    response = client.get("/api/v1/properties/does-not-exist/available-beds", headers=auth)
    assert response.status_code == 404

def test_admission_rent_falls_back_to_room(client, auth, make_room, tenant, property_id):
    room = make_room(property_id, number="501", base_rent=15500)
    bed = _beds(client, auth, room)[0]
    admission = _admit(client, auth, tenant, bed["bed_id"], deposit_amount=0, deposit_paid=0)
    assert admission["rent_amount"] == 15500
