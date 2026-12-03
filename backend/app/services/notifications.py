from __future__ import annotations

from datetime import datetime
from typing import Iterable, Sequence

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.base import utcnow
from app.models import Bed, Notice, Notification, Room, Tenancy

# ------------------------------------------------------------------ audiences


def active_tenancies(db: Session, org_id: str, property_id: str | None = None) -> list[Tenancy]:
    """Live tenancies, optionally narrowed to one property."""
    stmt = select(Tenancy).where(Tenancy.org_id == org_id, Tenancy.status.in_(["active", "notice"]))
    if property_id:
        stmt = stmt.where(Tenancy.property_id == property_id)
    return list(db.scalars(stmt).all())


def tenant_ids_for_room(db: Session, org_id: str, room_id: str) -> list[str]:
    """Residents currently holding a bed in this room."""
    bed_ids = list(db.scalars(select(Bed.id).where(Bed.room_id == room_id)).all())
    if not bed_ids:
        return []
    rows = db.scalars(
        select(Tenancy).where(
            Tenancy.org_id == org_id,
            Tenancy.status.in_(["active", "notice"]),
            Tenancy.bed_id.in_(bed_ids),
        )
    ).all()
    return [t.tenant_id for t in rows]


def resolve_audience(
    db: Session,
    org_id: str,
    property_id: str,
    audience: str = "all",
    audience_id: str | None = None,
) -> list[str]:
    """Turn an (audience, audience_id) pair into the list of user ids to notify."""
    if audience == "tenant":
        if not audience_id:
            return []
        live = db.scalar(
            select(Tenancy).where(
                Tenancy.org_id == org_id,
                Tenancy.tenant_id == audience_id,
                Tenancy.status.in_(["active", "notice"]),
            )
        )
        return [audience_id] if live else []
    if audience == "room":
        if not audience_id:
            return []
        return tenant_ids_for_room(db, org_id, audience_id)
    # "all" and "property" both mean every resident of the property
    return [t.tenant_id for t in active_tenancies(db, org_id, property_id)]


# ------------------------------------------------------------------- writing


def notify(
    db: Session,
    *,
    org_id: str,
    user_ids: Iterable[str],
    kind: str,
    title: str,
    body: str = "",
    property_id: str | None = None,
    channel: str = "in_app",
    related_type: str | None = None,
    related_id: str | None = None,
    sent_at: datetime | None = None,
) -> list[Notification]:
    """Queue one inbox row per user. Returns the rows added (not yet committed)."""
    when = sent_at or utcnow()
    rows: list[Notification] = []
    for user_id in dict.fromkeys(user_ids):  # de-duplicate, keep order
        row = Notification(
            org_id=org_id,
            user_id=user_id,
            property_id=property_id,
            kind=kind,
            channel=channel,
            title=title,
            body=body,
            related_type=related_type,
            related_id=related_id,
            sent_at=when,
        )
        db.add(row)
        rows.append(row)
    return rows


def notify_property(
    db: Session,
    *,
    org_id: str,
    property_id: str,
    kind: str,
    title: str,
    body: str = "",
    audience: str = "all",
    audience_id: str | None = None,
    related_type: str | None = None,
    related_id: str | None = None,
) -> list[Notification]:
    return notify(
        db,
        org_id=org_id,
        user_ids=resolve_audience(db, org_id, property_id, audience, audience_id),
        kind=kind,
        title=title,
        body=body,
        property_id=property_id,
        related_type=related_type,
        related_id=related_id,
    )


def already_sent(
    db: Session,
    *,
    user_id: str,
    kind: str,
    related_type: str | None = None,
    related_id: str | None = None,
    since: datetime | None = None,
) -> bool:
    """Idempotency probe — has this exact notification already gone out?"""
    stmt = select(Notification).where(
        Notification.user_id == user_id, Notification.kind == kind
    )
    if related_type:
        stmt = stmt.where(Notification.related_type == related_type)
    if related_id:
        stmt = stmt.where(Notification.related_id == related_id)
    if since:
        stmt = stmt.where(Notification.sent_at >= since)
    return db.scalar(stmt) is not None


# ------------------------------------------------------------------- reading


def inbox(
    db: Session, user_id: str, *, unread_only: bool = False, kind: str | None = None, limit: int = 100
) -> Sequence[Notification]:
    stmt = select(Notification).where(Notification.user_id == user_id)
    if unread_only:
        stmt = stmt.where(Notification.read_at.is_(None))
    if kind:
        stmt = stmt.where(Notification.kind == kind)
    return db.scalars(stmt.order_by(Notification.sent_at.desc()).limit(limit)).all()


def unread_count(db: Session, user_id: str) -> int:
    return len(
        db.scalars(
            select(Notification.id).where(
                Notification.user_id == user_id, Notification.read_at.is_(None)
            )
        ).all()
    )


def mark_read(db: Session, user_id: str, notification_id: str) -> Notification | None:
    row = db.get(Notification, notification_id)
    if row is None or row.user_id != user_id:
        return None
    if row.read_at is None:
        row.read_at = utcnow()
    return row


def mark_all_read(db: Session, user_id: str) -> int:
    rows = db.scalars(
        select(Notification).where(
            Notification.user_id == user_id, Notification.read_at.is_(None)
        )
    ).all()
    when = utcnow()
    for row in rows:
        row.read_at = when
    return len(rows)


# ---------------------------------------------------------------- notice fan-out


def publish_notice(db: Session, notice: Notice) -> list[Notification]:
    """Mirror a Notice into the inbox of everyone its audience resolves to."""
    rows = notify(
        db,
        org_id=notice.org_id,
        user_ids=resolve_audience(
            db, notice.org_id, notice.property_id, notice.audience, notice.audience_id
        ),
        kind="notice",
        title=notice.title,
        body=notice.body,
        property_id=notice.property_id,
        related_type="notice",
        related_id=notice.id,
    )
    return rows


def visible_notices(db: Session, org_id: str, property_id: str, tenant_id: str) -> list[Notice]:
    """Notices a resident of `property_id` should see, newest first."""
    rows = db.scalars(
        select(Notice).where(Notice.org_id == org_id, Notice.property_id == property_id)
    ).all()
    now = utcnow()
    room_ids = set(
        db.scalars(
            select(Bed.room_id)
            .join(Tenancy, Tenancy.bed_id == Bed.id)
            .where(
                Tenancy.tenant_id == tenant_id,
                Tenancy.status.in_(["active", "notice"]),
            )
        ).all()
    )
    live: list[Notice] = []
    for notice in rows:
        if notice.expires_at is not None and notice.expires_at <= now:
            continue
        if notice.audience == "tenant" and notice.audience_id != tenant_id:
            continue
        if notice.audience == "room" and notice.audience_id not in room_ids:
            continue
        live.append(notice)
    live.sort(key=lambda n: (n.pinned, n.published_at), reverse=True)
    return live


__all__ = [
    "active_tenancies",
    "already_sent",
    "inbox",
    "mark_all_read",
    "mark_read",
    "notify",
    "notify_property",
    "publish_notice",
    "resolve_audience",
    "tenant_ids_for_room",
    "unread_count",
    "visible_notices",
]
