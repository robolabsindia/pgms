from __future__ import annotations

from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import AdminUser, CurrentUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import AppError, not_found
from app.models import Invoice, Payment
from app.schemas import (
    CheckoutRequest,
    CheckoutResult,
    GenerateInvoicesRequest,
    GenerateInvoicesResult,
    InvoiceOut,
    PaymentCreate,
    PaymentOut,
)
from app.services import billing
from app.services.payments import gateway

router = APIRouter(tags=["billing"])


@router.get("/invoices", response_model=list[InvoiceOut])
def list_invoices(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    status: str | None = None,
    period: str | None = None,
    tenant_id: str | None = None,
) -> list[InvoiceOut]:
    stmt = select(Invoice).where(Invoice.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Invoice.property_id == property_id)
    if status:
        stmt = stmt.where(Invoice.status == status)
    if period:
        stmt = stmt.where(Invoice.period == period)
    if tenant_id:
        stmt = stmt.where(Invoice.tenant_id == tenant_id)
    invoices = db.scalars(stmt.order_by(Invoice.period.desc(), Invoice.created_at.desc())).all()
    return [billing.invoice_out(db, inv) for inv in invoices]


@router.get("/invoices/{invoice_id}", response_model=InvoiceOut)
def get_invoice(invoice_id: str, db: DbSession, user: StaffUser) -> InvoiceOut:
    invoice = db.get(Invoice, invoice_id)
    if invoice is None or invoice.org_id != scoped_org_id(user):
        raise not_found("Invoice")
    return billing.invoice_out(db, invoice)


@router.post("/properties/{property_id}/invoices/generate", response_model=GenerateInvoicesResult)
def generate(
    property_id: str, payload: GenerateInvoicesRequest, db: DbSession, user: AdminUser
) -> GenerateInvoicesResult:
    created, skipped, invoices = billing.generate_invoices(
        db, scoped_org_id(user), property_id, payload.period, payload.due_day
    )
    return GenerateInvoicesResult(created=created, skipped=skipped, invoices=invoices)


@router.post("/properties/{property_id}/invoices/apply-fines")
def apply_fines(property_id: str, db: DbSession, user: AdminUser) -> dict:
    applied = billing.apply_fines(db, scoped_org_id(user), property_id)
    return {"applied": applied}


@router.post("/invoices/{invoice_id}/void", response_model=InvoiceOut)
def void_invoice(invoice_id: str, db: DbSession, user: AdminUser) -> InvoiceOut:
    invoice = db.get(Invoice, invoice_id)
    if invoice is None or invoice.org_id != scoped_org_id(user):
        raise not_found("Invoice")
    if invoice.amount_paid > 0:
        raise AppError("Cannot void an invoice that has payments")
    invoice.status = "void"
    db.commit()
    db.refresh(invoice)
    return billing.invoice_out(db, invoice)


@router.post("/payments", response_model=PaymentOut, status_code=201)
def record_payment(payload: PaymentCreate, db: DbSession, user: StaffUser) -> PaymentOut:
    payment = billing.record_payment(
        db,
        scoped_org_id(user),
        payload.invoice_id,
        payload.amount,
        payload.method,
        payload.reference,
        recorded_by=user.id,
    )
    return PaymentOut.model_validate(payment)


@router.get("/payments", response_model=list[PaymentOut])
def list_payments(
    db: DbSession, user: StaffUser, invoice_id: str | None = None
) -> list[PaymentOut]:
    stmt = select(Payment).where(Payment.org_id == scoped_org_id(user))
    if invoice_id:
        stmt = stmt.where(Payment.invoice_id == invoice_id)
    payments = db.scalars(stmt.order_by(Payment.paid_at.desc())).all()
    return [PaymentOut.model_validate(p) for p in payments]


@router.post("/payments/checkout", response_model=CheckoutResult)
def checkout(payload: CheckoutRequest, db: DbSession, user: CurrentUser) -> CheckoutResult:
    invoice = db.get(Invoice, payload.invoice_id)
    if invoice is None:
        raise not_found("Invoice")
    if user.role == "tenant" and invoice.tenant_id != user.id:
        raise not_found("Invoice")
    if user.role != "tenant" and invoice.org_id != scoped_org_id(user):
        raise not_found("Invoice")

    reference = gateway.charge(payload.amount, invoice.id)
    payment = billing.record_payment(
        db,
        invoice.org_id,
        invoice.id,
        payload.amount,
        payload.method,
        reference,
        recorded_by=user.id,
    )
    db.refresh(invoice)
    return CheckoutResult(
        payment=PaymentOut.model_validate(payment),
        invoice=billing.invoice_out(db, invoice),
        receipt_number=reference,
    )


@router.get("/me/invoices", response_model=list[InvoiceOut])
def my_invoices(db: DbSession, user: CurrentUser) -> list[InvoiceOut]:
    invoices = db.scalars(
        select(Invoice)
        .where(Invoice.tenant_id == user.id, Invoice.status != "void")
        .order_by(Invoice.period.desc())
    ).all()
    return [billing.invoice_out(db, inv) for inv in invoices]


@router.get("/me/payments", response_model=list[PaymentOut])
def my_payments(db: DbSession, user: CurrentUser) -> list[PaymentOut]:
    payments = db.scalars(
        select(Payment).where(Payment.tenant_id == user.id).order_by(Payment.paid_at.desc())
    ).all()
    return [PaymentOut.model_validate(p) for p in payments]
