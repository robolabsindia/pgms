from __future__ import annotations

from fastapi.testclient import TestClient

def test_property_status_and_type_filters(
    client: TestClient, auth: dict, property_id: str, second_property_id: str
) -> None:
    created = client.post(
        "/api/v1/properties",
        headers=auth,
        json={"name": "Boys Hostel", "property_type": "boys", "city": "Pune"},
    )
    assert created.status_code == 201, created.text
    assert created.json()["property_type"] == "boys"
    assert created.json()["status"] == "active"
    assert created.json()["rent_due_day"] == 5

    boys = client.get("/api/v1/properties", headers=auth, params={"property_type": "boys"})
    assert boys.status_code == 200
    assert [p["name"] for p in boys.json()] == ["Boys Hostel"]

    found = client.get("/api/v1/properties", headers=auth, params={"search": "Lake"})
    assert [p["id"] for p in found.json()] == [second_property_id]

def test_property_deactivate_and_activate(
    client: TestClient, auth: dict, property_id: str
) -> None:
    off = client.post(f"/api/v1/properties/{property_id}/deactivate", headers=auth)
    assert off.status_code == 200
    assert off.json()["status"] == "inactive"

    inactive = client.get("/api/v1/properties", headers=auth, params={"status": "inactive"})
    assert [p["id"] for p in inactive.json()] == [property_id]

    on = client.post(f"/api/v1/properties/{property_id}/activate", headers=auth)
    assert on.status_code == 200
    assert on.json()["status"] == "active"

def test_property_settings_round_trip(
    client: TestClient, auth: dict, property_id: str
) -> None:
    response = client.put(
        f"/api/v1/properties/{property_id}/settings",
        headers=auth,
        json={
            "rent_due_day": 10,
            "notice_period_days": 15,
            "default_occupancy_type": "double",
            "default_max_occupants": 3,
            "amenities": ["wifi", "laundry"],
            "rules": {"gate_close": "23:00"},
        },
    )
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["rent_due_day"] == 10
    assert body["notice_period_days"] == 15
    assert body["default_max_occupants"] == 3
    assert body["amenities"] == ["wifi", "laundry"]
    assert body["rules"] == {"gate_close": "23:00"}

    fetched = client.get(f"/api/v1/properties/{property_id}/settings", headers=auth)
    assert fetched.status_code == 200
    assert fetched.json()["rent_due_day"] == 10

def test_building_crud_and_unique_code(
    client: TestClient, auth: dict, property_id: str, make_building
) -> None:
    building = make_building(property_id, name="Block A", code="A")
    assert building["code"] == "A"
    assert building["floors"] == 3
    assert building["is_active"] is True

    duplicate = client.post(
        f"/api/v1/properties/{property_id}/buildings",
        headers=auth,
        json={"name": "Block A2", "code": "A"},
    )
    assert duplicate.status_code == 409

    listed = client.get(f"/api/v1/properties/{property_id}/buildings", headers=auth)
    assert [b["code"] for b in listed.json()] == ["A"]

    patched = client.patch(
        f"/api/v1/buildings/{building['id']}", headers=auth, json={"name": "Block Alpha"}
    )
    assert patched.status_code == 200
    assert patched.json()["name"] == "Block Alpha"

    off = client.post(f"/api/v1/buildings/{building['id']}/deactivate", headers=auth)
    assert off.json()["is_active"] is False
    hidden = client.get(f"/api/v1/properties/{property_id}/buildings", headers=auth)
    assert hidden.json() == []
    shown = client.get(
        f"/api/v1/properties/{property_id}/buildings",
        headers=auth,
        params={"include_inactive": True},
    )
    assert len(shown.json()) == 1

    on = client.post(f"/api/v1/buildings/{building['id']}/reactivate", headers=auth)
    assert on.json()["is_active"] is True

def test_room_codes_are_unique_per_property(
    client: TestClient, auth: dict, property_id: str, make_room
) -> None:
    first = make_room(property_id, number="101")
    assert first["code"] == "101"

    second = make_room(property_id, number="102")
    assert second["code"] == "102"

    collided = client.post(
        f"/api/v1/properties/{property_id}/rooms",
        headers=auth,
        json={"number": "103", "code": "101", "beds": [{"label": "A"}]},
    )
    assert collided.status_code == 201, collided.text
    assert collided.json()["code"] == "101-2"

def test_room_filters_by_building_and_availability(
    client: TestClient, auth: dict, property_id: str, make_building, make_room
) -> None:
    building = make_building(property_id, code="B1")
    in_building = make_room(property_id, number="201", building_id=building["id"])
    make_room(property_id, number="202")

    scoped = client.get(
        f"/api/v1/properties/{property_id}/rooms",
        headers=auth,
        params={"building_id": building["id"]},
    )
    assert [r["number"] for r in scoped.json()] == ["201"]

    vacant = client.get(
        f"/api/v1/properties/{property_id}/rooms", headers=auth, params={"available": "true"}
    )
    assert len(vacant.json()) == 2

    client.patch(
        f"/api/v1/beds/{in_building['beds'][0]['id']}",
        headers=auth,
        json={"status": "occupied"},
    )
    occupied_rooms = client.get(
        f"/api/v1/properties/{property_id}/rooms", headers=auth, params={"available": "false"}
    )
    assert [r["number"] for r in occupied_rooms.json()] == ["201"]

    search = client.get(
        f"/api/v1/properties/{property_id}/rooms", headers=auth, params={"search": "202"}
    )
    assert [r["number"] for r in search.json()] == ["202"]

