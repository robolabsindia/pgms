from __future__ import annotations

from datetime import date

from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import AdminUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import conflict, not_found
from app.models import (
    Bed,
    DepositLedger,
    Invoice,
    Payment,
    PaymentReminder,
    Property,
    RentAgreement,
    RentRule,
    Room,
    Tenancy,
)
from app.schemas import (
    DepositEntryCreate,
    DepositEntryOut,
    DepositRefundRequest,
    DepositSummaryOut,
    PaymentReminderOut,
    ReceiptOut,
    ReminderRunResult,
    RemindRequest,
    RentAgreementOut,
    RentAgreementUpsert,
    RentRuleCreate,
    RentRuleOut,
    RentRuleUpdate,
    UpiQrOut,
)
from app.services import audit, rent as rent_service, reminders, upi

router = APIRouter(tags=["rent"])

def _property(db: DbSession, org_id: str, property_id: str) -> Property:
    prop = db.get(Property, property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    return prop

def _validate_scope(db: DbSession, org_id: str, property_id: str, payload: RentRuleCreate) -> None:
    if payload.scope == "room":
        if not payload.room_id:
            raise conflict("scope=room needs room_id")
        room = db.get(Room, payload.room_id)
        if room is None or room.property_id != property_id:
            raise not_found("Room")
    elif payload.scope == "bed":
        if not payload.bed_id:
            raise conflict("scope=bed needs bed_id")
        bed = db.get(Bed, payload.bed_id)
        if bed is None:
            raise not_found("Bed")
        room = db.get(Room, bed.room_id)
        if room is None or room.property_id != property_id:
            raise not_found("Bed")

# ---------------------------------------------------------------- rent rules

@router.get("/properties/{property_id}/rent-rules", response_model=list[RentRuleOut])
def list_rent_rules(
    property_id: str, db: DbSession, user: StaffUser, active_only: bool = False
) -> list[RentRuleOut]:
    org_id = scoped_org_id(user)
    _property(db, org_id, property_id)
    stmt = select(RentRule).where(
        RentRule.org_id == org_id, RentRule.property_id == property_id
    )
    if active_only:
        stmt = stmt.where(RentRule.is_active.is_(True))
    rows = db.scalars(
        stmt.order_by(RentRule.scope, RentRule.effective_from.desc())
    ).all()
    return [rent_service.rule_out(db, row) for row in rows]

@router.post("/properties/{property_id}/rent-rules", response_model=RentRuleOut, status_code=201)
def create_rent_rule(
    property_id: str, payload: RentRuleCreate, db: DbSession, user: AdminUser
) -> RentRuleOut:
    org_id = scoped_org_id(user)
    _property(db, org_id, property_id)
    _validate_scope(db, org_id, property_id, payload)

    rule = RentRule(
        org_id=org_id,
        property_id=property_id,
        scope=payload.scope,
        room_id=payload.room_id if payload.scope == "room" else None,
        bed_id=payload.bed_id if payload.scope == "bed" else None,
        amount=payload.amount,
        due_day=payload.due_day,
        effective_from=payload.effective_from,
        effective_to=payload.effective_to,
        notes=payload.notes,
    )
    db.add(rule)
    db.flush()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="rent_rule.create",
        entity_type="rent_rule",
        entity_id=rule.id,
        after={"scope": rule.scope, "amount": rule.amount},
    )
    db.commit()
    db.refresh(rule)
    return rent_service.rule_out(db, rule)

@router.patch("/rent-rules/{rule_id}", response_model=RentRuleOut)
def update_rent_rule(
    rule_id: str, payload: RentRuleUpdate, db: DbSession, user: AdminUser
) -> RentRuleOut:
    org_id = scoped_org_id(user)
    rule = db.get(RentRule, rule_id)
    if rule is None or rule.org_id != org_id:
        raise not_found("Rent rule")
    before = {"amount": rule.amount, "due_day": rule.due_day, "is_active": rule.is_active}
    data = payload.model_dump(exclude_unset=True)
    for key, value in data.items():
        setattr(rule, key, value)
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="rent_rule.update",
        entity_type="rent_rule",
        entity_id=rule.id,
        before=before,
        after=data,
    )
    db.commit()
    db.refresh(rule)
    return rent_service.rule_out(db, rule)

@router.delete("/rent-rules/{rule_id}", response_model=RentRuleOut)
def deactivate_rent_rule(rule_id: str, db: DbSession, user: AdminUser) -> RentRuleOut:
    org_id = scoped_org_id(user)
    rule = db.get(RentRule, rule_id)
    if rule is None or rule.org_id != org_id:
        raise not_found("Rent rule")
    rule.deactivate()
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="rent_rule.deactivate",
        entity_type="rent_rule",
        entity_id=rule.id,
    )
    db.commit()
    db.refresh(rule)
    return rent_service.rule_out(db, rule)

