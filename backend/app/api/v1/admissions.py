from __future__ import annotations

from datetime import date, datetime

from fastapi import APIRouter
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import AdminUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import conflict, not_found
from app.models import (
    Admission,
    Bed,
    Building,
    Property,
    Room,
    Tenancy,
    TenancyEvent,
    TenancyTransfer,
    TenantProfile,
    User,
)
from app.schemas import (
    AdmissionCreate,
    AdmissionOut,
    AvailableBedOut,
    CheckOutRequest,
    NoticeGive,
    TenancyEventOut,
    TenancyOut,
    TenancyTransferOut,
    TransferCreate,
)
from app.services import audit
from app.services import lifecycle as lifecycle_service
from app.services import notifications as notifications_service

router = APIRouter(tags=["admissions"])

def _occupied_bed_ids(db: Session, org_id: str) -> set[str]:
    rows = db.scalars(
        select(Tenancy.bed_id).where(
            Tenancy.org_id == org_id, Tenancy.status.in_(("active", "notice"))
        )
    ).all()
    return {row for row in rows if row}

def _bed_rent(db: Session, bed: Bed) -> float:
    return lifecycle_service.resolve_rent(db, bed)

def _bed_context(db: Session, bed_id: str) -> tuple[Bed, Room, Property, Building | None]:
    bed = db.get(Bed, bed_id)
    if bed is None:
        raise not_found("Bed")
    room = db.get(Room, bed.room_id)
    if room is None:
        raise not_found("Room")
    prop = db.get(Property, room.property_id)
    if prop is None:
        raise not_found("Property")
    building = db.get(Building, room.building_id) if room.building_id else None
    return bed, room, prop, building

def _tenancy_out(db: Session, tenancy: Tenancy) -> TenancyOut:
    out = TenancyOut.model_validate(tenancy)
    tenant = db.get(User, tenancy.tenant_id)
    out.tenant_name = tenant.full_name if tenant else None
    bed = db.get(Bed, tenancy.bed_id)
    if bed:
        out.bed_label = bed.label
        room = db.get(Room, bed.room_id)
        out.room_number = room.number if room else None
    return out

def _admission_out(db: Session, admission: Admission) -> AdmissionOut:
    out = AdmissionOut.model_validate(admission)
    tenant = db.get(User, admission.tenant_id)
    out.tenant_name = tenant.full_name if tenant else None
    bed = db.get(Bed, admission.bed_id)
    if bed:
        out.bed_label = bed.label
        room = db.get(Room, bed.room_id)
        out.room_number = room.number if room else None
    return out

def _bed_label(db: Session, bed_id: str | None) -> str | None:
    if not bed_id:
        return None
    bed = db.get(Bed, bed_id)
    return bed.label if bed else None

# ------------------------------------------------------------ available beds

@router.get("/properties/{property_id}/available-beds", response_model=list[AvailableBedOut])
def available_beds(
    property_id: str, db: DbSession, user: StaffUser, with_reserved: bool = False
) -> list[AvailableBedOut]:
    org_id = scoped_org_id(user)
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")

    taken = _occupied_bed_ids(db, org_id)
    allowed = {"vacant", "reserved"} if with_reserved else {"vacant"}
    rooms = db.scalars(
        select(Room)
        .where(Room.property_id == property_id, Room.is_active.is_(True))
        .order_by(Room.floor, Room.number)
    ).all()

    result: list[AvailableBedOut] = []
    for room in rooms:
        building = db.get(Building, room.building_id) if room.building_id else None
        beds = db.scalars(
            select(Bed).where(Bed.room_id == room.id, Bed.is_active.is_(True)).order_by(Bed.label)
        ).all()
        for bed in beds:
            if bed.id in taken or bed.status not in allowed:
                continue
            result.append(
                AvailableBedOut(
                    bed_id=bed.id,
                    bed_code=bed.code or f"{room.code}-{bed.label}",
                    bed_label=bed.label,
                    status=bed.status,
                    room_id=room.id,
                    room_number=room.number,
                    room_code=room.code,
                    occupancy_type=room.occupancy_type,
                    building_id=building.id if building else None,
                    building_name=building.name if building else None,
                    rent=_bed_rent(db, bed),
                )
            )
    return result

# ------------------------------------------------------------ admissions

@router.get("/admissions", response_model=list[AdmissionOut])
def list_admissions(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    status: str | None = None,
) -> list[AdmissionOut]:
    stmt = select(Admission).where(Admission.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Admission.property_id == property_id)
    if status:
        stmt = stmt.where(Admission.status == status)
    rows = db.scalars(stmt.order_by(Admission.created_at.desc())).all()
    return [_admission_out(db, row) for row in rows]

