from __future__ import annotations

from typing import Any

from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models import ActivityLog

settings = get_settings()

# Fields that must never be written to the audit trail.
REDACTED = {"password", "password_hash", "token", "access_token", "refresh_token", "token_hash"}

def _clean(payload: dict[str, Any] | None) -> dict[str, Any] | None:
    if payload is None:
        return None
    return {key: value for key, value in payload.items() if key not in REDACTED}

def record(
    db: Session,
    *,
    org_id: str | None,
    user_id: str | None,
    action: str,
    entity_type: str,
    entity_id: str | None = None,
    before: dict[str, Any] | None = None,
    after: dict[str, Any] | None = None,
    ip: str | None = None,
    user_agent: str | None = None,
) -> ActivityLog | None:
    """Append one audit row. Never raises: auditing must not break a request."""
    if not settings.audit_enabled:
        return None
    entry = ActivityLog(
        org_id=org_id,
        user_id=user_id,
        action=action,
        entity_type=entity_type,
        entity_id=entity_id,
        before=_clean(before),
        after=_clean(after),
        ip=ip,
        user_agent=user_agent,
    )
    db.add(entry)
    return entry
