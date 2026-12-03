from __future__ import annotations

from datetime import date, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.db.base import utc_day_window, utcnow
from app.models import Invoice, PaymentReminder, Property, Tenancy
from app.services import notifications as notifications_service

def _message(db: Session, invoice: Invoice) -> str:
    prop = db.get(Property, invoice.property_id)
    outstanding = round((invoice.total or 0.0) - (invoice.amount_paid or 0.0), 2)
    where = f" for {prop.name}" if prop else ""
    if invoice.status == "overdue":
        return (
            f"Rent{where} for {invoice.period} is overdue. "
            f"Outstanding ₹{outstanding:,.0f} was due on {invoice.due_date:%d %b %Y}."
        )
    return (
        f"Rent{where} for {invoice.period} is due on {invoice.due_date:%d %b %Y}. "
        f"Outstanding ₹{outstanding:,.0f}."
    )

def already_reminded(db: Session, invoice_id: str, on: date, channel: str) -> bool:
    found = db.scalar(
        select(PaymentReminder).where(
            PaymentReminder.invoice_id == invoice_id,
            PaymentReminder.sent_on == on,
            PaymentReminder.channel == channel,
        )
    )
    return found is not None

def send(
    db: Session,
    invoice: Invoice,
    *,
    channel: str = "in_app",
    message: str = "",
    on: date | None = None,
    sent_by: str | None = None,
) -> PaymentReminder | None:
    """Record one reminder. Returns None when today's reminder already exists."""
    when = on or date.today()
    if already_reminded(db, invoice.id, when, channel):
        return None
    reminder = PaymentReminder(
        org_id=invoice.org_id,
        invoice_id=invoice.id,
        tenant_id=invoice.tenant_id,
        channel=channel,
        status="sent",
        message=message or _message(db, invoice),
        sent_on=when,
        sent_by=sent_by,
    )
    db.add(reminder)
    invoice.reminder_count = (invoice.reminder_count or 0) + 1

    # Mirror the reminder into the resident's in-app inbox so the bell badge
    # reflects it without an extra round-trip.
    notifications_service.notify(
        db,
        org_id=invoice.org_id,
        user_ids=[invoice.tenant_id],
        kind="rent_overdue" if invoice.status == "overdue" else "rent_due",
        title=(
            f"Rent overdue · {invoice.period}"
            if invoice.status == "overdue"
            else f"Rent due · {invoice.period}"
        ),
        body=reminder.message,
        property_id=invoice.property_id,
        related_type="invoice",
        related_id=invoice.id,
        sent_at=utcnow(),
    )
    return reminder

def run(
    db: Session, org_id: str, *, channel: str = "in_app", lookahead_days: int | None = None
) -> tuple[int, int]:
    """Remind every unpaid invoice due within the lookahead window. Idempotent per day."""
    today = date.today()
    window = today + timedelta(days=lookahead_days if lookahead_days is not None else 7)

    invoices = db.scalars(
        select(Invoice).where(
            Invoice.org_id == org_id,
            Invoice.status.in_(["issued", "partial", "overdue"]),
        )
    ).all()

    sent = skipped = 0
    for invoice in invoices:
        if invoice.due_date > window:
            continue
        reminder = send(db, invoice, channel=channel, on=today)
        if reminder is None:
            skipped += 1
        else:
            sent += 1

    remind_move_outs(db, org_id)
    return sent, skipped


def remind_move_outs(db: Session, org_id: str, *, days: int = 30) -> int:
    """One nudge per tenant per day while a move-out date approaches."""
    day_start, _ = utc_day_window(date.today())
    count = 0
    for tenancy in upcoming_move_outs(db, org_id, days):
        if notifications_service.already_sent(
            db,
            user_id=tenancy.tenant_id,
            kind="move_out",
            related_type="tenancy",
            related_id=tenancy.id,
            since=day_start,
        ):
            continue
        prop = db.get(Property, tenancy.property_id)
        where = f" at {prop.name}" if prop else ""
        when = tenancy.expected_move_out_date
        notifications_service.notify(
            db,
            org_id=org_id,
            user_ids=[tenancy.tenant_id],
            kind="move_out",
            title="Upcoming move-out",
            body=(
                f"Your move-out{where} is scheduled for {when:%d %b %Y}."
                if when
                else f"Your move-out{where} is coming up."
            ),
            property_id=tenancy.property_id,
            related_type="tenancy",
            related_id=tenancy.id,
        )
        count += 1
    return count

def outstanding_for_tenants(db: Session, org_id: str) -> dict[str, float]:
    """Tenant id -> unpaid total, used by the dashboard and analytics."""
    rows = db.scalars(
        select(Invoice).where(
            Invoice.org_id == org_id,
            Invoice.status.in_(["issued", "partial", "overdue"]),
        )
    ).all()
    totals: dict[str, float] = {}
    for invoice in rows:
        outstanding = (invoice.total or 0.0) - (invoice.amount_paid or 0.0)
        if outstanding <= 0:
            continue
        totals[invoice.tenant_id] = round(totals.get(invoice.tenant_id, 0.0) + outstanding, 2)
    return totals

def upcoming_move_outs(db: Session, org_id: str, days: int = 30) -> list[Tenancy]:
    today = date.today()
    return list(
        db.scalars(
            select(Tenancy).where(
                Tenancy.org_id == org_id,
                Tenancy.status.in_(["active", "notice"]),
                Tenancy.expected_move_out_date.is_not(None),
                Tenancy.expected_move_out_date >= today,
                Tenancy.expected_move_out_date <= today + timedelta(days=days),
            )
        ).all()
    )

__all__ = [
    "already_reminded",
    "outstanding_for_tenants",
    "remind_move_outs",
    "run",
    "send",
    "upcoming_move_outs",
]
