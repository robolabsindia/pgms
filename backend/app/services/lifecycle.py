from __future__ import annotations

from datetime import date, datetime
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Admission, Bed, Room, Tenancy, TenancyEvent

def emit(
    db: Session,
    tenancy: Tenancy,
    kind: str,
    *,
    actor_id: str | None = None,
    payload: dict[str, Any] | None = None,
    occurred_at: datetime | None = None,
) -> TenancyEvent:
    """Append one row to a tenancy's timeline. Never raises."""
    event = TenancyEvent(
        org_id=tenancy.org_id,
        tenancy_id=tenancy.id,
        kind=kind,
        occurred_at=occurred_at or datetime.now(),
        payload=payload or {},
        actor_id=actor_id,
    )
    db.add(event)
    return event

def events_for(db: Session, tenancy_id: str) -> list[TenancyEvent]:
    return list(
        db.scalars(
            select(TenancyEvent)
            .where(TenancyEvent.tenancy_id == tenancy_id)
            .order_by(TenancyEvent.occurred_at, TenancyEvent.id)
        ).all()
    )

def resolve_rent(db: Session, bed: Bed) -> float:
    """Bed override wins, then the room's base rent."""
    if bed.rent_override is not None:
        return float(bed.rent_override)
    room = db.get(Room, bed.room_id)
    return float(room.base_rent) if room else 0.0

def next_admission_number(db: Session, org_id: str, when: date) -> str:
    """ADM-YYYYMM-#### scoped per org and month."""
    prefix = f"ADM-{when:%Y%m}-"
    used = db.scalars(
        select(Admission.admission_number).where(
            Admission.org_id == org_id, Admission.admission_number.like(f"{prefix}%")
        )
    ).all()
    highest = 0
    for value in used:
        tail = (value or "").rsplit("-", 1)[-1]
        if tail.isdigit():
            highest = max(highest, int(tail))
    return f"{prefix}{highest + 1:04d}"
