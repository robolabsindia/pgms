from __future__ import annotations

from datetime import date, datetime

from sqlalchemy import Date, DateTime, Float, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, new_id, utcnow
from app.models.common import SoftDeleteMixin, TimestampMixin

RENT_SCOPES = ("property", "room", "bed")
DEPOSIT_KINDS = ("collected", "refunded", "deducted")
REMINDER_CHANNELS = ("in_app", "sms", "email", "whatsapp")
REMINDER_STATUSES = ("queued", "sent", "failed")

class RentRule(SoftDeleteMixin, TimestampMixin, Base):
    """One layer of the rent precedence chain: property -> room -> bed."""

    __tablename__ = "rent_rules"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    scope: Mapped[str] = mapped_column(String(16), default="property", index=True)
    room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id"), nullable=True, index=True)
    bed_id: Mapped[str | None] = mapped_column(ForeignKey("beds.id"), nullable=True, index=True)
    amount: Mapped[float] = mapped_column(Float, default=0.0)
    due_day: Mapped[int] = mapped_column(Integer, default=5)
    effective_from: Mapped[date] = mapped_column(Date, index=True)
    effective_to: Mapped[date | None] = mapped_column(Date, nullable=True)
    notes: Mapped[str] = mapped_column(Text, default="")

class RentAgreement(TimestampMixin, Base):
    """A negotiated rent for one tenancy. Wins over every RentRule."""

    __tablename__ = "rent_agreements"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    tenancy_id: Mapped[str] = mapped_column(ForeignKey("tenancies.id"), index=True)
    rent_amount: Mapped[float] = mapped_column(Float, default=0.0)
    due_day: Mapped[int] = mapped_column(Integer, default=5)
    escalation_percent: Mapped[float] = mapped_column(Float, default=0.0)
    effective_from: Mapped[date] = mapped_column(Date)
    effective_to: Mapped[date | None] = mapped_column(Date, nullable=True)
    document_id: Mapped[str | None] = mapped_column(
        ForeignKey("documents.id"), nullable=True
    )
    notes: Mapped[str] = mapped_column(Text, default="")

class DepositLedger(Base):
    """Every rupee that moves in or out of a tenancy's security deposit."""

    __tablename__ = "deposit_ledger"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    tenancy_id: Mapped[str] = mapped_column(ForeignKey("tenancies.id"), index=True)
    tenant_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    kind: Mapped[str] = mapped_column(String(16), default="collected", index=True)
    amount: Mapped[float] = mapped_column(Float, default=0.0)
    reason: Mapped[str] = mapped_column(String(240), default="")
    occurred_on: Mapped[date] = mapped_column(Date, index=True)
    payment_id: Mapped[str | None] = mapped_column(
        ForeignKey("payments.id"), nullable=True
    )
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

class PaymentReminder(Base):
    """Idempotent reminder log: one row per (invoice, day, channel)."""

    __tablename__ = "payment_reminders"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    invoice_id: Mapped[str] = mapped_column(ForeignKey("invoices.id"), index=True)
    tenant_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    channel: Mapped[str] = mapped_column(String(16), default="in_app")
    status: Mapped[str] = mapped_column(String(16), default="sent")
    message: Mapped[str] = mapped_column(Text, default="")
    sent_on: Mapped[date] = mapped_column(Date, index=True)
    sent_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    sent_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
