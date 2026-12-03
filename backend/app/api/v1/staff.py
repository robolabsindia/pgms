from __future__ import annotations

from datetime import date, datetime

from fastapi import APIRouter
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.api.deps import (
    AdminUser,
    CurrentUser,
    DbSession,
    StaffUser,
    scoped_org_id,
)
from app.core.errors import AppError, conflict, forbidden, not_found
from app.core.security import hash_password
from app.db.base import utcnow
from app.models import (
    ActivityLog,
    PERMISSIONS,
    Property,
    StaffAttendance,
    StaffProfile,
    StaffPropertyAccess,
    User,
)
from app.schemas import (
    ActivityLogOut,
    AttendanceCreate,
    AttendanceOut,
    MyAccessOut,
    StaffAccessCreate,
    StaffAccessOut,
    StaffCreate,
    StaffOut,
    StaffUpdate,
)
from app.services import access as access_service

router = APIRouter(tags=["staff"])

PERMISSION_LABELS: dict[str, str] = {
    "tenants.manage": "Add and edit tenants, admissions and move-outs",
    "properties.manage": "Buildings, rooms and beds",
    "rent.manage": "Rent rules, invoices, payments and deposits",
    "expenses.manage": "Expenses, bills and utilities",
    "maintenance.manage": "Complaints, activities and costs",
    "visitors.manage": "Visitor check-in and check-out",
    "notices.manage": "Notices and staff notifications",
    "staff.manage": "Add and edit staff members",
    "reports.view": "Dashboard and reports",
    "settings.manage": "Property and PG rules",
}


def _staff_out(db: Session, profile: StaffProfile) -> StaffOut:
    out = StaffOut.model_validate(profile)
    account = db.get(User, profile.user_id)
    if account:
        out.full_name = account.full_name
        out.email = account.email
        out.phone = account.phone
    prop = db.get(Property, profile.property_id)
    out.property_name = prop.name if prop else None
    out.access_property_ids = list(
        db.scalars(
            select(StaffPropertyAccess.property_id).where(
                StaffPropertyAccess.staff_id == profile.id
            )
        ).all()
    )
    return out


def _staff_or_404(db: Session, org_id: str, staff_id: str) -> StaffProfile:
    profile = db.get(StaffProfile, staff_id)
    if profile is None or profile.org_id != org_id:
        raise not_found("Staff member")
    return profile


@router.get("/permissions", response_model=MyAccessOut)
def my_access(db: DbSession, user: CurrentUser) -> MyAccessOut:
    """Capabilities and property scope of the caller, for UI gating."""
    allowed = access_service.allowed_properties(db, user)
    return MyAccessOut(
        role=user.role,
        permissions=sorted(access_service.effective_permissions(db, user)),
        all_properties=allowed is None,
        property_ids=[] if allowed is None else sorted(allowed),
    )


@router.get("/permissions/catalogue", response_model=list[dict])
def permission_catalogue(user: StaffUser) -> list[dict]:
    return [{"key": key, "label": PERMISSION_LABELS.get(key, key)} for key in PERMISSIONS]