@router.get("/admissions/{admission_id}", response_model=AdmissionOut)
def get_admission(admission_id: str, db: DbSession, user: StaffUser) -> AdmissionOut:
    admission = db.get(Admission, admission_id)
    if admission is None or admission.org_id != scoped_org_id(user):
        raise not_found("Admission")
    return _admission_out(db, admission)

@router.post("/admissions", response_model=AdmissionOut, status_code=201)
def create_admission(payload: AdmissionCreate, db: DbSession, user: AdminUser) -> AdmissionOut:
    org_id = scoped_org_id(user)
    tenant = db.get(User, payload.tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    bed, room, prop, _building = _bed_context(db, payload.bed_id)
    if prop.org_id != org_id:
        raise not_found("Bed")
    if bed.status == "occupied" or bed.id in _occupied_bed_ids(db, org_id):
        raise conflict("Bed is already occupied")
    if db.scalar(
        select(Tenancy).where(Tenancy.tenant_id == tenant.id, Tenancy.status.in_(("active", "notice")))
    ):
        raise conflict("Tenant already has an active tenancy")

    rent = payload.rent_amount if payload.rent_amount is not None else _bed_rent(db, bed)
    tenancy = Tenancy(
        org_id=org_id,
        property_id=prop.id,
        bed_id=bed.id,
        tenant_id=tenant.id,
        rent_amount=rent,
        deposit_amount=payload.deposit_amount,
        start_date=payload.move_in_date,
        expected_move_out_date=payload.expected_move_out_date,
        status="active",
    )
    bed.status = "occupied"
    db.add(tenancy)
    db.flush()

    admission = Admission(
        org_id=org_id,
        tenancy_id=tenancy.id,
        tenant_id=tenant.id,
        property_id=prop.id,
        bed_id=bed.id,
        admission_number=lifecycle_service.next_admission_number(
            db, org_id, payload.move_in_date
        ),
        move_in_date=payload.move_in_date,
        rent_amount=rent,
        deposit_amount=payload.deposit_amount,
        deposit_paid=payload.deposit_paid,
        notes=payload.notes,
        status="active",
        created_by=user.id,
    )
    db.add(admission)
    lifecycle_service.emit(
        db,
        tenancy,
        "admitted",
        actor_id=user.id,
        payload={
            "admission_number": admission.admission_number,
            "bed_id": bed.id,
            "room_id": room.id,
            "rent_amount": rent,
            "deposit_amount": payload.deposit_amount,
        },
    )
    profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == tenant.id))
    if profile:
        profile.status = "active"
        profile.moved_out_at = None

    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="admission.create",
        entity_type="admission",
        entity_id=admission.id,
        after={"tenancy_id": tenancy.id, "bed_id": bed.id, "rent_amount": rent},
    )
    notifications_service.notify(
        db,
        org_id=org_id,
        user_ids=[tenant.id],
        kind="admission",
        title=f"Welcome to {prop.name}",
        body=(
            f"Admission {admission.admission_number} confirmed for {prop.name}, "
            f"room {room.number} bed {bed.label}. Rent ₹{rent:,.0f}."
        ),
        property_id=prop.id,
        related_type="admission",
        related_id=admission.id,
    )
    db.commit()
    db.refresh(admission)
    return _admission_out(db, admission)

@router.post("/admissions/{admission_id}/cancel", response_model=AdmissionOut)
def cancel_admission(admission_id: str, db: DbSession, user: AdminUser) -> AdmissionOut:
    admission = db.get(Admission, admission_id)
    if admission is None or admission.org_id != scoped_org_id(user):
        raise not_found("Admission")
    if admission.status != "active":
        raise conflict("Only active admissions can be cancelled")

    admission.status = "cancelled"
    tenancy = db.get(Tenancy, admission.tenancy_id)
    if tenancy and tenancy.status in ("active", "notice"):
        tenancy.status = "cancelled"
        bed = db.get(Bed, tenancy.bed_id)
        if bed:
            bed.status = "vacant"
        lifecycle_service.emit(
            db, tenancy, "checked_out", actor_id=user.id, payload={"reason": "admission cancelled"}
        )
    audit.record(
        db,
        org_id=admission.org_id,
        user_id=user.id,
        action="admission.cancel",
        entity_type="admission",
        entity_id=admission.id,
    )
    db.commit()
    db.refresh(admission)
    return _admission_out(db, admission)

# ------------------------------------------------------------ transfers

