from __future__ import annotations

from datetime import date

from fastapi import APIRouter, Query, UploadFile
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.api.deps import AdminUser, CurrentUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import AppError, conflict, forbidden, not_found
from app.db.base import utc_day_window, utcnow
from app.models import Bed, Property, Room, Tenancy, User, Visitor, VisitorLog
from app.schemas import (
    VisitorCheckIn,
    VisitorCheckOut,
    VisitorLogOut,
    VisitorOut,
    VisitorStatsOut,
    VisitorUpdate,
)
from app.services import documents
from app.services import notifications as notifications_service

router = APIRouter(tags=["visitors"])

CHECKED_IN = "checked_in"
CHECKED_OUT = "checked_out"


def _room_for(db: Session, tenant_id: str | None) -> str | None:
    """Room number of the tenant's live tenancy, if any."""
    if not tenant_id:
        return None
    tenancy = db.scalars(
        select(Tenancy)
        .where(Tenancy.tenant_id == tenant_id, Tenancy.end_date.is_(None))
        .order_by(Tenancy.start_date.desc())
    ).first()
    if tenancy is None:
        return None
    bed = db.get(Bed, tenancy.bed_id)
    if bed is None:
        return None
    room = db.get(Room, bed.room_id)
    return room.number if room else None


def _visitor_out(db: Session, visitor: Visitor) -> VisitorOut:
    out = VisitorOut.model_validate(visitor)
    prop = db.get(Property, visitor.property_id)
    out.property_name = prop.name if prop else None
    if visitor.tenant_id:
        tenant = db.get(User, visitor.tenant_id)
        out.tenant_name = tenant.full_name if tenant else None
        out.tenant_room = _room_for(db, visitor.tenant_id)
    return out


def _log(
    db: Session,
    visitor: Visitor,
    action: str,
    actor_id: str | None,
    note: str = "",
) -> VisitorLog:
    entry = VisitorLog(
        org_id=visitor.org_id,
        visitor_id=visitor.id,
        action=action,
        note=note[:240],
        actor_id=actor_id,
    )
    db.add(entry)
    return entry


def _visitor_or_404(db: Session, org_id: str, visitor_id: str) -> Visitor:
    visitor = db.get(Visitor, visitor_id)
    if visitor is None or visitor.org_id != org_id:
        raise not_found("Visitor")
    return visitor


def _check_property(db: Session, org_id: str, property_id: str) -> Property:
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    return prop


def _check_tenant(db: Session, org_id: str, tenant_id: str) -> User:
    tenant = db.get(User, tenant_id)
    if tenant is None or tenant.org_id != org_id or tenant.role != "tenant":
        raise not_found("Tenant")
    return tenant


@router.get("/visitors", response_model=list[VisitorOut])
def list_visitors(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    tenant_id: str | None = None,
    status: str | None = None,
    search: str | None = None,
    on: date | None = Query(default=None, description="Filter to visits active on this day"),
) -> list[VisitorOut]:
    org_id = scoped_org_id(user)
    stmt = select(Visitor).where(Visitor.org_id == org_id)
    if property_id:
        stmt = stmt.where(Visitor.property_id == property_id)
    if tenant_id:
        stmt = stmt.where(Visitor.tenant_id == tenant_id)
    if status:
        stmt = stmt.where(Visitor.status == status)
    if search:
        like = f"%{search.lower()}%"
        stmt = stmt.where(
            or_(
                func.lower(Visitor.full_name).like(like),
                func.lower(Visitor.phone).like(like),
                func.lower(Visitor.badge_no).like(like),
                func.lower(Visitor.vehicle_no).like(like),
            )
        )
    if on:
        # Rows store naive UTC; the UI filters by local calendar day. Convert that local
        # day to its exact UTC half-open window instead of comparing raw timestamps.
        start, end = utc_day_window(on)
        stmt = stmt.where(
            or_(
                Visitor.expected_at.between(start, end),
                Visitor.checked_in_at.between(start, end),
                Visitor.created_at.between(start, end),
            )
        )
    visitors = db.scalars(stmt.order_by(Visitor.created_at.desc())).all()
    return [_visitor_out(db, v) for v in visitors]


