from __future__ import annotations

from datetime import date, timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import (
    Bed,
    Expense,
    Invoice,
    Property,
    Room,
    Tenancy,
    Ticket,
)
from app.schemas import DashboardExtrasOut, DashboardOut, KpiOut, TrendPoint
from app.services import reporting


def _month_key(d: date) -> str:
    return f"{d.year:04d}-{d.month:02d}"


def _shift_month(d: date, delta: int) -> date:
    month = d.month - 1 + delta
    year = d.year + month // 12
    month = month % 12 + 1
    return date(year, month, 1)


def build_dashboard(db: Session, org_id: str, property_id: str | None = None) -> DashboardOut:
    today = date.today()
    this_month = _month_key(today)

    property_filter = [Property.org_id == org_id]
    if property_id:
        property_filter.append(Property.id == property_id)
    property_ids = db.scalars(select(Property.id).where(*property_filter)).all()

    room_ids = db.scalars(select(Room.id).where(Room.property_id.in_(property_ids))).all() if property_ids else []
    beds = db.scalars(select(Bed).where(Bed.room_id.in_(room_ids))).all() if room_ids else []
    total_beds = len(beds)
    occupied = sum(1 for bed in beds if bed.status == "occupied")
    vacant = sum(1 for bed in beds if bed.status == "vacant")

    tenancy_filter = [Tenancy.org_id == org_id, Tenancy.status == "active"]
    if property_id:
        tenancy_filter.append(Tenancy.property_id == property_id)
    active_tenancies = db.scalars(select(Tenancy).where(*tenancy_filter)).all()

    invoice_filter = [Invoice.org_id == org_id, Invoice.status != "void"]
    if property_id:
        invoice_filter.append(Invoice.property_id == property_id)
    invoices = db.scalars(select(Invoice).where(*invoice_filter)).all()

    month_invoices = [inv for inv in invoices if inv.period == this_month]
    monthly_revenue = round(sum(inv.total for inv in month_invoices), 2)
    collected = round(sum(inv.amount_paid for inv in month_invoices), 2)
    outstanding = round(sum(inv.total - inv.amount_paid for inv in invoices if inv.status != "paid"), 2)

    expense_filter = [Expense.org_id == org_id]
    if property_id:
        expense_filter.append(Expense.property_id == property_id)
    expenses = db.scalars(select(Expense).where(*expense_filter)).all()
    monthly_expenses = round(
        sum(e.amount for e in expenses if _month_key(e.spent_on) == this_month), 2
    )

    ticket_filter = [Ticket.org_id == org_id, Ticket.status.in_(["open", "in_progress"])]
    if property_id:
        ticket_filter.append(Ticket.property_id == property_id)
    open_tickets = len(db.scalars(select(Ticket.id).where(*ticket_filter)).all())

    kpis = KpiOut(
        total_beds=total_beds,
        occupied_beds=occupied,
        vacant_beds=vacant,
        occupancy_rate=round(occupied / total_beds * 100, 1) if total_beds else 0.0,
        active_tenants=len(active_tenancies),
        monthly_revenue=monthly_revenue,
        collected_this_month=collected,
        outstanding_dues=outstanding,
        open_tickets=open_tickets,
        monthly_expenses=monthly_expenses,
        net_profit=round(collected - monthly_expenses, 2),
    )

    occupancy_trend: list[TrendPoint] = []
    revenue_trend: list[TrendPoint] = []
    for offset in range(5, -1, -1):
        month_start = _shift_month(today.replace(day=1), -offset)
        key = _month_key(month_start)
        month_end = _shift_month(month_start, 1) - timedelta(days=1)
        active_then = [
            t
            for t in active_tenancies
            if t.start_date <= month_end and (t.end_date is None or t.end_date >= month_start)
        ]
        occupancy_trend.append(
            TrendPoint(
                label=key,
                value=round(len(active_then) / total_beds * 100, 1) if total_beds else 0.0,
            )
        )
        revenue_trend.append(
            TrendPoint(label=key, value=round(sum(inv.total for inv in invoices if inv.period == key), 2))
        )

    forecast: list[TrendPoint] = []
    for offset in range(1, 4):
        key = _month_key(_shift_month(today.replace(day=1), offset))
        forecast.append(
            TrendPoint(label=key, value=round(sum(t.rent_amount for t in active_tenancies), 2))
        )

    buckets = {"0-15 days": 0.0, "16-30 days": 0.0, "31-60 days": 0.0, "60+ days": 0.0}
    for inv in invoices:
        due = inv.total - inv.amount_paid
        if due <= 0.01:
            continue
        age = (today - inv.due_date).days
        if age <= 15:
            buckets["0-15 days"] += due
        elif age <= 30:
            buckets["16-30 days"] += due
        elif age <= 60:
            buckets["31-60 days"] += due
        else:
            buckets["60+ days"] += due
    dues_aging = [TrendPoint(label=k, value=round(v, 2)) for k, v in buckets.items()]

    ended = db.scalars(
        select(Tenancy).where(Tenancy.org_id == org_id, Tenancy.status == "ended")
    ).all()
    reasons: dict[str, int] = {}
    for tenancy in ended:
        reason = (
            tenancy.move_out_reason or tenancy.exit_reason or "Not specified"
        ).strip() or "Not specified"
        reasons[reason] = reasons.get(reason, 0) + 1
    churn_reasons = [TrendPoint(label=k, value=float(v)) for k, v in sorted(reasons.items(), key=lambda kv: -kv[1])]

    breakdown = []
    for pid in property_ids:
        prop = db.get(Property, pid)
        prop_rooms = db.scalars(select(Room.id).where(Room.property_id == pid)).all()
        prop_beds = db.scalars(select(Bed).where(Bed.room_id.in_(prop_rooms))).all() if prop_rooms else []
        prop_occupied = sum(1 for bed in prop_beds if bed.status == "occupied")
        prop_revenue = sum(inv.total for inv in invoices if inv.property_id == pid and inv.period == this_month)
        breakdown.append(
            {
                "property_id": pid,
                "name": prop.name if prop else "",
                "beds": len(prop_beds),
                "occupied": prop_occupied,
                "occupancy_rate": round(prop_occupied / len(prop_beds) * 100, 1) if prop_beds else 0.0,
                "monthly_revenue": round(prop_revenue, 2),
            }
        )

    return DashboardOut(
        kpis=kpis,
        extras=DashboardExtrasOut(
            **reporting.dashboard_extras(db, org_id, property_id=property_id)
        ),
        occupancy_trend=occupancy_trend,
        revenue_trend=revenue_trend,
        revenue_forecast=forecast,
        dues_aging=dues_aging,
        churn_reasons=churn_reasons,
        property_breakdown=breakdown,
    )
