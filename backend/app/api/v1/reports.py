
import calendar
from datetime import date

from fastapi import APIRouter

from app.api.deps import DbSession, StaffUser, scoped_org_id
from app.schemas import (
    IncomeExpenseOut,
    MaintenanceSummaryOut,
    OccupancyReportOut,
    PaymentsReportOut,
    TenantsReportOut,
)
from app.services import finance as finance_service
from app.services import reporting

router = APIRouter(prefix="/reports", tags=["reports"])

def _month_start(day: date) -> date:
    return date(day.year, day.month, 1)

def _month_end(day: date) -> date:
    return date(day.year, day.month, calendar.monthrange(day.year, day.month)[1])

@router.get("/income-expense", response_model=IncomeExpenseOut)
def income_expense(db: DbSession, user: StaffUser, date_from: date | None = None,
                   date_to: date | None = None, property_id: str | None = None) -> IncomeExpenseOut:
    # Defaults preserved from the pre-Phase-8 implementation (year-to-date).
    today = date.today()
    start = date_from or date(today.year, 1, 1)
    end = date_to or _month_end(today)
    data = finance_service.income_expense(
        db, scoped_org_id(user), date_from=start, date_to=end, property_id=property_id
    )
    return IncomeExpenseOut.model_validate(data)

@router.get("/maintenance", response_model=MaintenanceSummaryOut)
def maintenance(db: DbSession, user: StaffUser, date_from: date | None = None,
                date_to: date | None = None, property_id: str | None = None) -> MaintenanceSummaryOut:
    # Defaults preserved from the pre-Phase-8 implementation (current month).
    today = date.today()
    start = date_from or _month_start(today)
    end = date_to or _month_end(today)
    data = finance_service.maintenance_summary(
        db, scoped_org_id(user), date_from=start, date_to=end, property_id=property_id
    )
    return MaintenanceSummaryOut.model_validate(data)

@router.get("/occupancy", response_model=OccupancyReportOut)
def occupancy_report(db: DbSession, user: StaffUser, property_id: str | None = None) -> OccupancyReportOut:
    data = reporting.occupancy_report(db, scoped_org_id(user), property_id=property_id)
    return OccupancyReportOut.model_validate(data)

@router.get("/payments", response_model=PaymentsReportOut)
def payments_report(db: DbSession, user: StaffUser, period: str | None = None,
                    property_id: str | None = None) -> PaymentsReportOut:
    data = reporting.payments_report(
        db, scoped_org_id(user), property_id=property_id, period=period
    )
    return PaymentsReportOut.model_validate(data)

@router.get("/tenants", response_model=TenantsReportOut)
def tenants_report(db: DbSession, user: StaffUser, property_id: str | None = None) -> TenantsReportOut:
    data = reporting.tenants_report(db, scoped_org_id(user), property_id=property_id)
    return TenantsReportOut.model_validate(data)
