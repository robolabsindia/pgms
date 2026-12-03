from __future__ import annotations

from datetime import datetime

from fastapi import APIRouter, UploadFile
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import AdminUser, CurrentUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import AppError, conflict, not_found
from app.core.security import hash_password
from app.models import Admission, Bed, Property, Room, Tenancy, TenantProfile, User
from app.schemas import (
    TenancyCreate,
    TenancyEnd,
    TenancyOut,
    TenantCreate,
    TenantOut,
    TenantUpdate,
)
from app.services import documents as document_service
from app.services import lifecycle as lifecycle_service
from app.services.storage import storage

router = APIRouter(tags=["tenants"])


def _tenant_out(db: Session, user: User) -> TenantOut:
    profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == user.id))
    out = TenantOut(
        id=user.id,
        full_name=user.full_name,
        email=user.email,
        phone=user.phone,
        is_active=user.is_active,
        created_at=user.created_at,
    )
    if profile:
        out.id_type = profile.id_type
        out.id_number = profile.id_number
        out.id_document_url = profile.id_document_url
        out.photo_url = profile.photo_url
        out.permanent_address = profile.permanent_address
        out.occupation = profile.occupation
        out.emergency_name = profile.emergency_name
        out.emergency_phone = profile.emergency_phone
        out.emergency_relation = profile.emergency_relation
        out.kyc_verified = profile.kyc_verified
        out.status = profile.status
        out.moved_out_at = profile.moved_out_at

    tenancy = db.scalar(
        select(Tenancy).where(Tenancy.tenant_id == user.id, Tenancy.status.in_(("active", "notice")))
    )
    if tenancy:
        out.active_tenancy_id = tenancy.id
        out.rent_amount = tenancy.rent_amount
        prop = db.get(Property, tenancy.property_id)
        out.property_name = prop.name if prop else None
        bed = db.get(Bed, tenancy.bed_id)
        if bed:
            out.bed_label = bed.label
            room = db.get(Room, bed.room_id)
            out.room_number = room.number if room else None
    return out


def _bed_rent(db: Session, bed: Bed) -> float:
    return lifecycle_service.resolve_rent(db, bed)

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


@router.get("/tenants", response_model=list[TenantOut])
def list_tenants(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    search: str | None = None,
    status: str | None = None,
) -> list[TenantOut]:
    org_id = scoped_org_id(user)
    stmt = select(User).where(User.org_id == org_id, User.role == "tenant")
    if search:
        like = f"%{search.lower()}%"
        stmt = stmt.where(User.full_name.ilike(like) | User.email.ilike(like) | User.phone.ilike(like))
    tenants = db.scalars(stmt.order_by(User.full_name)).all()

    results = [_tenant_out(db, tenant) for tenant in tenants]
    if property_id:
        results = [t for t in results if t.property_name and _property_matches(db, t, property_id)]
    if status:
        results = [t for t in results if t.status == status]
    return results


def _property_matches(db: Session, tenant: TenantOut, property_id: str) -> bool:
    if not tenant.active_tenancy_id:
        return False
    tenancy = db.get(Tenancy, tenant.active_tenancy_id)
    return bool(tenancy and tenancy.property_id == property_id)


@router.post("/tenants", response_model=TenantOut, status_code=201)
def create_tenant(payload: TenantCreate, db: DbSession, user: AdminUser) -> TenantOut:
    org_id = scoped_org_id(user)
    if db.scalar(select(User).where(User.email == payload.email.lower())):
        raise conflict("A user with this email already exists")

    tenant = User(
        org_id=org_id,
        email=payload.email.lower(),
        phone=payload.phone,
        full_name=payload.full_name,
        password_hash=hash_password(payload.password),
        role="tenant",
    )
    db.add(tenant)
    db.flush()
    db.add(
        TenantProfile(
            user_id=tenant.id,
            org_id=org_id,
            id_type=payload.id_type,
            id_number=payload.id_number,
            permanent_address=payload.permanent_address,
            occupation=payload.occupation,
            emergency_name=payload.emergency_name,
            emergency_phone=payload.emergency_phone,
            emergency_relation=payload.emergency_relation,
        )
    )
    db.commit()
    db.refresh(tenant)
    return _tenant_out(db, tenant)


@router.get("/tenants/{tenant_id}", response_model=TenantOut)
def get_tenant(tenant_id: str, db: DbSession, user: StaffUser) -> TenantOut:
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != scoped_org_id(user) or tenant.role != "tenant":
        raise not_found("Tenant")
    return _tenant_out(db, tenant)


@router.patch("/tenants/{tenant_id}", response_model=TenantOut)
def update_tenant(
    tenant_id: str, payload: TenantUpdate, db: DbSession, user: AdminUser
) -> TenantOut:
    org_id = scoped_org_id(user)
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")

    data = payload.model_dump(exclude_unset=True)
    for field in ("full_name", "phone", "is_active"):
        if field in data:
            setattr(tenant, field, data.pop(field))

    profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == tenant.id))
    if profile is None:
        profile = TenantProfile(user_id=tenant.id, org_id=org_id)
        db.add(profile)
    for key, value in data.items():
        setattr(profile, key, value)

    db.commit()
    db.refresh(tenant)
    return _tenant_out(db, tenant)