@router.get("/visitors/stats", response_model=VisitorStatsOut)
def visitor_stats(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
) -> VisitorStatsOut:
    org_id = scoped_org_id(user)
    start, end = utc_day_window(date.today())

    def count(*where) -> int:
        stmt = select(func.count()).select_from(Visitor).where(Visitor.org_id == org_id, *where)
        if property_id:
            stmt = stmt.where(Visitor.property_id == property_id)
        return db.scalar(stmt) or 0

    return VisitorStatsOut(
        property_id=property_id,
        on_site=count(Visitor.status == CHECKED_IN),
        expected_today=count(Visitor.status == "expected", Visitor.expected_at.between(start, end)),
        checked_out_today=count(Visitor.status == CHECKED_OUT, Visitor.checked_out_at.between(start, end)),
        total=count(),
    )


@router.post("/visitors", status_code=201, response_model=VisitorOut)
def register_visitor(db: DbSession, user: StaffUser, payload: VisitorCheckIn) -> VisitorOut:
    """Register an expected visitor without admitting them yet."""
    org_id = scoped_org_id(user)
    _check_property(db, org_id, payload.property_id)
    if payload.tenant_id:
        _check_tenant(db, org_id, payload.tenant_id)
    visitor = Visitor(
        org_id=org_id,
        **payload.model_dump(exclude_none=False),
        status="expected",
        created_by=user.id,
    )
    db.add(visitor)
    db.flush()
    _log(db, visitor, "expected", user.id, payload.notes)
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


def _notify_tenant(db: Session, visitor: Visitor, title: str, body: str) -> None:
    """Tell the host their visitor is at the gate. Silently skip walk-ins."""
    if not visitor.tenant_id:
        return
    notifications_service.notify(
        db,
        org_id=visitor.org_id,
        user_ids=[visitor.tenant_id],
        kind="visitor",
        title=title[:160],
        body=body,
        property_id=visitor.property_id,
        related_type="visitor",
        related_id=visitor.id,
    )


@router.post("/visitors/check-in", status_code=201, response_model=VisitorOut)
def check_in(db: DbSession, user: StaffUser, payload: VisitorCheckIn) -> VisitorOut:
    org_id = scoped_org_id(user)
    _check_property(db, org_id, payload.property_id)
    if payload.tenant_id:
        _check_tenant(db, org_id, payload.tenant_id)
    now = utcnow()
    visitor = Visitor(
        org_id=org_id,
        **payload.model_dump(exclude_none=False),
        status=CHECKED_IN,
        checked_in_at=now,
        created_by=user.id,
    )
    db.add(visitor)
    db.flush()
    _log(db, visitor, "checked_in", user.id, payload.notes)
    _notify_tenant(
        db,
        visitor,
        f"Visitor at the gate: {visitor.full_name}",
        f"{visitor.full_name} ({visitor.relation or 'visitor'}) has checked in."
        + (f" Purpose: {visitor.purpose}." if visitor.purpose else ""),
    )
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.get("/visitors/{visitor_id}", response_model=VisitorOut)
def get_visitor(db: DbSession, user: StaffUser, visitor_id: str) -> VisitorOut:
    return _visitor_out(db, _visitor_or_404(db, scoped_org_id(user), visitor_id))


