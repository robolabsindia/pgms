from __future__ import annotations

import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import bcrypt
import jwt

from app.core.config import get_settings

settings = get_settings()


def hash_password(password: str) -> str:
    return bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt()).decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))
    except ValueError:
        return False


def _encode(payload: dict[str, Any], expires: timedelta, token_type: str) -> str:
    now = datetime.now(timezone.utc)
    body = {**payload, "type": token_type, "iat": now, "exp": now + expires}
    return jwt.encode(body, settings.secret_key, algorithm=settings.algorithm)


def create_access_token(subject: str, role: str, org_id: str | None) -> str:
    return _encode(
        {"sub": subject, "role": role, "org_id": org_id},
        timedelta(minutes=settings.access_token_minutes),
        "access",
    )


def create_refresh_token(subject: str) -> str:
    # `jti` keeps two tokens minted in the same second distinct, so each maps to
    # its own revocable session row.
    return _encode(
        {"sub": subject, "jti": uuid.uuid4().hex},
        timedelta(days=settings.refresh_token_days),
        "refresh",
    )


def decode_token(token: str, expected_type: str = "access") -> dict[str, Any]:
    payload = jwt.decode(token, settings.secret_key, algorithms=[settings.algorithm])
    if payload.get("type") != expected_type:
        raise jwt.InvalidTokenError("Unexpected token type")
    return payload
