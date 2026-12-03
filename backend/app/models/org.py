from __future__ import annotations

from datetime import date, datetime
from typing import Any

from sqlalchemy import JSON, Boolean, Date, DateTime, Float, ForeignKey, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, new_id, utcnow
from app.models.common import SoftDeleteMixin, TimestampMixin

PROPERTY_TYPES = ("boys", "girls", "co_living")
PROPERTY_STATUSES = ("active", "inactive")
OCCUPANCY_TYPES = ("single", "double", "triple", "shared", "dormitory")
BED_STATUSES = ("vacant", "occupied", "reserved", "maintenance")

class Organization(Base):
    __tablename__ = "organizations"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

    properties: Mapped[list[Property]] = relationship(back_populates="organization")

class Property(TimestampMixin, Base):
    __tablename__ = "properties"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    name: Mapped[str] = mapped_column(String(160), nullable=False)
    property_type: Mapped[str] = mapped_column(String(24), default="co_living")
    status: Mapped[str] = mapped_column(String(24), default="active")

    address: Mapped[str] = mapped_column(Text, default="")
    city: Mapped[str] = mapped_column(String(80), default="")
    state: Mapped[str] = mapped_column(String(80), default="")
    pincode: Mapped[str] = mapped_column(String(16), default="")

    contact_name: Mapped[str] = mapped_column(String(120), default="")
    contact_phone: Mapped[str] = mapped_column(String(24), default="")
    contact_email: Mapped[str] = mapped_column(String(200), default="")
    description: Mapped[str] = mapped_column(Text, default="")

    amenities: Mapped[list[str]] = mapped_column(JSON, default=list)
    rules: Mapped[dict[str, Any]] = mapped_column(JSON, default=dict)

    fine_grace_days: Mapped[int] = mapped_column(Integer, default=5)
    late_fee_flat: Mapped[float] = mapped_column(Float, default=0.0)
    late_fee_percent: Mapped[float] = mapped_column(Float, default=0.0)

    rent_due_day: Mapped[int] = mapped_column(Integer, default=5)
    notice_period_days: Mapped[int] = mapped_column(Integer, default=30)
    move_out_policy: Mapped[str] = mapped_column(Text, default="")

    default_occupancy_type: Mapped[str] = mapped_column(String(24), default="shared")
    default_max_occupants: Mapped[int] = mapped_column(Integer, default=2)

    organization: Mapped[Organization] = relationship(back_populates="properties")
    rooms: Mapped[list[Room]] = relationship(back_populates="property", cascade="all, delete-orphan")
    buildings: Mapped[list[Building]] = relationship(
        back_populates="property", cascade="all, delete-orphan"
    )

class Building(SoftDeleteMixin, TimestampMixin, Base):
    __tablename__ = "buildings"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    name: Mapped[str] = mapped_column(String(120), nullable=False)
    code: Mapped[str] = mapped_column(String(32), nullable=False)
    floors: Mapped[int] = mapped_column(Integer, default=1)
    notes: Mapped[str] = mapped_column(Text, default="")

    property: Mapped[Property] = relationship(back_populates="buildings")
    rooms: Mapped[list[Room]] = relationship(back_populates="building")

class Room(SoftDeleteMixin, TimestampMixin, Base):
    __tablename__ = "rooms"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    building_id: Mapped[str | None] = mapped_column(
        ForeignKey("buildings.id"), index=True, nullable=True
    )
    number: Mapped[str] = mapped_column(String(32), nullable=False)
    code: Mapped[str] = mapped_column(String(48), default="")
    floor: Mapped[int] = mapped_column(Integer, default=0)
    room_type: Mapped[str] = mapped_column(String(24), default="shared")  # single | shared
    occupancy_type: Mapped[str] = mapped_column(String(24), default="shared")
    max_occupants: Mapped[int] = mapped_column(Integer, default=2)
    status: Mapped[str] = mapped_column(String(24), default="active")
    is_ac: Mapped[bool] = mapped_column(Boolean, default=False)
    base_rent: Mapped[float] = mapped_column(Float, default=0.0)

    property: Mapped[Property] = relationship(back_populates="rooms")
    building: Mapped[Building | None] = relationship(back_populates="rooms")
    beds: Mapped[list[Bed]] = relationship(back_populates="room", cascade="all, delete-orphan")

