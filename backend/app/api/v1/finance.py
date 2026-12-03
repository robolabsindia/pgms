from __future__ import annotations


from fastapi import APIRouter, UploadFile
from sqlalchemy import select

from app.api.deps import AdminUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import AppError, not_found
from app.db.base import utcnow
from app.models import Asset, Expense, Property, UtilityReading
from app.schemas import (
    AssetCreate,
    AssetOut,
    ExpenseCreate,
    ExpenseOut,
    ExpenseSummaryOut,
    ExpenseUpdate,
    UtilityCreate,
    UtilityOut,
)
from app.services import documents as document_service
from app.services import finance as finance_service

router = APIRouter(tags=["finance"])

@router.get("/expenses", response_model=list[ExpenseOut])
def list_expenses(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    category: str | None = None,
    recurring: bool | None = None,
) -> list[ExpenseOut]:
    stmt = select(Expense).where(Expense.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Expense.property_id == property_id)
    if category:
        stmt = stmt.where(Expense.category == category)
    if recurring is not None:
        stmt = stmt.where(Expense.is_recurring == recurring)
    expenses = db.scalars(stmt.order_by(Expense.spent_on.desc(), Expense.created_at.desc())).all()
    return [ExpenseOut.model_validate(e) for e in expenses]

@router.get("/expenses/summary", response_model=ExpenseSummaryOut)
def expense_summary(
    db: DbSession,
    user: StaffUser,
    period: str,
    property_id: str | None = None,
) -> ExpenseSummaryOut:
    data = finance_service.summary(
        db, scoped_org_id(user), period=period, property_id=property_id
    )
    return ExpenseSummaryOut.model_validate(data)

@router.post("/expenses", response_model=ExpenseOut, status_code=201)
def create_expense(payload: ExpenseCreate, db: DbSession, user: AdminUser) -> ExpenseOut:
    org_id = scoped_org_id(user)
    finance_service.property_or_404(db, org_id, payload.property_id)
    if payload.is_recurring and payload.recurrence is None:
        raise AppError("A recurring expense needs a recurrence (monthly, weekly or yearly)")
    expense = Expense(org_id=org_id, created_by=user.id, **payload.model_dump())
    if payload.is_recurring and payload.spent_on is not None:
        expense.next_due_on = finance_service.next_due(payload.spent_on, payload.recurrence or "monthly")
    db.add(expense)
    db.commit()
    db.refresh(expense)
    return ExpenseOut.model_validate(expense)

@router.patch("/expenses/{expense_id}", response_model=ExpenseOut)
def update_expense(
    expense_id: str, payload: ExpenseUpdate, db: DbSession, user: AdminUser
) -> ExpenseOut:
    expense = finance_service.expense_or_404(db, scoped_org_id(user), expense_id)
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(expense, field, value)
    finance_service.sync_schedule(expense)
    db.commit()
    db.refresh(expense)
    return ExpenseOut.model_validate(expense)

@router.delete("/expenses/{expense_id}", status_code=204)
def delete_expense(expense_id: str, db: DbSession, user: AdminUser) -> None:
    expense = finance_service.expense_or_404(db, scoped_org_id(user), expense_id)
    db.delete(expense)
    db.commit()

@router.post("/expenses/{expense_id}/bill", response_model=ExpenseOut)
def upload_bill(
    expense_id: str,
    db: DbSession,
    user: AdminUser,
    file: UploadFile,
    kind: str = "expense_bill",
) -> ExpenseOut:
    expense = finance_service.expense_or_404(db, scoped_org_id(user), expense_id)
    doc = document_service.attach(
        db,
        org_id=expense.org_id,
        owner_type="expense",
        owner_id=expense.id,
        kind=kind,
        upload=file,
        uploaded_by=user.id,
    )
    finance_service.attach_bill(db, expense, doc)
    db.commit()
    db.refresh(expense)
    return ExpenseOut.model_validate(expense)

