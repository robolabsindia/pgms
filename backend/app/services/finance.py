from __future__ import annotations

import calendar
from datetime import date, timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.errors import not_found
from app.models import Document, Expense, Property, Ticket
from app.schemas import ExpenseSummaryRow

RECURRENCES = {"monthly", "weekly", "yearly"}


def next_due(anchor: date, recurrence: str) -> date:
    """Return the next occurrence strictly after ``anchor`` for a recurrence."""
    if recurrence == "weekly":
        return anchor + timedelta(days=7)
    if recurrence == "yearly":
        year = anchor.year + 1
        day = min(anchor.day, calendar.monthrange(year, anchor.month)[1])
        return date(year, anchor.month, day)
    month = anchor.month + 1
    year = anchor.year + (1 if month > 12 else 0)
    month = 1 if month > 12 else month
    day = min(anchor.day, calendar.monthrange(year, month)[1])
    return date(year, month, day)


def property_or_404(db: Session, org_id: str, property_id: str) -> Property:
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    return prop


def expense_or_404(db: Session, org_id: str, expense_id: str) -> Expense:
    expense = db.get(Expense, expense_id)
    if expense is None or expense.org_id != org_id:
        raise not_found("Expense")
    return expense


def sync_schedule(expense: Expense) -> None:
    """Keep ``next_due_on`` consistent with the recurring flag and first spent date."""
    if not expense.is_recurring or expense.recurrence not in RECURRENCES:
        expense.next_due_on = None
        return
    if expense.next_due_on is None or expense.next_due_on <= expense.spent_on:
        expense.next_due_on = next_due(expense.spent_on, expense.recurrence)


def month_bounds(period: str) -> tuple[date, date]:
    """``YYYY-MM`` → inclusive first/last day."""
    try:
        year, month = (int(part) for part in period.split("-"))
    except ValueError as exc:  # pragma: no cover - defensive
        raise not_found(f"Period '{period}'") from exc
    last = calendar.monthrange(year, month)[1]
    return date(year, month, 1), date(year, month, last)


def summary(
    db: Session,
    org_id: str,
    *,
    period: str,
    property_id: str | None = None,
) -> dict:
    date_from, date_to = month_bounds(period)
    stmt = select(Expense).where(
        Expense.org_id == org_id,
        Expense.spent_on >= date_from,
        Expense.spent_on <= date_to,
    )
    if property_id:
        stmt = stmt.where(Expense.property_id == property_id)
    rows = list(db.scalars(stmt))

    buckets: dict[str, ExpenseSummaryRow] = {}
    for row in rows:
        bucket = buckets.setdefault(row.category, ExpenseSummaryRow(category=row.category, total=0.0, count=0))
        bucket.total = round(bucket.total + row.amount, 2)
        bucket.count += 1

    total = round(sum(row.amount for row in rows), 2)
    paid = round(sum(row.amount for row in rows if row.paid_at is not None), 2)
    return {
        "period": period,
        "property_id": property_id,
        "total": total,
        "count": len(rows),
        "paid": paid,
        "unpaid": round(total - paid, 2),
        "rows": sorted(buckets.values(), key=lambda r: r.total, reverse=True),
    }


def attach_bill(db: Session, expense: Expense, document: Document) -> Expense:
    """Point an expense at its uploaded bill. Replaces and forgets any previous one."""
    expense.bill_id = document.id
    return expense


