from __future__ import annotations

from fastapi import APIRouter, Query
from sqlalchemy import func, select

from app.api.deps import AdminUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import conflict, not_found
from app.models import Bed, Building, Property, Room
from app.schemas import (
    AvailabilityOut,
    BedAvailabilityOut,
    BedCreate,
    BedOut,
    BedUpdate,
    BuildingAvailabilityOut,
    BuildingCreate,
    BuildingOut,
    BuildingUpdate,
    PropertyCreate,
    PropertyOut,
    PropertyUpdate,
    RoomAvailabilityOut,
    RoomCreate,
    RoomOut,
    RoomUpdate,
)
from app.services import audit

router = APIRouter(tags=["properties"])

BED_STATUS_LIST = ("vacant", "occupied", "reserved", "maintenance")

# ---------------------------------------------------------------- lookups


def _property(db: DbSession, org_id: str, property_id: str) -> Property:
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    return prop


def _building(db: DbSession, org_id: str, building_id: str) -> Building:
    building = db.get(Building, building_id)
    if building is None or building.org_id != org_id:
        raise not_found("Building")
    return building


def _room(db: DbSession, org_id: str, room_id: str) -> Room:
    room = db.get(Room, room_id)
    if room is None:
        raise not_found("Room")
    prop = db.get(Property, room.property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Room")
    return room


def _bed(db: DbSession, org_id: str, bed_id: str) -> Bed:
    bed = db.get(Bed, bed_id)
    if bed is None:
        raise not_found("Bed")
    _room(db, org_id, bed.room_id)
    return bed


# ------------------------------------------------------------- uniqueness


def _room_code_taken(
    db: DbSession, property_id: str, code: str, exclude_id: str | None = None
) -> bool:
    stmt = select(Room.id).where(Room.property_id == property_id, Room.code == code)
    if exclude_id:
        stmt = stmt.where(Room.id != exclude_id)
    return db.scalar(stmt) is not None


def _building_code_taken(
    db: DbSession, property_id: str, code: str, exclude_id: str | None = None
) -> bool:
    stmt = select(Building.id).where(
        Building.property_id == property_id, Building.code == code
    )
    if exclude_id:
        stmt = stmt.where(Building.id != exclude_id)
    return db.scalar(stmt) is not None


def _bed_code_taken(db: DbSession, room_id: str, code: str, exclude_id: str | None = None) -> bool:
    stmt = select(Bed.id).where(Bed.room_id == room_id, Bed.code == code)
    if exclude_id:
        stmt = stmt.where(Bed.id != exclude_id)
    return db.scalar(stmt) is not None


def _unique_room_code(db: DbSession, property_id: str, wanted: str, exclude_id: str | None = None) -> str:
    if not _room_code_taken(db, property_id, wanted, exclude_id):
        return wanted
    suffix = 2
    while _room_code_taken(db, property_id, f"{wanted}-{suffix}", exclude_id):
        suffix += 1
    return f"{wanted}-{suffix}"


# ------------------------------------------------------------- aggregates


def _bed_counts(db: DbSession, room_ids: list[str]) -> BedAvailabilityOut:
    counts = BedAvailabilityOut(total=0, vacant=0, occupied=0, reserved=0, maintenance=0)
    if not room_ids:
        return counts
    rows = db.execute(
        select(Bed.status, func.count(Bed.id))
        .where(Bed.room_id.in_(room_ids), Bed.is_active.is_(True))
        .group_by(Bed.status)
    ).all()
    for status, total in rows:
        counts.total += total
        if status in BED_STATUS_LIST:
            setattr(counts, status, total)
    return counts


def _merge_counts(target: BedAvailabilityOut, source: BedAvailabilityOut) -> None:
    target.total += source.total
    target.vacant += source.vacant
    target.occupied += source.occupied
    target.reserved += source.reserved
    target.maintenance += source.maintenance


# -------------------------------------------------------------- property


@router.get("/properties", response_model=list[PropertyOut])
def list_properties(
    db: DbSession,
    user: StaffUser,
    status: str | None = Query(default=None),
    property_type: str | None = Query(default=None),
    search: str | None = Query(default=None),
) -> list[PropertyOut]:
    org_id = scoped_org_id(user)
    stmt = select(Property).where(Property.org_id == org_id)
    if status:
        stmt = stmt.where(Property.status == status)
    if property_type:
        stmt = stmt.where(Property.property_type == property_type)
    if search:
        pattern = f"%{search}%"
        stmt = stmt.where(Property.name.ilike(pattern) | Property.city.ilike(pattern))
    props = db.scalars(stmt.order_by(Property.name)).all()
    return [PropertyOut.model_validate(p) for p in props]


@router.post("/properties", response_model=PropertyOut, status_code=201)
def create_property(payload: PropertyCreate, db: DbSession, user: AdminUser) -> PropertyOut:
    org_id = scoped_org_id(user)
    prop = Property(org_id=org_id, **payload.model_dump())
    db.add(prop)
    db.flush()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.create",
        entity_type="properties",
        entity_id=prop.id,
        after=payload.model_dump(mode="json"),
    )
    db.commit()
    db.refresh(prop)
    return PropertyOut.model_validate(prop)


