from __future__ import annotations

from datetime import date

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import not_found
from app.models import (
    Bed,
    DepositLedger,
    Invoice,
    Payment,
    Property,
    RentAgreement,
    RentRule,
    Room,
    Tenancy,
)
from app.schemas import (
    DepositEntryOut,
    DepositSummaryOut,
    RentAgreementOut,
    RentRuleOut,
)

# ---------------------------------------------------------------- rent resolution

def active_rule(
    db: Session, org_id: str, *, bed_id: str | None = None, room_id: str | None = None,
    property_id: str | None = None, on: date | None = None,
) -> RentRule | None:
    """The most specific rule in force, or None."""
    when = on or date.today()
    clauses = [RentRule.org_id == org_id, RentRule.is_active.is_(True)]
    clauses.append(RentRule.effective_from <= when)
    for rule in db.scalars(
        select(RentRule)
        .where(*clauses)
        .order_by(RentRule.effective_from.desc(), RentRule.created_at.desc())
    ).all():
        if rule.effective_to is not None and rule.effective_to < when:
            continue
        if rule.scope == "bed" and bed_id and rule.bed_id == bed_id:
            return rule
        if rule.scope == "room" and room_id and rule.room_id == room_id:
            return rule
        if (
            rule.scope == "property"
            and property_id
            and rule.property_id == property_id
            and rule.room_id is None
            and rule.bed_id is None
        ):
            return rule
    return None


def resolve_rent(
    db: Session, tenancy: Tenancy, on: date | None = None
) -> tuple[float, str, str | None]:
    """Return (amount, source, rent_rule_id).

    Precedence: RentAgreement -> bed RentRule -> room RentRule -> property RentRule
    -> Bed.rent_override -> Room.base_rent.
    """
    when = on or date.today()

    agreement = db.scalar(
        select(RentAgreement)
        .where(RentAgreement.tenancy_id == tenancy.id)
        .order_by(RentAgreement.effective_from.desc(), RentAgreement.created_at.desc())
    )
    if agreement and agreement.effective_from <= when:
        if agreement.effective_to is None or agreement.effective_to >= when:
            return float(agreement.rent_amount), "agreement", None

    bed = db.get(Bed, tenancy.bed_id)
    room = db.get(Room, bed.room_id) if bed else None
    rule = active_rule(
        db,
        tenancy.org_id,
        bed_id=bed.id if bed else None,
        room_id=room.id if room else None,
        property_id=tenancy.property_id,
        on=when,
    )
    if rule is not None:
        return float(rule.amount), f"rule:{rule.scope}", rule.id

    if bed is not None and bed.rent_override is not None:
        return float(bed.rent_override), "bed_override", None
    if room is not None:
        return float(room.base_rent), "room_base", None
    return float(tenancy.rent_amount), "tenancy", None


def due_day_for(db: Session, tenancy: Tenancy) -> int:
    """The tenancy's agreement due day, else the property default."""
    agreement = db.scalar(
        select(RentAgreement)
        .where(RentAgreement.tenancy_id == tenancy.id)
        .order_by(RentAgreement.effective_from.desc())
    )
    if agreement:
        return agreement.due_day
    prop = db.get(Property, tenancy.property_id)
    return prop.rent_due_day if prop else 5


# ---------------------------------------------------------------- serialisation

def rule_out(db: Session, rule: RentRule) -> RentRuleOut:
    out = RentRuleOut.model_validate(rule)
    if rule.room_id:
        room = db.get(Room, rule.room_id)
        out.room_number = room.number if room else None
    if rule.bed_id:
        bed = db.get(Bed, rule.bed_id)
        out.bed_label = bed.label if bed else None
    return out


def agreement_out(agreement: RentAgreement) -> RentAgreementOut:
    return RentAgreementOut.model_validate(agreement)


# ---------------------------------------------------------------- deposits

