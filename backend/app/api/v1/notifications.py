from __future__ import annotations

from fastapi import APIRouter, Query
from sqlalchemy import select

from app.api.deps import AdminUser, CurrentUser, DbSession, scoped_org_id
from app.core.errors import not_found
from app.models import Notification, Property, User
from app.schemas import (
    MarkReadResult,
    NotificationCreate,
    NotificationOut,
    UnreadCountOut,
)
from app.services import notifications as notifications_service

router = APIRouter(tags=["notifications"])

MAX_LIMIT = 200


@router.get("/me/notifications", response_model=list[NotificationOut])
def my_notifications(
    db: DbSession,
    user: CurrentUser,
    unread: bool = False,
    kind: str | None = None,
    limit: int = Query(default=50, ge=1, le=MAX_LIMIT),
) -> list[NotificationOut]:
    rows = notifications_service.inbox(db, user.id, unread_only=unread, kind=kind, limit=limit)
    return [NotificationOut.model_validate(row) for row in rows]


@router.get("/me/notifications/unread-count", response_model=UnreadCountOut)
def my_unread_count(db: DbSession, user: CurrentUser) -> UnreadCountOut:
    return UnreadCountOut(unread=notifications_service.unread_count(db, user.id))


@router.post("/me/notifications/{notification_id}/read", response_model=NotificationOut)
def mark_notification_read(
    notification_id: str, db: DbSession, user: CurrentUser
) -> NotificationOut:
    row = notifications_service.mark_read(db, user.id, notification_id)
    if row is None:
        raise not_found("Notification")
    db.commit()
    db.refresh(row)
    return NotificationOut.model_validate(row)


@router.post("/me/notifications/read-all", response_model=MarkReadResult)
def mark_all_notifications_read(db: DbSession, user: CurrentUser) -> MarkReadResult:
    marked = notifications_service.mark_all_read(db, user.id)
    db.commit()
    return MarkReadResult(marked=marked)


@router.delete("/me/notifications/{notification_id}", status_code=204)
def delete_notification(notification_id: str, db: DbSession, user: CurrentUser) -> None:
    row = db.get(Notification, notification_id)
    if row is None or row.user_id != user.id:
        raise not_found("Notification")
    db.delete(row)
    db.commit()


# ------------------------------------------------------------------ staff view


@router.get("/notifications", response_model=list[NotificationOut])
def list_notifications(
    db: DbSession,
    user: AdminUser,
    user_id: str | None = None,
    kind: str | None = None,
    limit: int = Query(default=100, ge=1, le=MAX_LIMIT),
) -> list[NotificationOut]:
    """Admin view of what has actually been delivered inside the org."""
    stmt = select(Notification).where(Notification.org_id == scoped_org_id(user))
    if user_id:
        stmt = stmt.where(Notification.user_id == user_id)
    if kind:
        stmt = stmt.where(Notification.kind == kind)
    rows = db.scalars(stmt.order_by(Notification.sent_at.desc()).limit(limit)).all()
    return [NotificationOut.model_validate(row) for row in rows]


@router.post("/notifications", response_model=list[NotificationOut], status_code=201)
def send_notifications(
    payload: NotificationCreate, db: DbSession, user: AdminUser
) -> list[NotificationOut]:
    org_id = scoped_org_id(user)

    if payload.property_id is not None:
        prop = db.get(Property, payload.property_id)
        if prop is None or prop.org_id != org_id:
            raise not_found("Property")

    targets: list[str] = []
    for user_id in payload.user_ids:
        target = db.get(User, user_id)
        if target is None or target.org_id != org_id:
            raise not_found("User")
        targets.append(user_id)

    rows = notifications_service.notify(
        db,
        org_id=org_id,
        user_ids=targets,
        kind=payload.kind,
        title=payload.title,
        body=payload.body,
        property_id=payload.property_id,
        related_type=payload.related_type,
        related_id=payload.related_id,
    )
    db.commit()
    for row in rows:
        db.refresh(row)
    return [NotificationOut.model_validate(row) for row in rows]


@router.delete("/notifications/{notification_id}", status_code=204)
def admin_delete_notification(
    notification_id: str, db: DbSession, user: AdminUser
) -> None:
    row = db.get(Notification, notification_id)
    if row is None or row.org_id != scoped_org_id(user):
        raise not_found("Notification")
    db.delete(row)
    db.commit()