@router.get("/properties/{property_id}", response_model=PropertyOut)
def get_property(property_id: str, db: DbSession, user: StaffUser) -> PropertyOut:
    return PropertyOut.model_validate(_property(db, scoped_org_id(user), property_id))


@router.patch("/properties/{property_id}", response_model=PropertyOut)
def update_property(
    property_id: str, payload: PropertyUpdate, db: DbSession, user: AdminUser
) -> PropertyOut:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)
    changes = payload.model_dump(exclude_unset=True)
    before = {key: getattr(prop, key) for key in changes}
    for key, value in changes.items():
        setattr(prop, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.update",
        entity_type="properties",
        entity_id=prop.id,
        before={k: (str(v) if not isinstance(v, (str, int, float, bool, type(None))) else v) for k, v in before.items()},
        after=payload.model_dump(exclude_unset=True, mode="json"),
    )
    db.commit()
    db.refresh(prop)
    return PropertyOut.model_validate(prop)


@router.post("/properties/{property_id}/activate", response_model=PropertyOut)
def activate_property(property_id: str, db: DbSession, user: AdminUser) -> PropertyOut:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)
    prop.status = "active"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.activate",
        entity_type="properties",
        entity_id=prop.id,
        after={"status": "active"},
    )
    db.commit()
    db.refresh(prop)
    return PropertyOut.model_validate(prop)


@router.post("/properties/{property_id}/deactivate", response_model=PropertyOut)
def deactivate_property(property_id: str, db: DbSession, user: AdminUser) -> PropertyOut:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)
    prop.status = "inactive"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.deactivate",
        entity_type="properties",
        entity_id=prop.id,
        after={"status": "inactive"},
    )
    db.commit()
    db.refresh(prop)
    return PropertyOut.model_validate(prop)


@router.get("/properties/{property_id}/settings", response_model=PropertyOut)
def get_property_settings(property_id: str, db: DbSession, user: StaffUser) -> PropertyOut:
    return PropertyOut.model_validate(_property(db, scoped_org_id(user), property_id))


@router.put("/properties/{property_id}/settings", response_model=PropertyOut)
def update_property_settings(
    property_id: str, payload: PropertyUpdate, db: DbSession, user: AdminUser
) -> PropertyOut:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)
    changes = payload.model_dump(exclude_unset=True)
    for key, value in changes.items():
        setattr(prop, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.settings",
        entity_type="properties",
        entity_id=prop.id,
        after=payload.model_dump(exclude_unset=True, mode="json"),
    )
    db.commit()
    db.refresh(prop)
    return PropertyOut.model_validate(prop)


@router.delete("/properties/{property_id}", status_code=204)
def delete_property(property_id: str, db: DbSession, user: AdminUser) -> None:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)
    active = db.scalar(
        select(func.count(Bed.id))
        .join(Room, Bed.room_id == Room.id)
        .where(Room.property_id == prop.id, Bed.status == "occupied")
    )
    if active:
        raise conflict("Cannot delete a property with occupied beds")
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="property.delete",
        entity_type="properties",
        entity_id=prop.id,
        before={"name": prop.name},
    )
    db.delete(prop)
    db.commit()


# -------------------------------------------------------------- building


@router.get("/properties/{property_id}/buildings", response_model=list[BuildingOut])
def list_buildings(
    property_id: str,
    db: DbSession,
    user: StaffUser,
    include_inactive: bool = Query(default=False),
) -> list[BuildingOut]:
    _property(db, scoped_org_id(user), property_id)
    stmt = select(Building).where(Building.property_id == property_id)
    if not include_inactive:
        stmt = stmt.where(Building.is_active.is_(True))
    buildings = db.scalars(stmt.order_by(Building.name)).all()
    return [BuildingOut.model_validate(b) for b in buildings]


