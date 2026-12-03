from __future__ import annotations

from datetime import date, datetime
from typing import Any

from sqlalchemy import JSON, Date, DateTime, Float, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, new_id, utcnow

ADMISSION_STATUSES = ("active", "completed", "cancelled")

TENANCY_EVENT_KINDS = (
    "admitted",
    "checked_in",
    "transferred",
    "notice_given",
    "checked_out",
    "rent_changed",
)

class Admission(Base):
    """Human-facing admission record created when a tenant takes a bed."""

    __tablename__ = "admissions"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    tenancy_id: Mapped[str] = mapped_column(ForeignKey("tenancies.id"), index=True)
    tenant_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    bed_id: Mapped[str] = mapped_column(ForeignKey("beds.id"), index=True)

    admission_number: Mapped[str] = mapped_column(String(32), default="")
    move_in_date: Mapped[date] = mapped_column(Date)
    rent_amount: Mapped[float] = mapped_column(Float, default=0.0)
    deposit_amount: Mapped[float] = mapped_column(Float, default=0.0)
    deposit_paid: Mapped[float] = mapped_column(Float, default=0.0)
    deposit_refunded: Mapped[float] = mapped_column(Float, default=0.0)
    actual_move_out_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    notes: Mapped[str] = mapped_column(Text, default="")
    # active | completed | cancelled
    status: Mapped[str] = mapped_column(String(24), default="active")
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

class TenancyTransfer(Base):
    """One room/bed move. Kept forever so occupancy history stays auditable."""

    __tablename__ = "tenancy_transfers"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    tenancy_id: Mapped[str] = mapped_column(ForeignKey("tenancies.id"), index=True)
    from_bed_id: Mapped[str | None] = mapped_column(
        ForeignKey("beds.id"), index=True, nullable=True
    )
    to_bed_id: Mapped[str] = mapped_column(ForeignKey("beds.id"), index=True)
    effective_date: Mapped[date] = mapped_column(Date)
    reason: Mapped[str] = mapped_column(String(200), default="")
    rent_before: Mapped[float] = mapped_column(Float, default=0.0)
    rent_after: Mapped[float] = mapped_column(Float, default=0.0)
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

class TenancyEvent(Base):
    """Append-only lifecycle timeline for one tenancy."""

    __tablename__ = "tenancy_events"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    tenancy_id: Mapped[str] = mapped_column(ForeignKey("tenancies.id"), index=True)
    kind: Mapped[str] = mapped_column(String(32), index=True)
    occurred_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)
    payload: Mapped[dict[str, Any]] = mapped_column(JSON, default=dict)
    actor_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