def maintenance_summary(
    db: Session,
    org_id: str,
    *,
    date_from: date,
    date_to: date,
    property_id: str | None = None,
) -> dict:
    stmt = select(Ticket).where(
        Ticket.org_id == org_id,
        Ticket.created_at >= date_from,
    )
    if property_id:
        stmt = stmt.where(Ticket.property_id == property_id)
    tickets = list(db.scalars(stmt))
    tickets = [t for t in tickets if (t.created_at.date() if t.created_at else date_from) <= date_to]

    by_category: dict[str, ExpenseSummaryRow] = {}
    for ticket in tickets:
        if ticket.cost <= 0:
            continue
        bucket = by_category.setdefault(
            ticket.category, ExpenseSummaryRow(category=ticket.category, total=0.0, count=0)
        )
        bucket.total = round(bucket.total + ticket.cost, 2)
        bucket.count += 1

    from app.models import MaintenanceActivity  # local import keeps the module graph shallow

    staff_stmt = (
        select(MaintenanceActivity.staff_id, func.sum(MaintenanceActivity.cost))
        .where(
            MaintenanceActivity.org_id == org_id,
            MaintenanceActivity.occurred_at >= date_from,
            MaintenanceActivity.occurred_at <= date_to,
        )
        .group_by(MaintenanceActivity.staff_id)
    )
    by_staff = [
        {"staff_id": staff_id, "cost": round(float(cost or 0), 2)}
        for staff_id, cost in db.execute(staff_stmt)
    ]

    return {
        "date_from": date_from,
        "date_to": date_to,
        "property_id": property_id,
        "open_tickets": sum(1 for t in tickets if t.status in {"open", "in_progress"}),
        "resolved_tickets": sum(1 for t in tickets if t.status in {"resolved", "closed"}),
        "total_cost": round(sum(t.cost for t in tickets), 2),
        "by_category": sorted(by_category.values(), key=lambda r: r.total, reverse=True),
        "by_staff": by_staff,
    }


def income_expense(
    db: Session,
    org_id: str,
    *,
    date_from: date,
    date_to: date,
    property_id: str | None = None,
) -> dict:
    from app.models import Invoice, Payment

    invoice_stmt = select(Invoice).where(
        Invoice.org_id == org_id,
        Invoice.issue_date >= date_from,
        Invoice.issue_date <= date_to,
    )
    if property_id:
        invoice_stmt = invoice_stmt.where(Invoice.property_id == property_id)
    invoices = list(db.scalars(invoice_stmt))

    expense_stmt = select(Expense).where(
        Expense.org_id == org_id,
        Expense.spent_on >= date_from,
        Expense.spent_on <= date_to,
    )
    if property_id:
        expense_stmt = expense_stmt.where(Expense.property_id == property_id)
    expenses = list(db.scalars(expense_stmt))

    # Recognise income by period invoiced, not by cash received, so the two sides
    # stay comparable against the same month.
    income_by_month: dict[str, float] = {}
    expense_by_month: dict[str, float] = {}
    for invoice in invoices:
        paid = db.scalar(
            select(func.coalesce(func.sum(Payment.amount), 0.0)).where(
                Payment.invoice_id == invoice.id
            )
        )
        income_by_month[invoice.period] = round(
            income_by_month.get(invoice.period, 0.0) + float(paid or 0.0), 2
        )
    for expense in expenses:
        key = expense.spent_on.strftime("%Y-%m")
        expense_by_month[key] = round(expense_by_month.get(key, 0.0) + expense.amount, 2)

    labels = sorted(set(income_by_month) | set(expense_by_month))
    buckets = [
        {
            "label": label,
            "income": income_by_month.get(label, 0.0),
            "expense": expense_by_month.get(label, 0.0),
            "net": round(income_by_month.get(label, 0.0) - expense_by_month.get(label, 0.0), 2),
        }
        for label in labels
    ]

    by_category: dict[str, ExpenseSummaryRow] = {}
    for expense in expenses:
        bucket = by_category.setdefault(
            expense.category, ExpenseSummaryRow(category=expense.category, total=0.0, count=0)
        )
        bucket.total = round(bucket.total + expense.amount, 2)
        bucket.count += 1

    income = round(sum(b["income"] for b in buckets), 2)
    total_expense = round(sum(b["expense"] for b in buckets), 2)
    return {
        "date_from": date_from,
        "date_to": date_to,
        "property_id": property_id,
        "income": income,
        "expense": total_expense,
        "net": round(income - total_expense, 2),
        "buckets": buckets,
        "expense_by_category": sorted(by_category.values(), key=lambda r: r.total, reverse=True),
    }