@router.post("/properties/{property_id}/buildings", response_model=BuildingOut, status_code=201)
def create_building(
    property_id: str, payload: BuildingCreate, db: DbSession, user: AdminUser
) -> BuildingOut:
    org_id = scoped_org_id(user)
    _property(db, org_id, property_id)
    if _building_code_taken(db, property_id, payload.code):
        raise conflict(f"Building code '{payload.code}' is already in use")
    building = Building(
        org_id=org_id, property_id=property_id, **payload.model_dump()
    )
    db.add(building)
    db.flush()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="building.create",
        entity_type="buildings",
        entity_id=building.id,
        after=payload.model_dump(mode="json"),
    )
    db.commit()
    db.refresh(building)
    return BuildingOut.model_validate(building)


@router.get("/buildings/{building_id}", response_model=BuildingOut)
def get_building(building_id: str, db: DbSession, user: StaffUser) -> BuildingOut:
    return BuildingOut.model_validate(_building(db, scoped_org_id(user), building_id))


@router.patch("/buildings/{building_id}", response_model=BuildingOut)
def update_building(
    building_id: str, payload: BuildingUpdate, db: DbSession, user: AdminUser
) -> BuildingOut:
    org_id = scoped_org_id(user)
    building = _building(db, org_id, building_id)
    changes = payload.model_dump(exclude_unset=True)
    if "code" in changes and _building_code_taken(
        db, building.property_id, changes["code"], exclude_id=building.id
    ):
        raise conflict(f"Building code '{changes['code']}' is already in use")
    for key, value in changes.items():
        setattr(building, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="building.update",
        entity_type="buildings",
        entity_id=building.id,
        after=payload.model_dump(exclude_unset=True, mode="json"),
    )
    db.commit()
    db.refresh(building)
    return BuildingOut.model_validate(building)


@router.post("/buildings/{building_id}/deactivate", response_model=BuildingOut)
def deactivate_building(building_id: str, db: DbSession, user: AdminUser) -> BuildingOut:
    org_id = scoped_org_id(user)
    building = _building(db, org_id, building_id)
    building.deactivate()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="building.deactivate",
        entity_type="buildings",
        entity_id=building.id,
    )
    db.commit()
    db.refresh(building)
    return BuildingOut.model_validate(building)


@router.post("/buildings/{building_id}/reactivate", response_model=BuildingOut)
def reactivate_building(building_id: str, db: DbSession, user: AdminUser) -> BuildingOut:
    org_id = scoped_org_id(user)
    building = _building(db, org_id, building_id)
    building.reactivate()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="building.reactivate",
        entity_type="buildings",
        entity_id=building.id,
    )
    db.commit()
    db.refresh(building)
    return BuildingOut.model_validate(building)


@router.delete("/buildings/{building_id}", status_code=204)
def delete_building(building_id: str, db: DbSession, user: AdminUser) -> None:
    org_id = scoped_org_id(user)
    building = _building(db, org_id, building_id)
    linked = db.scalar(select(func.count(Room.id)).where(Room.building_id == building.id))
    if linked:
        raise conflict("Cannot delete a building that still has rooms")
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="building.delete",
        entity_type="buildings",
        entity_id=building.id,
        before={"name": building.name, "code": building.code},
    )
    db.delete(building)
    db.commit()


# ------------------------------------------------------------------ room


@router.get("/properties/{property_id}/rooms", response_model=list[RoomOut])
def list_rooms(
    property_id: str,
    db: DbSession,
    user: StaffUser,
    building_id: str | None = Query(default=None),
    status: str | None = Query(default=None),
    available: bool | None = Query(default=None),
    include_inactive: bool = Query(default=False),
    search: str | None = Query(default=None),
) -> list[RoomOut]:
    _property(db, scoped_org_id(user), property_id)
    stmt = select(Room).where(Room.property_id == property_id)
    if building_id:
        stmt = stmt.where(Room.building_id == building_id)
    if status:
        stmt = stmt.where(Room.status == status)
    if not include_inactive:
        stmt = stmt.where(Room.is_active.is_(True))
    if search:
        pattern = f"%{search}%"
        stmt = stmt.where(Room.number.ilike(pattern) | Room.code.ilike(pattern))
    rooms = db.scalars(stmt.order_by(Room.floor, Room.number)).all()

    if available is None:
        return [RoomOut.model_validate(r) for r in rooms]

    wanted = "vacant" if available else "occupied"
    result: list[RoomOut] = []
    for room in rooms:
        if any(bed.status == wanted and bed.is_active for bed in room.beds):
            result.append(RoomOut.model_validate(room))
    return result