@router.get("/staff", response_model=list[StaffOut])
def list_staff(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    include_inactive: bool = False,
) -> list[StaffOut]:
    stmt = select(StaffProfile).where(StaffProfile.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(StaffProfile.property_id == property_id)
    if not include_inactive:
        stmt = stmt.where(StaffProfile.is_active.is_(True))
    return [_staff_out(db, member) for member in db.scalars(stmt).all()]


@router.get("/staff/{staff_id}", response_model=StaffOut)
def get_staff(staff_id: str, db: DbSession, user: StaffUser) -> StaffOut:
    return _staff_out(db, _staff_or_404(db, scoped_org_id(user), staff_id))


@router.post("/staff", response_model=StaffOut, status_code=201)
def create_staff(payload: StaffCreate, db: DbSession, user: AdminUser) -> StaffOut:
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")

    prop = db.get(Property, payload.property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    if db.scalar(select(User).where(User.email == payload.email.lower())):
        raise conflict("A user with this email already exists")
    unknown = set(payload.permissions) - set(PERMISSIONS)
    if unknown:
        raise AppError(f"Unknown permission: {', '.join(sorted(unknown))}")

    account = User(
        org_id=org_id,
        email=payload.email.lower(),
        phone=payload.phone,
        full_name=payload.full_name,
        password_hash=hash_password(payload.password),
        role="staff",
    )
    db.add(account)
    db.flush()
    profile = StaffProfile(
        org_id=org_id,
        property_id=payload.property_id,
        user_id=account.id,
        designation=payload.designation,
        salary=payload.salary,
        joined_on=payload.joined_on,
        role=payload.role,
        responsibilities=payload.responsibilities,
        permissions=list(payload.permissions),
        all_properties=payload.all_properties,
    )
    db.add(profile)
    db.commit()
    db.refresh(profile)
    return _staff_out(db, profile)


@router.patch("/staff/{staff_id}", response_model=StaffOut)
def update_staff(
    staff_id: str, payload: StaffUpdate, db: DbSession, user: AdminUser
) -> StaffOut:
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")
    profile = _staff_or_404(db, org_id, staff_id)

    data = payload.model_dump(exclude_unset=True)
    account = db.get(User, profile.user_id)
    if account:
        for field in ("full_name", "phone"):
            if field in data:
                setattr(account, field, data.pop(field))
        if data.get("password"):
            account.password_hash = hash_password(data.pop("password"))
        else:
            data.pop("password", None)

    if "permissions" in data and data["permissions"] is not None:
        unknown = set(data["permissions"]) - set(PERMISSIONS)
        if unknown:
            raise AppError(f"Unknown permission: {', '.join(sorted(unknown))}")
    if "is_active" in data and data["is_active"] is not None:
        profile.deactivated_at = None if data["is_active"] else utcnow()
        if account:
            account.is_active = data["is_active"]

    for field, value in data.items():
        if value is not None:
            setattr(profile, field, value)
    db.commit()
    db.refresh(profile)
    return _staff_out(db, profile)


@router.delete("/staff/{staff_id}", status_code=204)
def deactivate_staff(staff_id: str, db: DbSession, user: AdminUser) -> None:
    """Soft-deactivate so history, attendance and audit rows keep their author."""
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")
    profile = _staff_or_404(db, org_id, staff_id)
    profile.is_active = False
    profile.deactivated_at = utcnow()
    account = db.get(User, profile.user_id)
    if account:
        account.is_active = False
    db.commit()


@router.delete("/staff/{staff_id}/purge", status_code=204)
def purge_staff(staff_id: str, db: DbSession, user: AdminUser) -> None:
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")
    profile = _staff_or_404(db, org_id, staff_id)
    account = db.get(User, profile.user_id)
    db.delete(profile)
    if account:
        account.is_active = False
    db.commit()


@router.get("/staff/{staff_id}/access", response_model=list[StaffAccessOut])
def list_staff_access(
    staff_id: str, db: DbSession, user: StaffUser
) -> list[StaffAccessOut]:
    profile = _staff_or_404(db, scoped_org_id(user), staff_id)
    rows = db.scalars(
        select(StaffPropertyAccess).where(StaffPropertyAccess.staff_id == profile.id)
    ).all()
    return [StaffAccessOut.model_validate(row) for row in rows]


@router.post("/staff/{staff_id}/access", response_model=StaffAccessOut, status_code=201)
def grant_staff_access(
    staff_id: str, payload: StaffAccessCreate, db: DbSession, user: AdminUser
) -> StaffAccessOut:
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")
    profile = _staff_or_404(db, org_id, staff_id)

    prop = db.get(Property, payload.property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")

    existing = db.scalar(
        select(StaffPropertyAccess).where(
            StaffPropertyAccess.staff_id == profile.id,
            StaffPropertyAccess.property_id == payload.property_id,
        )
    )
    if existing is not None:
        existing.can_manage = payload.can_manage
        existing.note = payload.note
        db.commit()
        db.refresh(existing)
        return StaffAccessOut.model_validate(existing)

    row = StaffPropertyAccess(
        org_id=org_id,
        staff_id=profile.id,
        property_id=payload.property_id,
        can_manage=payload.can_manage,
        note=payload.note,
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return StaffAccessOut.model_validate(row)


@router.delete("/staff/{staff_id}/access/{access_id}", status_code=204)
def revoke_staff_access(
    staff_id: str, access_id: str, db: DbSession, user: AdminUser
) -> None:
    org_id = scoped_org_id(user)
    access_service.require_permission(db, user, "staff.manage")
    profile = _staff_or_404(db, org_id, staff_id)
    row = db.get(StaffPropertyAccess, access_id)
    if row is None or row.staff_id != profile.id:
        raise not_found("Property access grant")
    db.delete(row)
    db.commit()


# ---------- attendance (kept alongside staff) ----------

@router.get("/attendance", response_model=list[AttendanceOut])
def list_attendance(
    db: DbSession,
    user: StaffUser,
    staff_id: str | None = None,
    day: date | None = None,
) -> list[AttendanceOut]:
    stmt = select(StaffAttendance).where(StaffAttendance.org_id == scoped_org_id(user))
    if staff_id:
        stmt = stmt.where(StaffAttendance.staff_id == staff_id)
    if day:
        stmt = stmt.where(StaffAttendance.day == day)
    records = db.scalars(stmt.order_by(StaffAttendance.day.desc())).all()
    return [AttendanceOut.model_validate(r) for r in records]


@router.post("/attendance", response_model=AttendanceOut, status_code=201)
def mark_attendance(
    payload: AttendanceCreate, db: DbSession, user: AdminUser
) -> AttendanceOut:
    org_id = scoped_org_id(user)
    profile = db.get(StaffProfile, payload.staff_id)
    if profile is None or profile.org_id != org_id:
        raise not_found("Staff member")
    existing = db.scalar(
        select(StaffAttendance).where(
            StaffAttendance.staff_id == payload.staff_id,
            StaffAttendance.day == payload.day,
        )
    )
    if existing is not None:
        existing.status = payload.status
        existing.note = payload.note
        db.commit()
        db.refresh(existing)
        return AttendanceOut.model_validate(existing)

    record = StaffAttendance(org_id=org_id, **payload.model_dump())
    db.add(record)
    db.commit()
    db.refresh(record)
    return AttendanceOut.model_validate(record)


# ---------- activity log ----------

@router.get("/activity", response_model=list[ActivityLogOut])
def list_activity(
    db: DbSession,
    user: AdminUser,
    user_id: str | None = None,
    entity_type: str | None = None,
    entity_id: str | None = None,
    action: str | None = None,
    since: datetime | None = None,
    limit: int = 100,
) -> list[ActivityLogOut]:
    """Owner/manager audit trail. Filters compose; newest first."""
    org_id = scoped_org_id(user)
    stmt = select(ActivityLog).where(ActivityLog.org_id == org_id)
    if user_id:
        stmt = stmt.where(ActivityLog.user_id == user_id)
    if entity_type:
        stmt = stmt.where(ActivityLog.entity_type == entity_type)
    if entity_id:
        stmt = stmt.where(ActivityLog.entity_id == entity_id)
    if action:
        stmt = stmt.where(ActivityLog.action == action.lower())
    if since:
        stmt = stmt.where(ActivityLog.created_at >= since)

    rows = db.scalars(
        stmt.order_by(ActivityLog.created_at.desc()).limit(max(1, min(limit, 500)))
    ).all()
    return [_activity_out(db, row) for row in rows]


@router.get("/activity/{log_id}", response_model=ActivityLogOut)
def get_activity(log_id: str, db: DbSession, user: AdminUser) -> ActivityLogOut:
    row = db.get(ActivityLog, log_id)
    if row is None or row.org_id != scoped_org_id(user):
        raise not_found("Activity")
    return _activity_out(db, row)


def _activity_out(db: Session, row: ActivityLog) -> ActivityLogOut:
    out = ActivityLogOut.model_validate(row)
    if row.user_id:
        actor = db.get(User, row.user_id)
        out.actor_name = actor.full_name if actor else None
    return out


def _guard_owner(user: User) -> None:
    if user.role != "owner":
        raise forbidden("Owner access required")
