from __future__ import annotations

from fastapi import APIRouter

from app.api.v1 import (
    admissions,
    auth,
    billing,
    dashboard,
    documents,
    finance,
    notifications,
    operations,
    properties,
    rent,
    reports,
    staff,
    tenants,
    visitors,
)

api_router = APIRouter()
api_router.include_router(auth.router)
api_router.include_router(properties.router)
api_router.include_router(tenants.router)
api_router.include_router(visitors.router)
api_router.include_router(admissions.router)
api_router.include_router(billing.router)
api_router.include_router(rent.router)
api_router.include_router(finance.router)
api_router.include_router(notifications.router)
api_router.include_router(staff.router)
api_router.include_router(operations.router)
api_router.include_router(dashboard.router)
api_router.include_router(documents.router)
api_router.include_router(reports.router)