@router.post("/tenants/{tenant_id}/documents", response_model=TenantOut)
def upload_document(
    tenant_id: str,
    db: DbSession,
    user: AdminUser,
    kind: str = "id",
    file: UploadFile | None = None,
) -> TenantOut:
    org_id = scoped_org_id(user)
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    if file is None:
        raise AppError("A file is required")

    url = storage.save(file, f"kyc/{org_id}")
    profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == tenant.id))
    if profile is None:
        profile = TenantProfile(user_id=tenant.id, org_id=org_id)
        db.add(profile)
    if kind == "photo":
        profile.photo_url = url
    else:
        profile.id_document_url = url
    document_service.register(
        db,
        org_id=org_id,
        owner_type="tenant",
        owner_id=tenant.id,
        kind=kind,
        filename=file.filename or "",
        url=url,
        uploaded_by=user.id,
    )
    db.commit()
    return _tenant_out(db, tenant)


@router.get("/tenancies", response_model=list[TenancyOut])
def list_tenancies(
    db: DbSession, user: StaffUser, property_id: str | None = None, status: str | None = None
) -> list[TenancyOut]:
    stmt = select(Tenancy).where(Tenancy.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Tenancy.property_id == property_id)
    if status:
        stmt = stmt.where(Tenancy.status == status)
    tenancies = db.scalars(stmt.order_by(Tenancy.start_date.desc())).all()
    return [_tenancy_out(db, t) for t in tenancies]


@router.post("/tenancies", response_model=TenancyOut, status_code=201)
def create_tenancy(payload: TenancyCreate, db: DbSession, user: AdminUser) -> TenancyOut:
    org_id = scoped_org_id(user)
    tenant = db.get(User, payload.tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    bed = db.get(Bed, payload.bed_id)
    if bed is None:
        raise not_found("Bed")
    room = db.get(Room, bed.room_id)
    prop = db.get(Property, room.property_id) if room else None
    if prop is None or prop.org_id != org_id:
        raise not_found("Bed")
    if bed.status == "occupied":
        raise conflict("Bed is already occupied")
    if db.scalar(
        select(Tenancy).where(Tenancy.tenant_id == tenant.id, Tenancy.status == "active")
    ):
        raise conflict("Tenant already has an active tenancy")

    tenancy = Tenancy(
        org_id=org_id,
        property_id=prop.id,
        bed_id=bed.id,
        tenant_id=tenant.id,
        rent_amount=payload.rent_amount if payload.rent_amount is not None else _bed_rent(db, bed),
        deposit_amount=payload.deposit_amount,
        start_date=payload.start_date,
        end_date=payload.end_date,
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
        admission_number=lifecycle_service.next_admission_number(db, org_id, payload.start_date),
        move_in_date=payload.start_date,
        rent_amount=tenancy.rent_amount,
        deposit_amount=payload.deposit_amount,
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
        payload={"admission_number": admission.admission_number, "bed_id": bed.id},
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)


@router.post("/tenancies/{tenancy_id}/end", response_model=TenancyOut)
def end_tenancy(
    tenancy_id: str, payload: TenancyEnd, db: DbSession, user: AdminUser
) -> TenancyOut:
    tenancy = db.get(Tenancy, tenancy_id)
    if tenancy is None or tenancy.org_id != scoped_org_id(user):
        raise not_found("Tenancy")
    if tenancy.status == "ended":
        raise conflict("Tenancy already ended")

    tenancy.status = "ended"
    tenancy.end_date = payload.end_date
    tenancy.move_out_reason = payload.reason
    tenancy.exit_reason = payload.reason
    bed = db.get(Bed, tenancy.bed_id)
    if bed:
        bed.status = "vacant"
    admission = db.scalar(select(Admission).where(Admission.tenancy_id == tenancy.id))
    if admission:
        admission.status = "completed"
    profile = db.scalar(select(TenantProfile).where(TenantProfile.user_id == tenancy.tenant_id))
    if profile:
        profile.status = "moved_out"
        profile.moved_out_at = datetime.now()
    lifecycle_service.emit(
        db, tenancy, "checked_out", actor_id=user.id, payload={"end_date": payload.end_date.isoformat()}
    )
    db.commit()
    db.refresh(tenancy)
    return _tenancy_out(db, tenancy)


@router.get("/me/tenancy", response_model=TenancyOut | None)
def my_tenancy(db: DbSession, user: CurrentUser) -> TenancyOut | None:
    tenancy = db.scalar(
        select(Tenancy).where(Tenancy.tenant_id == user.id, Tenancy.status.in_(("active", "notice")))
    )
    return _tenancy_out(db, tenancy) if tenancy else None