@router.post("/expenses/{expense_id}/mark-paid", response_model=ExpenseOut)
def mark_paid(expense_id: str, db: DbSession, user: AdminUser) -> ExpenseOut:
    expense = finance_service.expense_or_404(db, scoped_org_id(user), expense_id)
    expense.paid_at = utcnow()
    db.commit()
    db.refresh(expense)
    return ExpenseOut.model_validate(expense)

@router.post("/expenses/{expense_id}/roll-recurring", response_model=ExpenseOut, status_code=201)
def roll_recurring(expense_id: str, db: DbSession, user: AdminUser) -> ExpenseOut:
    """Clone a recurring expense into the next period and advance its schedule."""
    expense = finance_service.expense_or_404(db, scoped_org_id(user), expense_id)
    if not expense.is_recurring or not expense.recurrence:
        raise AppError("Only recurring expenses can be rolled forward")
    if expense.next_due_on is None:
        expense.next_due_on = finance_service.next_due(expense.spent_on, expense.recurrence)
    clone = Expense(
        org_id=expense.org_id,
        property_id=expense.property_id,
        category=expense.category,
        description=expense.description,
        amount=expense.amount,
        spent_on=expense.next_due_on,
        vendor=expense.vendor,
        payment_method=expense.payment_method,
        is_recurring=True,
        recurrence=expense.recurrence,
        next_due_on=finance_service.next_due(expense.next_due_on, expense.recurrence),
        created_by=user.id,
    )
    expense.next_due_on = clone.spent_on
    db.add(clone)
    db.commit()
    db.refresh(clone)
    return ExpenseOut.model_validate(clone)

@router.get("/utilities", response_model=list[UtilityOut])
def list_utilities(
    db: DbSession, user: StaffUser, property_id: str | None = None
) -> list[UtilityOut]:
    stmt = select(UtilityReading).where(UtilityReading.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(UtilityReading.property_id == property_id)
    readings = db.scalars(stmt.order_by(UtilityReading.reading_date.desc())).all()
    return [UtilityOut.model_validate(r) for r in readings]

@router.post("/utilities", response_model=UtilityOut, status_code=201)
def create_utility(payload: UtilityCreate, db: DbSession, user: AdminUser) -> UtilityOut:
    org_id = scoped_org_id(user)
    finance_service.property_or_404(db, org_id, payload.property_id)
    reading = UtilityReading(org_id=org_id, **payload.model_dump())
    db.add(reading)
    db.commit()
    db.refresh(reading)
    return UtilityOut.model_validate(reading)

@router.delete("/utilities/{reading_id}", status_code=204)
def delete_utility(reading_id: str, db: DbSession, user: AdminUser) -> None:
    reading = db.get(UtilityReading, reading_id)
    if reading is None or reading.org_id != scoped_org_id(user):
        raise not_found("Utility reading")
    db.delete(reading)
    db.commit()

@router.get("/assets", response_model=list[AssetOut])
def list_assets(db: DbSession, user: StaffUser, property_id: str | None = None) -> list[AssetOut]:
    stmt = select(Asset).where(Asset.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Asset.property_id == property_id)
    assets = db.scalars(stmt.order_by(Asset.name)).all()
    return [AssetOut.model_validate(a) for a in assets]

@router.post("/assets", response_model=AssetOut, status_code=201)
def create_asset(payload: AssetCreate, db: DbSession, user: AdminUser) -> AssetOut:
    org_id = scoped_org_id(user)
    finance_service.property_or_404(db, org_id, payload.property_id)
    asset = Asset(org_id=org_id, **payload.model_dump())
    db.add(asset)
    db.commit()
    db.refresh(asset)
    return AssetOut.model_validate(asset)

@router.delete("/assets/{asset_id}", status_code=204)
def delete_asset(asset_id: str, db: DbSession, user: AdminUser) -> None:
    asset = db.get(Asset, asset_id)
    if asset is None or asset.org_id != scoped_org_id(user):
        raise not_found("Asset")
    db.delete(asset)
    db.commit()
