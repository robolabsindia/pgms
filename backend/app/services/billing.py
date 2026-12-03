from __future__ import annotations

import calendar
from datetime import date, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import AppError, conflict, not_found
from app.models import (
    Bed,
    Invoice,
    InvoiceLine,
    Payment,
    Property,
    Room,
    Tenancy,
    User,
    UtilityReading,
)
from app.schemas import InvoiceOut
from app.services import rent as rent_service


def period_bounds(period: str) -> tuple[date, date]:
    try:
        year, month = (int(part) for part in period.split("-"))
        first = date(year, month, 1)
    except (ValueError, TypeError) as exc:
        raise AppError("Period must be formatted YYYY-MM") from exc
    last = date(year, month, calendar.monthrange(year, month)[1])
    return first, last


def _invoice_out(db: Session, invoice: Invoice) -> InvoiceOut:
    out = InvoiceOut.model_validate(invoice)
    tenant = db.get(User, invoice.tenant_id)
    out.tenant_name = tenant.full_name if tenant else None
    tenancy = db.get(Tenancy, invoice.tenancy_id)
    if tenancy:
        bed = db.get(Bed, tenancy.bed_id)
        room = db.get(Room, bed.room_id) if bed else None
        out.room_number = room.number if room else None
    return out


def generate_invoices(
    db: Session, org_id: str, property_id: str, period: str, due_day: int | None = None
) -> tuple[int, int, list[InvoiceOut]]:
    property_ = db.get(Property, property_id)
    if property_ is None or property_.org_id != org_id:
        raise not_found("Property")

    first, last = period_bounds(period)

    tenancies = db.scalars(
        select(Tenancy).where(
            Tenancy.org_id == org_id,
            Tenancy.property_id == property_id,
            Tenancy.status.in_(["active", "notice"]),
            Tenancy.start_date <= last,
        )
    ).all()

    created: list[Invoice] = []
    skipped = 0
    for tenancy in tenancies:
        existing = db.scalar(
            select(Invoice).where(
                Invoice.tenancy_id == tenancy.id,
                Invoice.period == period,
                Invoice.status != "void",
            )
        )
        if existing:
            skipped += 1
            continue

        amount, source, rule_id = rent_service.resolve_rent(db, tenancy, on=first)
        # Explicit request wins, then the tenancy agreement, then the property default.
        chosen_due_day = due_day or rent_service.due_day_for(db, tenancy)
        due_date = date(first.year, first.month, min(chosen_due_day, 28))
        invoice = Invoice(
            org_id=org_id,
            property_id=property_id,
            tenancy_id=tenancy.id,
            tenant_id=tenancy.tenant_id,
            period=period,
            issue_date=first,
            due_date=due_date,
            status="issued",
            rent_rule_id=rule_id,
            notes=f"Rent source: {source}",
        )
        invoice.lines.append(
            InvoiceLine(kind="rent", description=f"Rent for {period}", amount=amount)
        )

        readings = db.scalars(
            select(UtilityReading).where(
                UtilityReading.org_id == org_id,
                UtilityReading.property_id == property_id,
                UtilityReading.billed.is_(False),
                UtilityReading.reading_date >= first,
                UtilityReading.reading_date <= last,
            )
        ).all()
        for reading in readings:
            if reading.room_id:
                bed = db.get(Bed, tenancy.bed_id)
                if bed is None or bed.room_id != reading.room_id:
                    continue
            amount = round(reading.units * reading.rate_per_unit, 2)
            if amount <= 0:
                continue
            invoice.lines.append(
                InvoiceLine(
                    kind="utility",
                    description=f"{reading.kind.title()} {reading.units:g} units",
                    amount=amount,
                )
            )
            reading.billed = True

        _recalculate(invoice)
        db.add(invoice)
        created.append(invoice)

    db.commit()
    for invoice in created:
        db.refresh(invoice)
    return len(created), skipped, [_invoice_out(db, inv) for inv in created]


