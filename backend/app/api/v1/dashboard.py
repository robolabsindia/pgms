from __future__ import annotations

from fastapi import APIRouter

from app.api.deps import DbSession, StaffUser, scoped_org_id
from app.schemas import DashboardOut
from app.services.analytics import build_dashboard

router = APIRouter(tags=["dashboard"])


@router.get("/dashboard", response_model=DashboardOut)
def dashboard(
    db: DbSession, user: StaffUser, property_id: str | None = None
) -> DashboardOut:
    return build_dashboard(db, scoped_org_id(user), property_id)