# ---------------------------------------------------------------- agreements

@router.get("/tenancies/{tenancy_id}/rent-agreement", response_model=RentAgreementOut | None)
def get_rent_agreement(
    tenancy_id: str, db: DbSession, user: StaffUser
) -> RentAgreementOut | None:
    org_id = scoped_org_id(user)
    tenancy = rent_service.tenancy_or_404(db, org_id, tenancy_id)
    agreement = db.scalar(
        select(RentAgreement)
        .where(RentAgreement.tenancy_id == tenancy.id)
        .order_by(RentAgreement.effective_from.desc())
    )
    return rent_service.agreement_out(agreement) if agreement else None

@router.put("/tenancies/{tenancy_id}/rent-agreement", response_model=RentAgreementOut)
def upsert_rent_agreement(
    tenancy_id: str, payload: RentAgreementUpsert, db: DbSession, user: AdminUser
) -> RentAgreementOut:
    org_id = scoped_org_id(user)
    tenancy = rent_service.tenancy_or_404(db, org_id, tenancy_id)
    if tenancy.status in ("ended", "cancelled"):
        raise conflict("Tenancy is closed")

    agreement = db.scalar(
        select(RentAgreement).where(RentAgreement.tenancy_id == tenancy.id)
    )
    if agreement is None:
        agreement = RentAgreement(org_id=org_id, tenancy_id=tenancy.id)
        db.add(agreement)
    agreement.rent_amount = payload.rent_amount
    agreement.due_day = payload.due_day
    agreement.escalation_percent = payload.escalation_percent
    agreement.effective_from = payload.effective_from
    agreement.effective_to = payload.effective_to
    agreement.document_id = payload.document_id
    agreement.notes = payload.notes

    tenancy.rent_amount = payload.rent_amount
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="rent_agreement.upsert",
        entity_type="tenancy",
        entity_id=tenancy.id,
        after={"rent_amount": payload.rent_amount, "due_day": payload.due_day},
    )
    db.commit()
    db.refresh(agreement)
    return rent_service.agreement_out(agreement)

# ---------------------------------------------------------------- deposits

@router.get("/tenancies/{tenancy_id}/deposit", response_model=DepositSummaryOut)
def get_deposit(tenancy_id: str, db: DbSession, user: StaffUser) -> DepositSummaryOut:
    org_id = scoped_org_id(user)
    tenancy = rent_service.tenancy_or_404(db, org_id, tenancy_id)
    return rent_service.deposit_summary(db, tenancy)

@router.post(
    "/tenancies/{tenancy_id}/deposit", response_model=DepositSummaryOut, status_code=201
)
def add_deposit_entry(
    tenancy_id: str, payload: DepositEntryCreate, db: DbSession, user: AdminUser
) -> DepositSummaryOut:
    org_id = scoped_org_id(user)
    tenancy = rent_service.tenancy_or_404(db, org_id, tenancy_id)
    if payload.kind in ("refunded", "deducted"):
        summary = rent_service.deposit_summary(db, tenancy)
        if payload.amount > summary.balance + 0.01:
            raise conflict("Amount exceeds the deposit balance")
    rent_service.add_deposit_entry(
        db,
        tenancy,
        kind=payload.kind,
        amount=payload.amount,
        reason=payload.reason,
        occurred_on=payload.occurred_on,
        created_by=user.id,
    )
    if payload.kind == "collected":
        tenancy.deposit_amount = float(tenancy.deposit_amount or 0.0) + payload.amount
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action=f"deposit.{payload.kind}",
        entity_type="tenancy",
        entity_id=tenancy.id,
        after={"amount": payload.amount, "reason": payload.reason},
    )
    db.commit()
    return rent_service.deposit_summary(db, tenancy)

@router.post("/tenancies/{tenancy_id}/deposit/refund", response_model=DepositSummaryOut)
def refund_deposit(
    tenancy_id: str, payload: DepositRefundRequest, db: DbSession, user: AdminUser
) -> DepositSummaryOut:
    org_id = scoped_org_id(user)
    tenancy = rent_service.tenancy_or_404(db, org_id, tenancy_id)
    summary = rent_service.deposit_summary(db, tenancy)
    amount = payload.amount if payload.amount is not None else summary.balance
    if amount <= 0:
        raise conflict("Nothing left to refund")
    if amount > summary.balance + 0.01:
        raise conflict("Refund exceeds the deposit balance")

    rent_service.add_deposit_entry(
        db,
        tenancy,
        kind="refunded",
        amount=amount,
        reason=payload.reason,
        occurred_on=payload.occurred_on,
        created_by=user.id,
    )
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="deposit.refund",
        entity_type="tenancy",
        entity_id=tenancy.id,
        after={"amount": amount},
    )
    db.commit()
    return rent_service.deposit_summary(db, tenancy)