def _recalculate(invoice: Invoice) -> None:
    subtotal = sum(
        line.amount or 0.0 for line in invoice.lines if line.kind not in {"fine", "discount"}
    )
    fines = sum(line.amount or 0.0 for line in invoice.lines if line.kind == "fine")
    discounts = sum(line.amount or 0.0 for line in invoice.lines if line.kind == "discount")
    invoice.subtotal = round(subtotal, 2)
    invoice.fine_total = round(fines, 2)
    invoice.discount_total = round(discounts, 2)
    invoice.total = round(subtotal + fines - discounts, 2)
    _sync_status(invoice)

def _sync_status(invoice: Invoice) -> None:
    if invoice.status == "void":
        return
    paid = invoice.amount_paid or 0.0
    total = invoice.total or 0.0
    if paid >= total - 0.01:
        invoice.status = "paid"
    elif paid > 0:
        invoice.status = "partial"
    elif invoice.due_date < date.today():
        invoice.status = "overdue"
    else:
        invoice.status = "issued"


def apply_fines(db: Session, org_id: str, property_id: str, as_of: date | None = None) -> int:
    property_ = db.get(Property, property_id)
    if property_ is None or property_.org_id != org_id:
        raise not_found("Property")
    today = as_of or date.today()

    invoices = db.scalars(
        select(Invoice).where(
            Invoice.org_id == org_id,
            Invoice.property_id == property_id,
            Invoice.status.in_(["issued", "partial", "overdue"]),
        )
    ).all()

    applied = 0
    for invoice in invoices:
        if invoice.due_date + timedelta(days=property_.fine_grace_days) >= today:
            continue
        if any(line.kind == "fine" for line in invoice.lines):
            continue
        amount = property_.late_fee_flat + invoice.subtotal * (property_.late_fee_percent / 100)
        if amount <= 0:
            continue
        invoice.lines.append(
            InvoiceLine(kind="fine", description="Late payment fee", amount=round(amount, 2))
        )
        _recalculate(invoice)
        applied += 1

    db.commit()
    return applied


def record_payment(
    db: Session,
    org_id: str,
    invoice_id: str,
    amount: float,
    method: str,
    reference: str,
    recorded_by: str | None,
) -> Payment:
    invoice = db.get(Invoice, invoice_id)
    if invoice is None or invoice.org_id != org_id:
        raise not_found("Invoice")
    if invoice.status == "void":
        raise conflict("Cannot pay a void invoice")
    if amount <= 0:
        raise AppError("Payment amount must be positive")
    paid = invoice.amount_paid or 0.0
    total = invoice.total or 0.0
    if paid + amount > total + 0.01:
        raise conflict("Payment exceeds the outstanding balance")

    payment = Payment(
        org_id=org_id,
        invoice_id=invoice.id,
        tenant_id=invoice.tenant_id,
        amount=round(amount, 2),
        method=method,
        reference=reference or f"MOCK-{invoice.id[:8].upper()}",
        recorded_by=recorded_by,
        paid_at=datetime.now(),
    )
    payment.receipt_number = rent_service.next_receipt_number(db, org_id, payment.paid_at.date())
    invoice.amount_paid = round(paid + amount, 2)
    _sync_status(invoice)
    db.add(payment)
    db.commit()
    db.refresh(payment)
    db.refresh(invoice)
    return payment


def refresh_overdue(db: Session, org_id: str) -> int:
    invoices = db.scalars(
        select(Invoice).where(Invoice.org_id == org_id, Invoice.status.in_(["issued", "partial"]))
    ).all()
    changed = 0
    for invoice in invoices:
        before = invoice.status
        _sync_status(invoice)
        if invoice.status != before:
            changed += 1
    db.commit()
    return changed


def invoice_out(db: Session, invoice: Invoice) -> InvoiceOut:
    return _invoice_out(db, invoice)