def _deposit_entries(db: Session, tenancy_id: str) -> list[DepositLedger]:
    return list(
        db.scalars(
            select(DepositLedger)
            .where(DepositLedger.tenancy_id == tenancy_id)
            .order_by(DepositLedger.occurred_on, DepositLedger.created_at)
        ).all()
    )


def deposit_summary(db: Session, tenancy: Tenancy) -> DepositSummaryOut:
    entries = _deposit_entries(db, tenancy.id)
    collected = sum(e.amount for e in entries if e.kind == "collected")
    refunded = sum(e.amount for e in entries if e.kind == "refunded")
    deducted = sum(e.amount for e in entries if e.kind == "deducted")
    return DepositSummaryOut(
        tenancy_id=tenancy.id,
        deposit_amount=float(tenancy.deposit_amount or 0.0),
        collected=round(collected, 2),
        refunded=round(refunded, 2),
        deducted=round(deducted, 2),
        balance=round(collected - refunded - deducted, 2),
        entries=[DepositEntryOut.model_validate(e) for e in entries],
    )


def add_deposit_entry(
    db: Session,
    tenancy: Tenancy,
    *,
    kind: str,
    amount: float,
    reason: str,
    occurred_on: date | None = None,
    created_by: str | None = None,
    payment_id: str | None = None,
) -> DepositLedger:
    entry = DepositLedger(
        org_id=tenancy.org_id,
        tenancy_id=tenancy.id,
        tenant_id=tenancy.tenant_id,
        kind=kind,
        amount=round(amount, 2),
        reason=reason,
        occurred_on=occurred_on or date.today(),
        created_by=created_by,
        payment_id=payment_id,
    )
    db.add(entry)
    return entry


# ---------------------------------------------------------------- receipts

def next_receipt_number(db: Session, org_id: str, when: date) -> str:
    """RCPT-YYYYMM-#### sequential per org and month."""
    prefix = f"RCPT-{when:%Y%m}-"
    used = db.scalars(
        select(Payment.receipt_number).where(
            Payment.org_id == org_id, Payment.receipt_number.like(f"{prefix}%")
        )
    ).all()
    highest = 0
    for value in used:
        tail = (value or "").rsplit("-", 1)[-1]
        if tail.isdigit():
            highest = max(highest, int(tail))
    return f"{prefix}{highest + 1:04d}"


def receipt_payload(db: Session, payment: Payment) -> dict:
    """Everything a printable receipt needs, without touching a PDF engine."""
    invoice = db.get(Invoice, payment.invoice_id)
    tenancy = db.get(Tenancy, invoice.tenancy_id) if invoice else None
    prop = db.get(Property, invoice.property_id) if invoice else None
    from app.models import User  # local import keeps the module import graph shallow

    tenant = db.get(User, payment.tenant_id)
    lines = []
    if invoice:
        lines = [
            {"kind": line.kind, "description": line.description, "amount": line.amount}
            for line in invoice.lines
        ]
    return {
        "payment_id": payment.id,
        "receipt_number": payment.receipt_number,
        "issued_to": tenant.full_name if tenant else "",
        "property_name": prop.name if prop else "",
        "invoice_period": invoice.period if invoice else "",
        "amount": float(payment.amount),
        "method": payment.method,
        "paid_at": payment.paid_at,
        "lines": lines,
        "tenancy_id": tenancy.id if tenancy else None,
    }


def ensure_receipt(db: Session, payment: Payment) -> Payment:
    """Stamp a receipt number on a payment that predates the feature."""
    if payment.receipt_number:
        return payment
    payment.receipt_number = next_receipt_number(db, payment.org_id, payment.paid_at.date())
    return payment


def tenancy_or_404(db: Session, org_id: str, tenancy_id: str) -> Tenancy:
    tenancy = db.get(Tenancy, tenancy_id)
    if tenancy is None or tenancy.org_id != org_id:
        raise not_found("Tenancy")
    return tenancy
