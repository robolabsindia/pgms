from __future__ import annotations

import hashlib

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import forbidden
from app.db.base import utcnow
from app.models import (
    DEFAULT_PERMISSIONS,
    PERMISSIONS,
    Property,
    RefreshSession,
    StaffProfile,
    StaffPropertyAccess,
    User,
)

OWNER_ONLY = {"staff.manage", "settings.manage"}


def hash_token(token: str) -> str:
    """Store only a digest so a database leak cannot replay refresh tokens."""
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def staff_profile_for(db: Session, user: User) -> StaffProfile | None:
    if user.role not in {"manager", "staff"}:
        return None
    return db.scalar(select(StaffProfile).where(StaffProfile.user_id == user.id))


def effective_permissions(db: Session, user: User) -> set[str]:
    """Owner holds everything; managers/staff get their grants or their role default."""
    if user.role == "owner":
        return set(PERMISSIONS)
    if user.role == "tenant":
        return set()

    profile = staff_profile_for(db, user)
    if profile is None:
        return set(DEFAULT_PERMISSIONS.get(user.role, ()))
    if profile.permissions:
        return {token for token in profile.permissions if token in PERMISSIONS}
    return set(DEFAULT_PERMISSIONS.get(user.role, ()))


def allowed_properties(db: Session, user: User) -> set[str] | None:
    """`None` means "every property in the org" (owner, or a member marked all_properties)."""
    if user.role == "owner":
        return None

    profile = staff_profile_for(db, user)
    if profile is None:
        return None if user.role == "manager" else set()
    if profile.all_properties:
        return None

    granted = {profile.property_id}
    granted.update(
        db.scalars(
            select(StaffPropertyAccess.property_id).where(
                StaffPropertyAccess.staff_id == profile.id,
                StaffPropertyAccess.can_manage.is_(True),
            )
        ).all()
    )
    return granted


def can_access_property(db: Session, user: User, property_id: str) -> bool:
    allowed = allowed_properties(db, user)
    if allowed is None:
        return True
    return property_id in allowed


def check_property(db: Session, user: User, property_id: str) -> str:
    """Verify a property exists in the caller's org *and* is within their scope."""
    if not can_access_property(db, user, property_id):
        raise forbidden("You do not have access to this property")
    org_id = user.org_id
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise forbidden("You do not have access to this property")
    return property_id


def require_permission(db: Session, user: User, permission: str) -> None:
    if permission not in effective_permissions(db, user):
        raise forbidden(f"Requires permission: {permission}")


# ---------- refresh sessions ----------

def start_session(
    db: Session,
    user: User,
    refresh_token: str,
    *,
    ip: str | None = None,
    user_agent: str | None = None,
) -> RefreshSession:
    session = RefreshSession(
        org_id=user.org_id,
        user_id=user.id,
        token_hash=hash_token(refresh_token),
        ip=ip,
        user_agent=user_agent,
    )
    db.add(session)
    return session


def live_session(db: Session, refresh_token: str) -> RefreshSession | None:
    """Resolve a refresh token to its non-revoked session row, if any."""
    return db.scalar(
        select(RefreshSession).where(
            RefreshSession.token_hash == hash_token(refresh_token),
            RefreshSession.revoked_at.is_(None),
        )
    )


def rotate_session(db: Session, session: RefreshSession, refresh_token: str) -> None:
    """Swap a session onto a freshly minted refresh token."""
    session.token_hash = hash_token(refresh_token)
    session.last_seen_at = utcnow()


def revoke_session(db: Session, session: RefreshSession) -> None:
    session.revoked_at = utcnow()


def revoke_all(db: Session, user_id: str) -> int:
    rows = db.scalars(
        select(RefreshSession).where(
            RefreshSession.user_id == user_id,
            RefreshSession.revoked_at.is_(None),
        )
    ).all()
    now = utcnow()
    for row in rows:
        row.revoked_at = now
    return len(rows)