@router.get("/tenancies/{tenancy_id}/transfers", response_model=list[TenancyTransferOut])
def list_transfers(tenancy_id: str, db: DbSession, user: StaffUser) -> list[TenancyTransferOut]:
    tenancy = _tenancy(db, user, tenancy_id)
    rows = db.scalars(
        select(TenancyTransfer)
        .where(TenancyTransfer.tenancy_id == tenancy.id)
        .order_by(TenancyTransfer.created_at.desc())
    ).all()
    output: list[TenancyTransferOut] = []
    for row in rows:
        out = TenancyTransferOut.model_validate(row)
        out.from_bed_label = _bed_label(db, row.from_bed_id)
        out.to_bed_label = _bed_label(db, row.to_bed_id)
        output.append(out)
    return output

@router.post("/tenancies/{tenancy_id}/transfer", response_model=TenancyOut)
def transfer_tenancy(
    tenancy_id: str, payload: TransferCreate, db: DbSession, user: AdminUser
) -> TenancyOut:
    org_id = scoped_org_id(user)
    tenancy = _tenancy(db, user, tenancy_id)
    if tenancy.status not in ("active", "notice"):
        raise conflict("Only active tenancies can be transferred")
    if payload.to_bed_id == tenancy.bed_id:
        raise conflict("Tenant is already on this bed")

    target, target_room, target_prop, _ = _bed_context(db, payload.to_bed_id)
    if target_prop.org_id != org_id:
        raise not_found("Bed")
    if target.status != "vacant" or target.id in _occupied_bed_ids(db, org_id):
        raise conflict("Target bed is not vacant")

    old_bed = db.get(Bed, tenancy.bed_id)
    rent_before = tenancy.rent_amount
    rent_after = (
        payload.rent_amount if payload.rent_amount is not None else _bed_rent(db, target)
    )

    transfer = TenancyTransfer(
        org_id=org_id,
        tenancy_id=tenancy.id,
        from_bed_id=old_bed.id if old_bed else None,
        to_bed_id=target.id,
        effective_date=payload.effective_date,
        reason=payload.reason,
        rent_before=rent_before,
        rent_after=rent_after,
        created_by=user.id,
    )
    db.add(transfer)

    if old_bed:
        old_bed.status = "vacant"
    target.status = "occupied"
    tenancy.bed_id = target.id
    tenancy.property_id = target_prop.id
    tenancy.rent_amount = rent_after

    lifecycle_service.emit(
        db,
        tenancy,
        "transferred",
        actor_id=user.id,
        payload={
            "from_bed_id": old_bed.id if old_bed else None,
            "to_bed_id": target.id,
            "from_room_id": old_bed.room_id if old_bed else None,
            "to_room_id": target_room.id,
            "rent_before": rent_before,
            "rent_after": rent_after,
            "effective_date": payload.effective_date.isoformat(),
        },
    )
    if rent_after != rent_before:
        lifecycle_service.emit(
            db,
            tenancy,
            "rent_changed",
            actor_id=user.id,
            payload={"from": rent_before, "to": rent_after},
        )
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="tenancy.transfer",
        entity_type="tenancy",
        entity_id=tenancy.id,
        before={"bed_id": old_bed.id if old_bed else None, "rent_amount": rent_before},
        after={"bed_id": target.id, "rent_amount": rent_after},
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)

# ------------------------------------------------------------ check-in / notice / check-out

@router.post("/tenancies/{tenancy_id}/check-in", response_model=TenancyOut)
def check_in(tenancy_id: str, db: DbSession, user: AdminUser) -> TenancyOut:
    tenancy = _tenancy(db, user, tenancy_id)
    if tenancy.checked_in_at is not None:
        raise conflict("Tenant has already checked in")
    if tenancy.status not in ("active", "notice"):
        raise conflict("Tenancy is not active")

    tenancy.checked_in_at = datetime.now()
    lifecycle_service.emit(
        db, tenancy, "checked_in", actor_id=user.id, occurred_at=tenancy.checked_in_at
    )
    audit.record(
        db,
        org_id=tenancy.org_id,
        user_id=user.id,
        action="tenancy.check_in",
        entity_type="tenancy",
        entity_id=tenancy.id,
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)