@router.post("/properties/{property_id}/rooms", response_model=RoomOut, status_code=201)
def create_room(
    property_id: str, payload: RoomCreate, db: DbSession, user: AdminUser
) -> RoomOut:
    org_id = scoped_org_id(user)
    prop = _property(db, org_id, property_id)

    if payload.building_id:
        building = _building(db, org_id, payload.building_id)
        if building.property_id != prop.id:
            raise conflict("Building does not belong to this property")

    wanted = payload.code or payload.number
    code = _unique_room_code(db, property_id, wanted)

    room = Room(
        property_id=property_id,
        building_id=payload.building_id,
        number=payload.number,
        code=code,
        floor=payload.floor,
        room_type=payload.room_type,
        occupancy_type=payload.occupancy_type,
        max_occupants=payload.max_occupants or prop.default_max_occupants,
        is_ac=payload.is_ac,
        base_rent=payload.base_rent,
    )
    seen_codes: set[str] = set()
    for bed_payload in payload.beds:
        bed_code = bed_payload.code or f"{code}-{bed_payload.label}"
        if bed_code in seen_codes:
            raise conflict(f"Bed code '{bed_code}' is duplicated in this request")
        seen_codes.add(bed_code)
        bed_fields = bed_payload.model_dump()
        bed_fields["code"] = bed_code
        room.beds.append(Bed(**bed_fields))

    db.add(room)
    db.flush()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="room.create",
        entity_type="rooms",
        entity_id=room.id,
        after={"number": room.number, "code": room.code, "beds": len(room.beds)},
    )
    db.commit()
    db.refresh(room)
    return RoomOut.model_validate(room)


@router.patch("/rooms/{room_id}", response_model=RoomOut)
def update_room(room_id: str, payload: RoomUpdate, db: DbSession, user: AdminUser) -> RoomOut:
    org_id = scoped_org_id(user)
    room = _room(db, org_id, room_id)
    changes = payload.model_dump(exclude_unset=True)

    if "code" in changes and changes["code"]:
        changes["code"] = _unique_room_code(
            db, room.property_id, changes["code"], exclude_id=room.id
        )
    if "building_id" in changes and changes["building_id"]:
        building = _building(db, org_id, changes["building_id"])
        if building.property_id != room.property_id:
            raise conflict("Building does not belong to this property")

    for key, value in changes.items():
        setattr(room, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="room.update",
        entity_type="rooms",
        entity_id=room.id,
        after=payload.model_dump(exclude_unset=True, mode="json"),
    )
    db.commit()
    db.refresh(room)
    return RoomOut.model_validate(room)


@router.post("/rooms/{room_id}/deactivate", response_model=RoomOut)
def deactivate_room(room_id: str, db: DbSession, user: AdminUser) -> RoomOut:
    org_id = scoped_org_id(user)
    room = _room(db, org_id, room_id)
    if any(bed.status == "occupied" for bed in room.beds):
        raise conflict("Cannot deactivate a room with occupied beds")
    room.deactivate()
    room.status = "inactive"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="room.deactivate",
        entity_type="rooms",
        entity_id=room.id,
    )
    db.commit()
    db.refresh(room)
    return RoomOut.model_validate(room)


@router.post("/rooms/{room_id}/reactivate", response_model=RoomOut)
def reactivate_room(room_id: str, db: DbSession, user: AdminUser) -> RoomOut:
    org_id = scoped_org_id(user)
    room = _room(db, org_id, room_id)
    room.reactivate()
    room.status = "active"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="room.reactivate",
        entity_type="rooms",
        entity_id=room.id,
    )
    db.commit()
    db.refresh(room)
    return RoomOut.model_validate(room)


@router.delete("/rooms/{room_id}", status_code=204)
def delete_room(room_id: str, db: DbSession, user: AdminUser) -> None:
    org_id = scoped_org_id(user)
    room = _room(db, org_id, room_id)
    if any(bed.status == "occupied" for bed in room.beds):
        raise conflict("Cannot delete a room with occupied beds")
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="room.delete",
        entity_type="rooms",
        entity_id=room.id,
        before={"number": room.number, "code": room.code},
    )
    db.delete(room)
    db.commit()


# ------------------------------------------------------------------- bed