@router.get("/deposits", response_model=list[DepositEntryOut])
def list_deposits(
    db: DbSession, user: StaffUser, property_id: str | None = None
) -> list[DepositEntryOut]:
    org_id = scoped_org_id(user)
    stmt = select(DepositLedger).where(DepositLedger.org_id == org_id)
    if property_id:
        tenancy_ids = select(Tenancy.id).where(
            Tenancy.org_id == org_id, Tenancy.property_id == property_id
        )
        stmt = stmt.where(DepositLedger.tenancy_id.in_(tenancy_ids))
    rows = db.scalars(stmt.order_by(DepositLedger.occurred_on.desc())).all()
    return [DepositEntryOut.model_validate(row) for row in rows]

# ---------------------------------------------------------------- UPI QR + receipts

@router.get("/invoices/{invoice_id}/upi-qr", response_model=UpiQrOut)
def invoice_upi_qr(invoice_id: str, db: DbSession, user: StaffUser) -> UpiQrOut:
    org_id = scoped_org_id(user)
    invoice = db.get(Invoice, invoice_id)
    if invoice is None or invoice.org_id != org_id:
        raise not_found("Invoice")
    if invoice.status in ("void", "paid"):
        raise conflict("Invoice is not payable")

    prop = db.get(Property, invoice.property_id)
    vpa, payee_name = upi.payee()
    outstanding = round((invoice.total or 0.0) - (invoice.amount_paid or 0.0), 2)
    note = f"{prop.name if prop else 'PG'} rent {invoice.period}"
    intent = upi.upi_intent(vpa, payee_name, outstanding, note)
    return UpiQrOut(
        invoice_id=invoice.id,
        payee_vpa=vpa,
        payee_name=payee_name,
        amount=outstanding,
        note=note,
        upi_intent=intent,
        qr_payload=intent,
        qr_svg=upi.qr_svg(intent),
        qr_png=upi.qr_png_data_uri(intent),
    )

@router.get("/payments/{payment_id}/receipt", response_model=ReceiptOut)
def payment_receipt(payment_id: str, db: DbSession, user: StaffUser) -> ReceiptOut:
    org_id = scoped_org_id(user)
    payment = db.get(Payment, payment_id)
    if payment is None or payment.org_id != org_id:
        raise not_found("Payment")
    rent_service.ensure_receipt(db, payment)
    db.commit()
    db.refresh(payment)
    return ReceiptOut(**rent_service.receipt_payload(db, payment))

# ---------------------------------------------------------------- reminders

@router.get("/reminders", response_model=list[PaymentReminderOut])
def list_reminders(
    db: DbSession, user: StaffUser, invoice_id: str | None = None
) -> list[PaymentReminderOut]:
    org_id = scoped_org_id(user)
    stmt = select(PaymentReminder).where(PaymentReminder.org_id == org_id)
    if invoice_id:
        stmt = stmt.where(PaymentReminder.invoice_id == invoice_id)
    rows = db.scalars(stmt.order_by(PaymentReminder.sent_at.desc())).all()
    return [PaymentReminderOut.model_validate(row) for row in rows]

@router.post("/invoices/{invoice_id}/remind", response_model=PaymentReminderOut)
def remind_invoice(
    invoice_id: str, payload: RemindRequest, db: DbSession, user: StaffUser
) -> PaymentReminderOut:
    org_id = scoped_org_id(user)
    invoice = db.get(Invoice, invoice_id)
    if invoice is None or invoice.org_id != org_id:
        raise not_found("Invoice")
    if invoice.status in ("paid", "void"):
        raise conflict("Invoice is settled")
    if reminders.already_reminded(db, invoice.id, date.today(), payload.channel):
        raise conflict("Already reminded today")

    reminder = reminders.send(
        db, invoice, channel=payload.channel, message=payload.message, sent_by=user.id
    )
    if reminder is None:  # pragma: no cover - guarded above
        raise conflict("Already reminded today")
    audit.record(
        db,
        org_id=org_id,
        user_id=user.id,
        action="reminder.send",
        entity_type="invoice",
        entity_id=invoice.id,
        after={"channel": payload.channel},
    )
    db.commit()
    db.refresh(reminder)
    return PaymentReminderOut.model_validate(reminder)

@router.post("/reminders/run", response_model=ReminderRunResult)
def run_reminders(
    db: DbSession, user: AdminUser, channel: str = "in_app"
) -> ReminderRunResult:
    org_id = scoped_org_id(user)
    sent, skipped = reminders.run(db, org_id, channel=channel)
    db.commit()
    recent = db.scalars(
        select(PaymentReminder)
        .where(PaymentReminder.org_id == org_id, PaymentReminder.sent_on == date.today())
        .order_by(PaymentReminder.sent_at.desc())
        .limit(50)
    ).all()
    return ReminderRunResult(
        sent=sent,
        skipped=skipped,
        reminders=[PaymentReminderOut.model_validate(row) for row in recent],
    )