@router.post("/tenancies/{tenancy_id}/notice", response_model=TenancyOut)
def give_notice(
    tenancy_id: str, payload: NoticeGive, db: DbSession, user: AdminUser
) -> TenancyOut:
    tenancy = _tenancy(db, user, tenancy_id)
    if tenancy.status not in ("active", "notice"):
        raise conflict("Tenancy is not active")

    tenancy.status = "notice"
    tenancy.expected_move_out_date = payload.expected_move_out_date
    tenancy.notice_given_on = payload.notice_given_on or date.today()
    if payload.reason:
        tenancy.move_out_reason = payload.reason

    lifecycle_service.emit(
        db,
        tenancy,
        "notice_given",
        actor_id=user.id,
        payload={
            "expected_move_out_date": payload.expected_move_out_date.isoformat(),
            "notice_given_on": tenancy.notice_given_on.isoformat(),
            "reason": payload.reason,
        },
    )
    audit.record(
        db,
        org_id=tenancy.org_id,
        user_id=user.id,
        action="tenancy.notice",
        entity_type="tenancy",
        entity_id=tenancy.id,
        after={"expected_move_out_date": payload.expected_move_out_date.isoformat()},
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)

@router.post("/tenancies/{tenancy_id}/check-out", response_model=TenancyOut)
def check_out(
    tenancy_id: str, db: DbSession, user: AdminUser, payload: CheckOutRequest | None = None
) -> TenancyOut:
    tenancy = _tenancy(db, user, tenancy_id)
    payload = payload or CheckOutRequest()
    if tenancy.status in ("ended", "cancelled"):
        raise conflict("Tenancy is already closed")

    now = datetime.now()
    tenancy.status = "ended"
    tenancy.checked_out_at = payload.checked_out_at or now
    tenancy.end_date = payload.end_date or tenancy.checked_out_at.date()
    tenancy.exit_reason = payload.exit_reason or tenancy.move_out_reason
    tenancy.exit_notes = payload.exit_notes
    # Keep the notice reason in sync so exit and churn views agree on one value.
    tenancy.move_out_reason = tenancy.exit_reason

    bed = db.get(Bed, tenancy.bed_id)
    if bed:
        bed.status = "vacant"

    admission = db.scalar(select(Admission).where(Admission.tenancy_id == tenancy.id))
    if admission:
        admission.status = "completed"
        admission.actual_move_out_date = tenancy.end_date
        if payload.deposit_refund is not None:
            admission.deposit_refunded = payload.deposit_refund

    tenant = db.get(User, tenancy.tenant_id)
    if tenant:
        profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == tenant.id))
        if profile:
            profile.status = "moved_out"
            profile.moved_out_at = tenancy.checked_out_at

    lifecycle_service.emit(
        db,
        tenancy,
        "checked_out",
        actor_id=user.id,
        occurred_at=tenancy.checked_out_at,
        payload={
            "end_date": tenancy.end_date.isoformat(),
            "exit_reason": tenancy.exit_reason,
            "deposit_refunded": admission.deposit_refunded if admission else 0.0,
        },
    )
    audit.record(
        db,
        org_id=tenancy.org_id,
        user_id=user.id,
        action="tenancy.check_out",
        entity_type="tenancy",
        entity_id=tenancy.id,
        after={"end_date": tenancy.end_date.isoformat(), "exit_reason": tenancy.exit_reason},
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)

# ------------------------------------------------------------ history

@router.get("/tenancies/{tenancy_id}/events", response_model=list[TenancyEventOut])
def list_events(tenancy_id: str, db: DbSession, user: StaffUser) -> list[TenancyEventOut]:
    tenancy = _tenancy(db, user, tenancy_id)
    return [
        TenancyEventOut.model_validate(row)
        for row in lifecycle_service.events_for(db, tenancy.id)
    ]

@router.get("/tenants/{tenant_id}/history", response_model=list[TenancyOut])
def tenant_history(tenant_id: str, db: DbSession, user: StaffUser) -> list[TenancyOut]:
    org_id = scoped_org_id(user)
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    rows = db.scalars(
        select(Tenancy)
        .where(Tenancy.tenant_id == tenant.id)
        .order_by(Tenancy.created_at.desc(), Tenancy.start_date.desc())
    ).all()
    return [_tenancy_out(db, row) for row in rows]

@router.get("/tenants/{tenant_id}/allocation", response_model=TenancyOut | None)
def tenant_allocation(tenant_id: str, db: DbSession, user: StaffUser) -> TenancyOut | None:
    org_id = scoped_org_id(user)
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    tenancy = db.scalar(
        select(Tenancy).where(
            Tenancy.tenant_id == tenant.id, Tenancy.status.in_(("active", "notice"))
        )
    )
    return _tenancy_out(db, tenancy) if tenancy else None

def _tenancy(db: Session, user: object, tenancy_id: str) -> Tenancy:
    tenancy = db.get(Tenancy, tenancy_id)
    org_id = scoped_org_id(user)  # type: ignore[arg-type]
    if tenancy is None or tenancy.org_id != org_id:
        raise not_found("Tenancy")
    return tenancy
