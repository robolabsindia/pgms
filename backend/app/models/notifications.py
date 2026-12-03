from __future__ import annotations

from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, new_id, utcnow

# Every reason the system has to reach a resident or a staff member.
NOTIFICATION_KINDS = (
    "rent_due",
    "rent_overdue",
    "payment_received",
    "move_in",
    "move_out",
    "maintenance",
    "notice",
    "announcement",
    "admission",
    "visitor",
)

# in_app is the only channel today. The column exists so email/push can be added
# later without a schema change.
NOTIFICATION_CHANNELS = ("in_app", "email", "push")


class Notification(Base):
    """A single inbox entry for one user.

    Rows are written by ``app.services.notifications`` and read back through
    ``/me/notifications``. ``read_at`` doubles as the unread flag: ``None`` means
    unread, which is what the badge counts.
    """

    __tablename__ = "notifications"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    property_id: Mapped[str | None] = mapped_column(
        ForeignKey("properties.id"), index=True, nullable=True
    )
    kind: Mapped[str] = mapped_column(String(24), default="announcement", index=True)
    channel: Mapped[str] = mapped_column(String(16), default="in_app")
    title: Mapped[str] = mapped_column(String(160), default="")
    body: Mapped[str] = mapped_column(Text, default="")
    related_type: Mapped[str | None] = mapped_column(String(32), nullable=True)
    related_id: Mapped[str | None] = mapped_column(String(32), nullable=True)
    sent_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)
    read_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True, index=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    @property
    def is_read(self) -> bool:
        return self.read_at is not None


__all__ = ["NOTIFICATION_CHANNELS", "NOTIFICATION_KINDS", "Notification"]