def test_room_requires_matching_building(
    client: TestClient, auth: dict, property_id: str, second_property_id: str, make_building
) -> None:
    foreign = make_building(second_property_id, code="X1")
    response = client.post(
        f"/api/v1/properties/{property_id}/rooms",
        headers=auth,
        json={"number": "301", "building_id": foreign["id"]},
    )
    assert response.status_code == 409

def test_bed_reserve_and_release(client: TestClient, auth: dict, room: dict) -> None:
    bed_id = room["beds"][0]["id"]
    assert room["beds"][0]["code"] == "101-101-A"

    reserved = client.post(f"/api/v1/beds/{bed_id}/reserve", headers=auth)
    assert reserved.status_code == 200
    assert reserved.json()["status"] == "reserved"

    again = client.post(f"/api/v1/beds/{bed_id}/reserve", headers=auth)
    assert again.status_code == 409

    released = client.post(f"/api/v1/beds/{bed_id}/release", headers=auth)
    assert released.json()["status"] == "vacant"

def test_bed_deactivate_blocks_occupied(
    client: TestClient, auth: dict, room: dict
) -> None:
    bed_id = room["beds"][0]["id"]
    client.patch(f"/api/v1/beds/{bed_id}", headers=auth, json={"status": "occupied"})

    blocked = client.post(f"/api/v1/beds/{bed_id}/deactivate", headers=auth)
    assert blocked.status_code == 409

    other = room["beds"][1]["id"]
    off = client.post(f"/api/v1/beds/{other}/deactivate", headers=auth)
    assert off.status_code == 200
    assert off.json()["is_active"] is False

    on = client.post(f"/api/v1/beds/{other}/reactivate", headers=auth)
    assert on.json()["is_active"] is True

def test_room_deactivate_blocked_when_occupied(
    client: TestClient, auth: dict, room: dict
) -> None:
    client.patch(
        f"/api/v1/beds/{room['beds'][0]['id']}", headers=auth, json={"status": "occupied"}
    )
    blocked = client.post(f"/api/v1/rooms/{room['id']}/deactivate", headers=auth)
    assert blocked.status_code == 409

    client.patch(
        f"/api/v1/beds/{room['beds'][0]['id']}", headers=auth, json={"status": "vacant"}
    )
    off = client.post(f"/api/v1/rooms/{room['id']}/deactivate", headers=auth)
    assert off.status_code == 200
    assert off.json()["is_active"] is False

    listed = client.get(f"/api/v1/properties/{room['property_id']}/rooms", headers=auth)
    assert listed.json() == []

    on = client.post(f"/api/v1/rooms/{room['id']}/reactivate", headers=auth)
    assert on.json()["is_active"] is True

def test_availability_rollup(
    client: TestClient, auth: dict, property_id: str, make_building, make_room
) -> None:
    building = make_building(property_id, code="C1")
    room_a = make_room(property_id, number="401", building_id=building["id"])
    room_b = make_room(property_id, number="402")

    client.patch(
        f"/api/v1/beds/{room_a['beds'][0]['id']}", headers=auth, json={"status": "occupied"}
    )
    client.post(f"/api/v1/beds/{room_b['beds'][0]['id']}/reserve", headers=auth)

    response = client.get(f"/api/v1/properties/{property_id}/availability", headers=auth)
    assert response.status_code == 200, response.text
    body = response.json()

    assert body["property_id"] == property_id
    assert body["beds"]["total"] == 4
    assert body["beds"]["occupied"] == 1
    assert body["beds"]["reserved"] == 1
    assert body["beds"]["vacant"] == 2

    assert len(body["rooms"]) == 2
    assert len(body["buildings"]) == 1
    assert body["buildings"][0]["rooms"] == 1
    assert body["buildings"][0]["beds"]["occupied"] == 1

def test_building_delete_blocked_when_rooms_exist(
    client: TestClient, auth: dict, property_id: str, make_building, make_room
) -> None:
    building = make_building(property_id, code="D1")
    make_room(property_id, number="501", building_id=building["id"])

    blocked = client.delete(f"/api/v1/buildings/{building['id']}", headers=auth)
    assert blocked.status_code == 409

def test_property_delete_blocked_when_beds_occupied(
    client: TestClient, auth: dict, property_id: str, room: dict
) -> None:
    client.patch(
        f"/api/v1/beds/{room['beds'][0]['id']}", headers=auth, json={"status": "occupied"}
    )
    blocked = client.delete(f"/api/v1/properties/{property_id}", headers=auth)
    assert blocked.status_code == 409

def test_cross_org_isolation(
    client: TestClient, auth: dict, property_id: str, make_building
) -> None:
    building = make_building(property_id, code="E1")
    other = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Other Org",
            "full_name": "Other Owner",
            "email": "other@test.dev",
            "password": "other123",
        },
    )
    assert other.status_code == 201, other.text
    other_auth = {"Authorization": f"Bearer {other.json()['tokens']['access_token']}"}

    assert client.get(f"/api/v1/properties/{property_id}", headers=other_auth).status_code == 404
    assert client.get(f"/api/v1/buildings/{building['id']}", headers=other_auth).status_code == 404
    assert (
        client.get(f"/api/v1/properties/{property_id}/availability", headers=other_auth).status_code
        == 404
    )
