from __future__ import annotations

import jwt
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.requests import Request
from starlette.responses import Response

from app.core.config import get_settings
from app.core.security import decode_token
from app.db.session import SessionLocal
from app.services import audit

settings = get_settings()

MUTATING = {"POST", "PUT", "PATCH", "DELETE"}
SKIP_PREFIXES = ("/uploads", "/health", "/docs", "/openapi.json", "/redoc")

class AuditMiddleware(BaseHTTPMiddleware):
    """Records one audit row per successful mutating request.

    Best-effort: any failure here is swallowed so auditing can never break a request.
    """

    async def dispatch(self, request: Request, call_next: RequestResponseEndpoint) -> Response:
        response = await call_next(request)
        if not settings.audit_enabled:
            return response
        if request.method not in MUTATING or response.status_code >= 400:
            return response
        if request.url.path.startswith(SKIP_PREFIXES):
            return response

        try:
            self._record(request)
        except Exception:  # noqa: BLE001 - auditing must never surface to the caller
            pass
        return response

    def _record(self, request: Request) -> None:
        payload: dict = {}
        header = request.headers.get("authorization", "")
        if header.lower().startswith("bearer "):
            try:
                payload = decode_token(header.split(" ", 1)[1].strip(), "access")
            except jwt.InvalidTokenError:
                payload = {}

        path = request.url.path
        segments = [part for part in path.split("/") if part]
        entity_type = segments[2] if len(segments) > 2 else "unknown"

        # Prefer a real path parameter over the raw URL segment: the segment for
        # `PATCH /staff/{staff_id}` is the id, but `/{property_id}/invoices/...`
        # would otherwise record the property id as the entity id.
        entity_id = next(
            (str(value) for key, value in request.path_params.items() if key.endswith("_id")),
            None,
        )
        if entity_id is None and len(segments) > 3:
            entity_id = segments[3]

        with SessionLocal() as db:
            audit.record(
                db,
                org_id=payload.get("org_id"),
                user_id=payload.get("sub"),
                action=request.method.lower(),
                entity_type=entity_type,
                entity_id=entity_id,
                ip=request.client.host if request.client else None,
                user_agent=request.headers.get("user-agent"),
            )
            db.commit()