@router.patch("/visitors/{visitor_id}", response_model=VisitorOut)
def update_visitor(
    db: DbSession,
    user: StaffUser,
    visitor_id: str,
    payload: VisitorUpdate,
) -> VisitorOut:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    changes = payload.model_dump(exclude_unset=True)
    for field, value in changes.items():
        setattr(visitor, field, value)
    if changes:
        _log(db, visitor, "updated", user.id, ", ".join(sorted(changes)))
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.post("/visitors/{visitor_id}/check-in", response_model=VisitorOut)
def check_in_existing(db: DbSession, user: StaffUser, visitor_id: str) -> VisitorOut:
    """Admit a visitor who was already registered as expected."""
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    if visitor.status == CHECKED_IN:
        raise conflict("Visitor is already checked in")
    if visitor.status == CHECKED_OUT:
        raise conflict("Visitor has already checked out")
    if visitor.status == "denied":
        raise conflict("Visitor was denied entry")
    if visitor.is_blacklisted:
        raise forbidden("Visitor is blacklisted")
    visitor.status = CHECKED_IN
    visitor.checked_in_at = utcnow()
    _log(db, visitor, "checked_in", user.id)
    _notify_tenant(
        db,
        visitor,
        f"Visitor at the gate: {visitor.full_name}",
        f"{visitor.full_name} ({visitor.relation or 'visitor'}) has checked in.",
    )
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.post("/visitors/{visitor_id}/check-out", response_model=VisitorOut)
def check_out(
    db: DbSession,
    user: StaffUser,
    visitor_id: str,
    payload: VisitorCheckOut | None = None,
) -> VisitorOut:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    if visitor.status != CHECKED_IN:
        raise conflict("Visitor is not checked in")
    visitor.status = CHECKED_OUT
    visitor.checked_out_at = utcnow()
    _log(db, visitor, "checked_out", user.id, (payload.note if payload else "") or "")
    _notify_tenant(
        db,
        visitor,
        f"Visitor checked out: {visitor.full_name}",
        f"{visitor.full_name} has left the premises.",
    )
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.post("/visitors/{visitor_id}/deny", response_model=VisitorOut)
def deny_visitor(
    db: DbSession,
    user: StaffUser,
    visitor_id: str,
    payload: VisitorCheckOut | None = None,
) -> VisitorOut:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    if visitor.status in {CHECKED_OUT, "denied"}:
        raise conflict("Visitor pass is already closed")
    visitor.status = "denied"
    visitor.checked_out_at = utcnow()
    _log(db, visitor, "denied", user.id, (payload.note if payload else "") or "")
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.post("/visitors/{visitor_id}/cancel", response_model=VisitorOut)
def cancel_visitor(db: DbSession, user: StaffUser, visitor_id: str) -> VisitorOut:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    if visitor.status != "expected":
        raise conflict("Only an expected visit can be cancelled")
    visitor.status = "cancelled"
    _log(db, visitor, "cancelled", user.id)
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.post("/visitors/{visitor_id}/photo", response_model=VisitorOut)
def upload_photo(
    db: DbSession,
    user: StaffUser,
    visitor_id: str,
    file: UploadFile,
) -> VisitorOut:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    document = documents.attach(
        db,
        org_id=visitor.org_id,
        owner_type="visitor",
        owner_id=visitor.id,
        kind="photo",
        upload=file,
        uploaded_by=user.id,
    )
    visitor.photo_url = document.url
    _log(db, visitor, "photo", user.id, document.filename)
    db.commit()
    db.refresh(visitor)
    return _visitor_out(db, visitor)


@router.get("/visitors/{visitor_id}/logs", response_model=list[VisitorLogOut])
def visitor_logs(db: DbSession, user: StaffUser, visitor_id: str) -> list[VisitorLogOut]:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    entries = db.scalars(
        select(VisitorLog)
        .where(VisitorLog.visitor_id == visitor.id)
        .order_by(VisitorLog.created_at)
    ).all()
    results: list[VisitorLogOut] = []
    for entry in entries:
        item = VisitorLogOut.model_validate(entry)
        actor = db.get(User, entry.actor_id) if entry.actor_id else None
        item.actor_name = actor.full_name if actor else None
        results.append(item)
    return results


@router.delete("/visitors/{visitor_id}", status_code=204)
def delete_visitor(db: DbSession, user: AdminUser, visitor_id: str) -> None:
    visitor = _visitor_or_404(db, scoped_org_id(user), visitor_id)
    db.query(VisitorLog).filter(VisitorLog.visitor_id == visitor.id).delete()
    db.delete(visitor)
    db.commit()


@router.get("/me/visitors", response_model=list[VisitorOut])
def my_visitors(db: DbSession, user: CurrentUser) -> list[VisitorOut]:
    """Resident view: only the visitors they are hosting."""
    if user.role != "tenant":
        raise forbidden("Resident access required")
    visitors = db.scalars(
        select(Visitor)
        .where(Visitor.org_id == user.org_id, Visitor.tenant_id == user.id)
        .order_by(Visitor.created_at.desc())
    ).all()
    return [_visitor_out(db, v) for v in visitors]
