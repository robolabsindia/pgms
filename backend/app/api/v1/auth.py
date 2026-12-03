from __future__ import annotations

import jwt
from fastapi import APIRouter, Request
from sqlalchemy import select

from app.api.deps import CurrentUser, DbSession, scoped_org_id
from app.core.errors import AppError, conflict, not_found
from app.core.security import (
    create_access_token,
    create_refresh_token,
    decode_token,
    hash_password,
    verify_password,
)
from app.models import Organization, User
from app.schemas import (
    AuthResponse,
    LoginRequest,
    RefreshRequest,
    RegisterRequest,
    TokenPair,
    UserOut,
)
from app.services import access

router = APIRouter(prefix="/auth", tags=["auth"])


def _client(request: Request) -> tuple[str | None, str | None]:
    ip = request.client.host if request.client else None
    return ip, request.headers.get("user-agent")


def _issue(db, user: User, request: Request) -> TokenPair:
    """Mint a token pair and record the refresh half so it can be revoked later."""
    tokens = TokenPair(
        access_token=create_access_token(user.id, user.role, user.org_id),
        refresh_token=create_refresh_token(user.id),
    )
    ip, agent = _client(request)
    access.start_session(db, user, tokens.refresh_token, ip=ip, user_agent=agent)
    return tokens


@router.post("/register", response_model=AuthResponse, status_code=201)
def register(payload: RegisterRequest, db: DbSession, request: Request) -> AuthResponse:
    existing = db.scalar(select(User).where(User.email == payload.email.lower()))
    if existing:
        raise conflict("An account with this email already exists")

    org = Organization(name=payload.org_name)
    db.add(org)
    db.flush()

    user = User(
        org_id=org.id,
        email=payload.email.lower(),
        phone=payload.phone,
        full_name=payload.full_name,
        password_hash=hash_password(payload.password),
        role="owner",
    )
    db.add(user)
    db.flush()
    tokens = _issue(db, user, request)
    db.commit()
    db.refresh(user)
    return AuthResponse(user=UserOut.model_validate(user), tokens=tokens)


@router.post("/login", response_model=AuthResponse)
def login(payload: LoginRequest, db: DbSession, request: Request) -> AuthResponse:
    user = db.scalar(select(User).where(User.email == payload.email.lower()))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise AppError("Invalid email or password", 401)
    if not user.is_active:
        raise AppError("Account is disabled", 403)
    tokens = _issue(db, user, request)
    db.commit()
    db.refresh(user)
    return AuthResponse(user=UserOut.model_validate(user), tokens=tokens)


@router.post("/refresh", response_model=TokenPair)
def refresh(payload: RefreshRequest, db: DbSession, request: Request) -> TokenPair:
    try:
        claims = decode_token(payload.refresh_token, "refresh")
    except jwt.InvalidTokenError as exc:
        raise AppError("Invalid refresh token", 401) from exc

    session = access.live_session(db, payload.refresh_token)
    if session is None:
        raise AppError("Session has been revoked", 401)

    user = db.get(User, claims.get("sub", ""))
    if user is None or not user.is_active:
        raise AppError("User not found or inactive", 401)

    tokens = TokenPair(
        access_token=create_access_token(user.id, user.role, user.org_id),
        refresh_token=create_refresh_token(user.id),
    )
    access.rotate_session(db, session, tokens.refresh_token)
    db.commit()
    return tokens


@router.post("/logout", status_code=204)
def logout(payload: RefreshRequest, db: DbSession) -> None:
    """Revoke the current session. Unknown tokens are a no-op so logout is idempotent."""
    session = access.live_session(db, payload.refresh_token)
    if session is not None:
        access.revoke_session(db, session)
        db.commit()


@router.get("/sessions", response_model=list[dict])
def list_sessions(db: DbSession, user: CurrentUser) -> list[dict]:
    rows = db.scalars(
        select(access.RefreshSession)
        .where(access.RefreshSession.user_id == user.id)
        .order_by(access.RefreshSession.created_at.desc())
    ).all()
    return [_session_out(row) for row in rows]


@router.delete("/sessions/{session_id}", status_code=204)
def revoke_one(session_id: str, db: DbSession, user: CurrentUser) -> None:
    session = db.get(access.RefreshSession, session_id)
    if session is None or session.user_id != user.id:
        raise not_found("Session")
    access.revoke_session(db, session)
    db.commit()


@router.delete("/sessions", status_code=204)
def revoke_all(db: DbSession, user: CurrentUser) -> None:
    access.revoke_all(db, user.id)
    db.commit()


@router.get("/permissions", response_model=dict)
def my_permissions(db: DbSession, user: CurrentUser) -> dict:
    """What the signed-in user may do, and which properties they can reach."""
    allowed = access.allowed_properties(db, user)
    return {
        "role": user.role,
        "permissions": sorted(access.effective_permissions(db, user)),
        "all_properties": allowed is None,
        "property_ids": [] if allowed is None else sorted(allowed),
    }


@router.get("/me", response_model=UserOut)
def me(user: CurrentUser) -> UserOut:
    return UserOut.model_validate(user)


def _session_out(row) -> dict:
    return {
        "id": row.id,
        "ip": row.ip,
        "user_agent": row.user_agent,
        "created_at": row.created_at,
        "last_seen_at": row.last_seen_at,
        "revoked_at": row.revoked_at,
        "is_active": row.is_active,
    }