@router.post("/rooms/{room_id}/beds", response_model=BedOut, status_code=201)
def create_bed(room_id: str, payload: BedCreate, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    room = _room(db, org_id, room_id)
    code = payload.code or f"{room.code or room.number}-{payload.label}"
    if _bed_code_taken(db, room.id, code):
        raise conflict(f"Bed code '{code}' is already in use")
    bed_fields = payload.model_dump()
    bed_fields["code"] = code
    bed = Bed(room_id=room.id, **bed_fields)
    db.add(bed)
    db.flush()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.create",
        entity_type="beds",
        entity_id=bed.id,
        after={"label": bed.label, "code": bed.code},
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.patch("/beds/{bed_id}", response_model=BedOut)
def update_bed(bed_id: str, payload: BedUpdate, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(bed, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.update",
        entity_type="beds",
        entity_id=bed.id,
        after=payload.model_dump(exclude_unset=True, mode="json"),
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.post("/beds/{bed_id}/reserve", response_model=BedOut)
def reserve_bed(bed_id: str, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    if bed.status != "vacant":
        raise conflict(f"Only a vacant bed can be reserved (current: {bed.status})")
    bed.status = "reserved"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.reserve",
        entity_type="beds",
        entity_id=bed.id,
        after={"status": "reserved"},
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.post("/beds/{bed_id}/release", response_model=BedOut)
def release_bed(bed_id: str, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    if bed.status not in {"reserved", "maintenance"}:
        raise conflict(f"Only a reserved or maintenance bed can be released (current: {bed.status})")
    bed.status = "vacant"
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.release",
        entity_type="beds",
        entity_id=bed.id,
        after={"status": "vacant"},
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.post("/beds/{bed_id}/deactivate", response_model=BedOut)
def deactivate_bed(bed_id: str, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    if bed.status == "occupied":
        raise conflict("Cannot deactivate an occupied bed")
    bed.deactivate()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.deactivate",
        entity_type="beds",
        entity_id=bed.id,
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.post("/beds/{bed_id}/reactivate", response_model=BedOut)
def reactivate_bed(bed_id: str, db: DbSession, user: AdminUser) -> BedOut:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    bed.reactivate()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.reactivate",
        entity_type="beds",
        entity_id=bed.id,
    )
    db.commit()
    db.refresh(bed)
    return BedOut.model_validate(bed)


@router.delete("/beds/{bed_id}", status_code=204)
def delete_bed(bed_id: str, db: DbSession, user: AdminUser) -> None:
    org_id = scoped_org_id(user)
    bed = _bed(db, org_id, bed_id)
    if bed.status == "occupied":
        raise conflict("Cannot delete an occupied bed")
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="bed.delete",
        entity_type="beds",
        entity_id=bed.id,
        before={"label": bed.label, "code": bed.code},
    )
    db.delete(bed)
    db.commit()


# ------------------------------------------------------------ availability


@router.get("/properties/{property_id}/availability", response_model=AvailabilityOut)
def get_availability(property_id: str, db: DbSession, user: StaffUser) -> AvailabilityOut:
    _property(db, scoped_org_id(user), property_id)
    rooms = db.scalars(
        select(Room)
        .where(Room.property_id == property_id, Room.is_active.is_(True))
        .order_by(Room.floor, Room.number)
    ).all()

    totals = BedAvailabilityOut(total=0, vacant=0, occupied=0, reserved=0, maintenance=0)
    per_room: list[RoomAvailabilityOut] = []
    building_beds: dict[str, BedAvailabilityOut] = {}
    building_rooms: dict[str, int] = {}

    for room in rooms:
        counts = _bed_counts(db, [room.id])
        _merge_counts(totals, counts)
        per_room.append(
            RoomAvailabilityOut(
                room_id=room.id,
                number=room.number,
                code=room.code,
                building_id=room.building_id,
                beds=counts,
            )
        )
        key = room.building_id or ""
        building_beds.setdefault(
            key, BedAvailabilityOut(total=0, vacant=0, occupied=0, reserved=0, maintenance=0)
        )
        _merge_counts(building_beds[key], counts)
        building_rooms[key] = building_rooms.get(key, 0) + 1

    buildings = db.scalars(
        select(Building)
        .where(Building.property_id == property_id, Building.is_active.is_(True))
        .order_by(Building.name)
    ).all()
    per_building: list[BuildingAvailabilityOut] = []
    for building in buildings:
        empty = BedAvailabilityOut(total=0, vacant=0, occupied=0, reserved=0, maintenance=0)
        per_building.append(
            BuildingAvailabilityOut(
                building_id=building.id,
                name=building.name,
                code=building.code,
                rooms=building_rooms.get(building.id, 0),
                beds=building_beds.get(building.id, empty),
            )
        )

    return AvailabilityOut(
        property_id=property_id, beds=totals, rooms=per_room, buildings=per_building
    )
