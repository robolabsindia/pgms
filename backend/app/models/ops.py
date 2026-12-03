from __future__ import annotations

from datetime import date, datetime

from sqlalchemy import (
    JSON,
    Boolean,
    Date,
    DateTime,
    Float,
    ForeignKey,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, new_id, utcnow


class Ticket(Base):
    __tablename__ = "tickets"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    room_id: Mapped[str | None] = mapped_column(ForeignKey("rooms.id"), nullable=True)
    raised_by: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    assigned_to: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    title: Mapped[str] = mapped_column(String(160), default="")
    description: Mapped[str] = mapped_column(Text, default="")
    category: Mapped[str] = mapped_column(String(60), default="general")
    priority: Mapped[str] = mapped_column(String(16), default="normal")  # low | normal | high | urgent
    status: Mapped[str] = mapped_column(String(24), default="open")  # open | in_progress | resolved | closed
    photo_url: Mapped[str] = mapped_column(String(400), default="")
    cost: Mapped[float] = mapped_column(Float, default=0.0)
    resolution_notes: Mapped[str] = mapped_column(Text, default="")
    sla_due_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    resolved_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

    comments: Mapped[list[TicketComment]] = relationship(
        back_populates="ticket", cascade="all, delete-orphan", order_by="TicketComment.created_at"
    )


class MaintenanceActivity(Base):
    """One step in a ticket's working history: who did what, when, at what cost."""

    __tablename__ = "maintenance_activities"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    ticket_id: Mapped[str] = mapped_column(ForeignKey("tickets.id"), index=True)
    staff_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    action: Mapped[str] = mapped_column(String(40), default="note")
    notes: Mapped[str] = mapped_column(Text, default="")
    cost: Mapped[float] = mapped_column(Float, default=0.0)
    occurred_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)

class TicketComment(Base):
    __tablename__ = "ticket_comments"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    ticket_id: Mapped[str] = mapped_column(ForeignKey("tickets.id"), index=True)
    author_id: Mapped[str] = mapped_column(ForeignKey("users.id"))
    body: Mapped[str] = mapped_column(Text, default="")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    ticket: Mapped[Ticket] = relationship(back_populates="comments")


NOTICE_AUDIENCES = ("all", "property", "room", "tenant")
NOTICE_KINDS = ("general", "rent", "maintenance", "rules", "event", "emergency")

class Notice(Base):
    """Property announcement. `audience` narrows who is expected to read it."""

    __tablename__ = "notices"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    title: Mapped[str] = mapped_column(String(160), default="")
    body: Mapped[str] = mapped_column(Text, default="")
    pinned: Mapped[bool] = mapped_column(Boolean, default=False)
    # all -> every resident of the property
    # property -> same as all, kept for symmetry with Notification targeting
    # room -> residents whose active tenancy sits in `audience_id` (a room id)
    # tenant -> the single resident `audience_id` (a user id)
    audience: Mapped[str] = mapped_column(String(16), default="all")
    audience_id: Mapped[str | None] = mapped_column(String(32), nullable=True)
    kind: Mapped[str] = mapped_column(String(24), default="general", index=True)
    publish_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    expires_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    published_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)

    @property
    def is_live(self) -> bool:
        return self.publish_at is None or self.publish_at <= utcnow()


class StaffProfile(Base):
    __tablename__ = "staff_profiles"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    designation: Mapped[str] = mapped_column(String(80), default="")
    salary: Mapped[float] = mapped_column(Float, default=0.0)
    joined_on: Mapped[date] = mapped_column(Date)
    # Working role label: resident-manager, warden, cook, housekeeping, security.
    role: Mapped[str] = mapped_column(String(32), default="warden")
    responsibilities: Mapped[str] = mapped_column(Text, default="")
    # Capability tokens from app.models.access.PERMISSIONS. Empty means "role default".
    permissions: Mapped[list[str]] = mapped_column(JSON, default=list)
    # Extra properties this member may operate on, on top of property_id.
    all_properties: Mapped[bool] = mapped_column(Boolean, default=False)
    is_active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    deactivated_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)


class StaffAttendance(Base):
    __tablename__ = "staff_attendance"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    staff_id: Mapped[str] = mapped_column(ForeignKey("staff_profiles.id"), index=True)
    day: Mapped[date] = mapped_column(Date, index=True)
    status: Mapped[str] = mapped_column(String(16), default="present")  # present | absent | leave
    note: Mapped[str] = mapped_column(String(200), default="")


class MealPlan(Base):
    __tablename__ = "meal_plans"
    __table_args__ = (
        UniqueConstraint("property_id", "served_on", "meal_type", name="uq_meal_plan_slot"),
    )

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    served_on: Mapped[date] = mapped_column(Date, index=True)
    meal_type: Mapped[str] = mapped_column(String(16), default="lunch")  # breakfast | lunch | dinner
    title: Mapped[str] = mapped_column(String(160), default="")
    menu: Mapped[str] = mapped_column(Text, default="")
    notes: Mapped[str] = mapped_column(Text, default="")
    serves_at: Mapped[str] = mapped_column(String(5), default="")  # "HH:MM" wall clock
    rsvp_deadline: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    is_published: Mapped[bool] = mapped_column(Boolean, default=True)
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    responses: Mapped[list[MealResponse]] = relationship(
        back_populates="meal", cascade="all, delete-orphan"
    )


class MealResponse(Base):
    __tablename__ = "meal_responses"
    __table_args__ = (
        UniqueConstraint("meal_id", "tenant_id", name="uq_meal_response_tenant"),
    )

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    meal_id: Mapped[str] = mapped_column(ForeignKey("meal_plans.id"), index=True)
    tenant_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    status: Mapped[str] = mapped_column(String(16), default="joining")  # joining | skipping
    note: Mapped[str] = mapped_column(String(200), default="")
    updated_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    meal: Mapped[MealPlan] = relationship(back_populates="responses")

VISITOR_STATUSES = ("expected", "checked_in", "checked_out", "denied", "cancelled")

class Visitor(Base):
    """A guest visiting a resident: expected, on site, or gone."""

    __tablename__ = "visitors"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    tenant_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), index=True, nullable=True)
    full_name: Mapped[str] = mapped_column(String(120), default="")
    phone: Mapped[str] = mapped_column(String(20), default="")
    relation: Mapped[str] = mapped_column(String(60), default="")
    purpose: Mapped[str] = mapped_column(String(160), default="")
    id_type: Mapped[str] = mapped_column(String(24), default="")
    id_number: Mapped[str] = mapped_column(String(48), default="")
    photo_url: Mapped[str] = mapped_column(String(400), default="")
    vehicle_no: Mapped[str] = mapped_column(String(24), default="")
    badge_no: Mapped[str] = mapped_column(String(24), default="")
    is_blacklisted: Mapped[bool] = mapped_column(Boolean, default=False)
    status: Mapped[str] = mapped_column(String(16), default="checked_in", index=True)
    expected_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    checked_in_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True, index=True)
    checked_out_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    notes: Mapped[str] = mapped_column(Text, default="")
    created_by: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)


class VisitorLog(Base):
    """Immutable trail of what happened to a visitor pass."""

    __tablename__ = "visitor_logs"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    visitor_id: Mapped[str] = mapped_column(ForeignKey("visitors.id"), index=True)
    action: Mapped[str] = mapped_column(String(24), default="note")
    note: Mapped[str] = mapped_column(String(240), default="")
    actor_id: Mapped[str | None] = mapped_column(ForeignKey("users.id"), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow, index=True)
