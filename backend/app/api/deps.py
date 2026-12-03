from __future__ import annotations

from typing import Annotated

import jwt
from fastapi import Depends, Header
from sqlalchemy.orm import Session

from app.core.errors import AppError, forbidden
from app.core.security import decode_token
from app.db.session import get_db
from app.models import User

DbSession = Annotated[Session, Depends(get_db)]


def _bearer(authorization: str | None) -> str:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError("Missing bearer token", 401)
    return authorization.split(" ", 1)[1].strip()


def get_current_user(
    db: DbSession,
    authorization: Annotated[str | None, Header()] = None,
) -> User:
    token = _bearer(authorization)
    try:
        payload = decode_token(token, "access")
    except jwt.ExpiredSignatureError as exc:
        raise AppError("Token expired", 401) from exc
    except jwt.InvalidTokenError as exc:
        raise AppError("Invalid token", 401) from exc

    user = db.get(User, payload.get("sub", ""))
    if user is None or not user.is_active:
        raise AppError("User not found or inactive", 401)
    return user


CurrentUser = Annotated[User, Depends(get_current_user)]


def require_roles(*roles: str):
    def dependency(user: CurrentUser) -> User:
        if user.role not in roles:
            raise forbidden(f"Requires role: {', '.join(roles)}")
        return user

    return dependency


def require_staff(user: CurrentUser) -> User:
    if user.role not in {"owner", "manager", "staff"}:
        raise forbidden("Staff access required")
    return user


def require_admin(user: CurrentUser) -> User:
    if user.role not in {"owner", "manager"}:
        raise forbidden("Admin access required")
    return user


StaffUser = Annotated[User, Depends(require_staff)]
AdminUser = Annotated[User, Depends(require_admin)]


def scoped_org_id(user: User) -> str:
    if not user.org_id:
        raise forbidden("User is not attached to an organization")
    return user.org_id