class Bed(SoftDeleteMixin, TimestampMixin, Base):
    __tablename__ = "beds"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    room_id: Mapped[str] = mapped_column(ForeignKey("rooms.id"), index=True)
    label: Mapped[str] = mapped_column(String(32), nullable=False)
    code: Mapped[str] = mapped_column(String(48), default="")
    rent_override: Mapped[float | None] = mapped_column(Float, nullable=True)
    # vacant | occupied | reserved | maintenance
    status: Mapped[str] = mapped_column(String(24), default="vacant")

    room: Mapped[Room] = relationship(back_populates="beds")

class User(Base):
    __tablename__ = "users"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str | None] = mapped_column(ForeignKey("organizations.id"), index=True, nullable=True)
    email: Mapped[str] = mapped_column(String(200), unique=True, index=True)
    phone: Mapped[str] = mapped_column(String(24), default="")
    full_name: Mapped[str] = mapped_column(String(160), default="")
    password_hash: Mapped[str] = mapped_column(String(200), default="")
    role: Mapped[str] = mapped_column(String(24), default="tenant")  # owner | manager | staff | tenant
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)

class TenantProfile(Base):
    __tablename__ = "tenant_profiles"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    user_id: Mapped[str] = mapped_column(ForeignKey("users.id"), unique=True, index=True)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    id_type: Mapped[str] = mapped_column(String(32), default="")
    id_number: Mapped[str] = mapped_column(String(64), default="")
    id_document_url: Mapped[str] = mapped_column(String(400), default="")
    photo_url: Mapped[str] = mapped_column(String(400), default="")
    permanent_address: Mapped[str] = mapped_column(Text, default="")
    occupation: Mapped[str] = mapped_column(String(120), default="")
    emergency_name: Mapped[str] = mapped_column(String(120), default="")
    emergency_phone: Mapped[str] = mapped_column(String(24), default="")
    emergency_relation: Mapped[str] = mapped_column(String(60), default="")
    kyc_verified: Mapped[bool] = mapped_column(Boolean, default=False)
    # active | inactive | moved_out
    status: Mapped[str] = mapped_column(String(24), default="active", index=True)
    moved_out_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)

class Tenancy(Base):
    __tablename__ = "tenancies"

    id: Mapped[str] = mapped_column(String(32), primary_key=True, default=new_id)
    org_id: Mapped[str] = mapped_column(ForeignKey("organizations.id"), index=True)
    property_id: Mapped[str] = mapped_column(ForeignKey("properties.id"), index=True)
    bed_id: Mapped[str] = mapped_column(ForeignKey("beds.id"), index=True)
    tenant_id: Mapped[str] = mapped_column(ForeignKey("users.id"), index=True)
    rent_amount: Mapped[float] = mapped_column(Float, default=0.0)
    deposit_amount: Mapped[float] = mapped_column(Float, default=0.0)
    start_date: Mapped[date] = mapped_column(Date)
    end_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    status: Mapped[str] = mapped_column(String(24), default="active")  # active | ended
    move_out_reason: Mapped[str] = mapped_column(String(200), default="")
    expected_move_out_date: Mapped[date | None] = mapped_column(Date, nullable=True)
    notice_given_on: Mapped[date | None] = mapped_column(Date, nullable=True)
    checked_in_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    checked_out_at: Mapped[datetime | None] = mapped_column(DateTime, nullable=True)
    exit_reason: Mapped[str] = mapped_column(String(120), default="")
    exit_notes: Mapped[str] = mapped_column(Text, default="")
    created_at: Mapped[datetime] = mapped_column(DateTime, default=utcnow)
