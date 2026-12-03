from __future__ import annotations

from datetime import date, datetime

from sqlalchemy import Boolean, Date, DateTime, ForeignKey, JSON, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, new_id, utcnow

# Capability tokens a staff member can be granted. Owners implicitly hold all of them.
PERMISSIONS: tuple[str, ...] = (
    "tenants.manage",
    "properties.manage",
    "rent.manage",
    "expenses.manage",
    "maintenance.manage",
    "visitors.manage",
    "notices.manage",
    "staff.manage",
    "reports.view",
    "settings.manage",
)

DEFAULT_PERMISSIONS: dict[str, tuple[str, ...]] = {
    "manager": (
        "tenants.manage",
        "properties.manage",
        "rent.manage",
        "expenses.manage",
        "maintenance.manage",
        "visitors.manage",
        "notices.manage",
        "reports.view",
    ),
    "staff": ("maintenance.manage", "visitors.manage"),
    "tenant": (),
}

STAFF_ROLES: tuple[str, ...] = ("owner", "manager", "staff", "tenant")


class RefreshSession(Base):
    """One row per issued refresh token so a session can be listed and revoked."""

    __tablename__ = "refresh_sessions"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str | None] = mapped_column(
        ForeignKey("organizations.id"), index=True, nullable=True
    )
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    token_hash: Mapped[str] = mapped_column(String(64), unique=True, index=True)
    ip: Mapped[str | None] = mapped_column(String(64), nullable=True)
    user_agent: Mapped[str | None] = mapped_column(String(240), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)
    last_seen_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    revoked_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

    @property
    def is_active(self) -> bool:
        return self.revoked_at is None


class StaffPropertyAccess(Base):
    """Grants a staff member write access to one property beyond their home site."""

    __tablename__ = "staff_property_access"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    staff_id: Mapped[str] = mapped_column(ForeignKey("staff_profiles.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    can_manage: Mapped[bool] = mapped_column(Boolean, default=True)
    granted_on: Mapped[date] = mapped_column(Date, default=lambda: utcnow().date())
    note: Mapped[str] = mapped_column(Text, default="")
