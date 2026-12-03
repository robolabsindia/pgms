from __future__ import annotations

from datetime import datetime

from sqlalchemy import Boolean, DateTime
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import utcnow

class TimestampMixin:
    """Created/updated bookkeeping shared by every mutable record."""

    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, onupdate=utcnow)

class SoftDeleteMixin:
    """Deactivate instead of deleting so history and reports stay intact."""

    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    deactivated_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

    def deactivate(self, when: datetime | None = None) -> None:
        self.is_active = False
        self.deactivated_at = when or utcnow()

    def reactivate(self) -> None:
        self.is_active = True
        self.deactivated_at = None
