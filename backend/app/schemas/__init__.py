from __future__ import annotations

from datetime import date, datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator


class ORMModel(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ---------- auth ----------
class RegisterRequest(BaseModel):
    org_name: str = Field(min_length=2, max_length=160)
    full_name: str = Field(min_length=2, max_length=160)
    email: EmailStr
    phone: str = ""
    password: str = Field(min_length=6, max_length=128)


class LoginRequest(BaseModel):
    email: EmailStr
    password: str


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class UserOut(ORMModel):
    id: str
    org_id: str | None
    email: str
    phone: str
    full_name: str
    role: str
    is_active: bool
    created_at: datetime


class AuthResponse(BaseModel):
    user: UserOut
    tokens: TokenPair


# ---------- property / building / room / bed ----------
PropertyType = Literal["boys", "girls", "co_living"]
PropertyStatus = Literal["active", "inactive"]
OccupancyType = Literal["single", "double", "triple", "shared", "dormitory"]
BedStatus = Literal["vacant", "occupied", "reserved", "maintenance"]

class PropertyCreate(BaseModel):
    name: str = Field(min_length=1, max_length=160)
    property_type: PropertyType = "co_living"
    status: PropertyStatus = "active"
    address: str = ""
    city: str = ""
    state: str = ""
    pincode: str = ""
    contact_name: str = ""
    contact_phone: str = ""
    contact_email: str = ""
    description: str = ""
    amenities: list[str] = []
    rules: dict[str, Any] = {}
    fine_grace_days: int = 5
    late_fee_flat: float = 0.0
    late_fee_percent: float = 0.0
    rent_due_day: int = Field(default=5, ge=1, le=28)
    notice_period_days: int = Field(default=30, ge=0)
    move_out_policy: str = ""
    default_occupancy_type: OccupancyType = "shared"
    default_max_occupants: int = Field(default=2, ge=1, le=20)

class PropertyUpdate(BaseModel):
    name: str | None = None
    property_type: PropertyType | None = None
    status: PropertyStatus | None = None
    address: str | None = None
    city: str | None = None
    state: str | None = None
    pincode: str | None = None
    contact_name: str | None = None
    contact_phone: str | None = None
    contact_email: str | None = None
    description: str | None = None
    amenities: list[str] | None = None
    rules: dict[str, Any] | None = None
    fine_grace_days: int | None = None
    late_fee_flat: float | None = None
    late_fee_percent: float | None = None
    rent_due_day: int | None = Field(default=None, ge=1, le=28)
    notice_period_days: int | None = Field(default=None, ge=0)
    move_out_policy: str | None = None
    default_occupancy_type: OccupancyType | None = None
    default_max_occupants: int | None = Field(default=None, ge=1, le=20)

class PropertyOut(ORMModel):
    id: str
    name: str
    property_type: str
    status: str
    address: str
    city: str
    state: str
    pincode: str
    contact_name: str
    contact_phone: str
    contact_email: str
    description: str
    amenities: list[str]
    rules: dict[str, Any]
    fine_grace_days: int
    late_fee_flat: float
    late_fee_percent: float
    rent_due_day: int
    notice_period_days: int
    move_out_policy: str
    default_occupancy_type: str
    default_max_occupants: int
    created_at: datetime
    updated_at: datetime

class BuildingCreate(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    code: str = Field(min_length=1, max_length=32)
    floors: int = Field(default=1, ge=1, le=100)
    notes: str = ""

class BuildingUpdate(BaseModel):
    name: str | None = None
    code: str | None = Field(default=None, min_length=1, max_length=32)
    floors: int | None = Field(default=None, ge=1, le=100)
    notes: str | None = None

class BuildingOut(ORMModel):
    id: str
    property_id: str
    name: str
    code: str
    floors: int
    notes: str
    is_active: bool
    created_at: datetime

class BedCreate(BaseModel):
    label: str = Field(min_length=1, max_length=32)
    code: str = ""
    rent_override: float | None = None
    status: BedStatus = "vacant"

class BedUpdate(BaseModel):
    label: str | None = None
    code: str | None = None
    rent_override: float | None = None
    status: BedStatus | None = None

class BedOut(ORMModel):
    id: str
    room_id: str
    label: str
    code: str
    rent_override: float | None
    status: str
    is_active: bool

class RoomCreate(BaseModel):
    number: str = Field(min_length=1, max_length=32)
    code: str = ""
    building_id: str | None = None
    floor: int = 0
    room_type: Literal["single", "shared"] = "shared"
    occupancy_type: OccupancyType = "shared"
    max_occupants: int | None = Field(default=None, ge=1, le=20)
    is_ac: bool = False
    base_rent: float = 0.0
    beds: list[BedCreate] = []

class RoomUpdate(BaseModel):
    number: str | None = None
    code: str | None = None
    building_id: str | None = None
    floor: int | None = None
    room_type: Literal["single", "shared"] | None = None
    occupancy_type: OccupancyType | None = None
    max_occupants: int | None = Field(default=None, ge=1, le=20)
    status: Literal["active", "inactive"] | None = None
    is_ac: bool | None = None
    base_rent: float | None = None

class RoomOut(ORMModel):
    id: str
    property_id: str
    building_id: str | None
    number: str
    code: str
    floor: int
    room_type: str
    occupancy_type: str
    max_occupants: int
    status: str
    is_ac: bool
    base_rent: float
    is_active: bool
    beds: list[BedOut] = []

class BedAvailabilityOut(BaseModel):
    total: int
    vacant: int
    occupied: int
    reserved: int
    maintenance: int

class RoomAvailabilityOut(BaseModel):
    room_id: str
    number: str
    code: str
    building_id: str | None
    beds: BedAvailabilityOut

class BuildingAvailabilityOut(BaseModel):
    building_id: str
    name: str
    code: str
    rooms: int
    beds: BedAvailabilityOut

class AvailabilityOut(BaseModel):
    property_id: str
    beds: BedAvailabilityOut
    rooms: list[RoomAvailabilityOut]
    buildings: list[BuildingAvailabilityOut]

# ---------- tenants ----------
class TenantCreate(BaseModel):
    full_name: str = Field(min_length=2, max_length=160)
    email: EmailStr
    phone: str = ""
    password: str = Field(default="tenant123", min_length=6, max_length=128)
    id_type: str = ""
    id_number: str = ""
    permanent_address: str = ""
    occupation: str = ""
    emergency_name: str = ""
    emergency_phone: str = ""
    emergency_relation: str = ""


class TenantUpdate(BaseModel):
    full_name: str | None = None
    phone: str | None = None
    id_type: str | None = None
    id_number: str | None = None
    permanent_address: str | None = None
    occupation: str | None = None
    emergency_name: str | None = None
    emergency_phone: str | None = None
    emergency_relation: str | None = None
    kyc_verified: bool | None = None
    is_active: bool | None = None


class TenantOut(ORMModel):
    id: str
    full_name: str
    email: str
    phone: str
    is_active: bool
    created_at: datetime
    id_type: str = ""
    id_number: str = ""
    id_document_url: str = ""
    photo_url: str = ""
    permanent_address: str = ""
    occupation: str = ""
    emergency_name: str = ""
    emergency_phone: str = ""
    emergency_relation: str = ""
    kyc_verified: bool = False
    status: str = "active"
    moved_out_at: datetime | None = None
    active_tenancy_id: str | None = None
    property_name: str | None = None
    room_number: str | None = None
    bed_label: str | None = None
    rent_amount: float | None = None


class TenancyCreate(BaseModel):
    tenant_id: str
    bed_id: str
    rent_amount: float | None = None
    deposit_amount: float = 0.0
    start_date: date
    end_date: date | None = None
    expected_move_out_date: date | None = None
    check_in_now: bool = False
    notes: str = ""

class TenancyEnd(BaseModel):
    end_date: date
    reason: str = ""

class TenancyOut(ORMModel):
    id: str
    property_id: str
    bed_id: str
    tenant_id: str
    rent_amount: float
    deposit_amount: float
    start_date: date
    end_date: date | None
    status: str
    move_out_reason: str
    expected_move_out_date: date | None = None
    notice_given_on: date | None = None
    checked_in_at: datetime | None = None
    checked_out_at: datetime | None = None
    exit_reason: str = ""
    exit_notes: str = ""
    tenant_name: str | None = None
    room_number: str | None = None
    bed_label: str | None = None

# ---------- admissions / lifecycle ----------
class AdmissionCreate(BaseModel):
    tenant_id: str
    bed_id: str
    move_in_date: date
    rent_amount: float | None = None
    deposit_amount: float = 0.0
    deposit_paid: float = 0.0
    expected_move_out_date: date | None = None
    notes: str = ""

class AdmissionOut(ORMModel):
    id: str
    tenancy_id: str
    tenant_id: str
    property_id: str
    bed_id: str
    admission_number: str
    move_in_date: date
    rent_amount: float
    deposit_amount: float
    deposit_paid: float
    deposit_refunded: float = 0.0
    actual_move_out_date: date | None = None
    notes: str
    status: str
    created_by: str | None
    created_at: datetime
    tenant_name: str | None = None
    room_number: str | None = None
    bed_label: str | None = None

class TransferCreate(BaseModel):
    to_bed_id: str
    effective_date: date
    reason: str = ""
    rent_amount: float | None = None

class TenancyTransferOut(ORMModel):
    id: str
    tenancy_id: str
    from_bed_id: str | None
    to_bed_id: str
    effective_date: date
    reason: str
    rent_before: float
    rent_after: float
    created_by: str | None
    created_at: datetime
    from_bed_label: str | None = None
    to_bed_label: str | None = None

class TenancyEventOut(ORMModel):
    id: str
    tenancy_id: str
    kind: str
    occurred_at: datetime
    payload: dict | None = None
    actor_id: str | None

class NoticeGive(BaseModel):
    expected_move_out_date: date
    notice_given_on: date | None = None
    reason: str = ""

class CheckOutRequest(BaseModel):
    checked_out_at: datetime | None = None
    end_date: date | None = None
    exit_reason: str = ""
    exit_notes: str = ""
    deposit_refund: float | None = None

class BankAccountOut(ORMModel):
    id: str
    property_id: str | None
    label: str
    bank_name: str
    account_name: str
    account_number: str
    ifsc: str
    upi_id: str
    is_default: bool

class AvailableBedOut(BaseModel):
    bed_id: str
    bed_code: str
    bed_label: str
    status: str
    room_id: str
    room_number: str
    room_code: str
    occupancy_type: str
    building_id: str | None = None
    building_name: str | None = None
    rent: float

# ---------- billing ----------
class InvoiceLineOut(ORMModel):
    id: str
    kind: str
    description: str
    amount: float


class PaymentOut(ORMModel):
    id: str
    invoice_id: str
    tenant_id: str
    amount: float
    method: str
    reference: str
    receipt_number: str
    status: str
    paid_at: datetime


class InvoiceOut(ORMModel):
    id: str
    property_id: str
    tenancy_id: str
    tenant_id: str
    period: str
    issue_date: date
    due_date: date
    subtotal: float
    fine_total: float
    discount_total: float
    total: float
    amount_paid: float
    status: str
    notes: str
    created_at: datetime
    lines: list[InvoiceLineOut] = []
    payments: list[PaymentOut] = []
    tenant_name: str | None = None
    room_number: str | None = None


class GenerateInvoicesRequest(BaseModel):
    period: str = Field(pattern=r"^\d{4}-\d{2}$")
    # None means "use the tenancy's agreement due day, else the property default".
    due_day: int | None = Field(default=None, ge=1, le=28)


class GenerateInvoicesResult(BaseModel):
    created: int
    skipped: int
    invoices: list[InvoiceOut]


class PaymentCreate(BaseModel):
    invoice_id: str
    amount: float = Field(gt=0)
    method: Literal["mock", "upi", "card", "bank", "cash"] = "mock"
    reference: str = ""


class CheckoutRequest(BaseModel):
    invoice_id: str
    amount: float = Field(gt=0)
    method: Literal["mock", "upi", "card", "bank"] = "mock"


class CheckoutResult(BaseModel):
    payment: PaymentOut
    invoice: InvoiceOut
    receipt_number: str


class ExpenseCreate(BaseModel):
    property_id: str
    category: str = "maintenance"
    description: str = ""
    amount: float = Field(gt=0)
    spent_on: date
    vendor: str = ""
    payment_method: Literal["cash", "upi", "bank", "card", "other"] = "cash"
    is_recurring: bool = False
    recurrence: Literal["monthly", "weekly", "yearly"] | None = None


class ExpenseUpdate(BaseModel):
    category: str | None = None
    description: str | None = None
    amount: float | None = Field(default=None, gt=0)
    spent_on: date | None = None
    vendor: str | None = None
    payment_method: Literal["cash", "upi", "bank", "card", "other"] | None = None
    is_recurring: bool | None = None
    recurrence: Literal["monthly", "weekly", "yearly"] | None = None


class ExpenseOut(ORMModel):
    id: str
    property_id: str
    category: str
    description: str
    amount: float
    spent_on: date
    vendor: str
    payment_method: str
    is_recurring: bool
    recurrence: str | None
    next_due_on: date | None
    paid_at: datetime | None
    bill_id: str | None
    created_at: datetime


class ExpenseSummaryRow(BaseModel):
    category: str
    total: float
    count: int


class ExpenseSummaryOut(BaseModel):
    period: str
    property_id: str | None = None
    total: float
    count: int
    paid: float
    unpaid: float
    rows: list[ExpenseSummaryRow] = []


class UtilityCreate(BaseModel):
    property_id: str
    room_id: str | None = None
    kind: Literal["electricity", "water"] = "electricity"
    units: float = Field(ge=0)
    rate_per_unit: float = Field(ge=0)
    reading_date: date


class UtilityOut(ORMModel):
    id: str
    property_id: str
    room_id: str | None
    kind: str
    units: float
    rate_per_unit: float
    reading_date: date
    billed: bool


class AssetCreate(BaseModel):
    property_id: str
    room_id: str | None = None
    name: str
    category: str = "furniture"
    quantity: int = 1
    condition: str = "good"
    purchase_date: date | None = None
    value: float = 0.0


class AssetOut(ORMModel):
    id: str
    property_id: str
    room_id: str | None
    name: str
    category: str
    quantity: int
    condition: str
    purchase_date: date | None
    value: float


# ---------- ops ----------
class TicketCreate(BaseModel):
    property_id: str
    room_id: str | None = None
    title: str = Field(min_length=3, max_length=160)
    description: str = ""
    category: str = "general"
    priority: Literal["low", "normal", "high", "urgent"] = "normal"


class TicketUpdate(BaseModel):
    status: Literal["open", "in_progress", "resolved", "closed"] | None = None
    assigned_to: str | None = None
    priority: Literal["low", "normal", "high", "urgent"] | None = None
    cost: float | None = Field(default=None, ge=0)
    resolution_notes: str | None = None
    sla_due_at: datetime | None = None


class MaintenanceActivityCreate(BaseModel):
    action: str = "note"
    notes: str = ""
    cost: float = Field(default=0.0, ge=0)
    staff_id: str | None = None
    occurred_at: datetime | None = None


class MaintenanceActivityOut(ORMModel):
    id: str
    ticket_id: str
    staff_id: str | None
    action: str
    notes: str
    cost: float
    occurred_at: datetime
    staff_name: str | None = None


class TicketCommentCreate(BaseModel):
    body: str = Field(min_length=1)


class TicketCommentOut(ORMModel):
    id: str
    author_id: str
    body: str
    created_at: datetime
    author_name: str | None = None


class TicketOut(ORMModel):
    id: str
    property_id: str
    room_id: str | None
    raised_by: str
    assigned_to: str | None
    title: str
    description: str
    category: str
    priority: str
    status: str
    photo_url: str
    cost: float = 0.0
    resolution_notes: str = ""
    sla_due_at: datetime | None = None
    created_at: datetime
    resolved_at: datetime | None
    comments: list[TicketCommentOut] = []
    raised_by_name: str | None = None
    assigned_to_name: str | None = None
    room_number: str | None = None


class NoticeCreate(BaseModel):
    property_id: str
    title: str = Field(min_length=2, max_length=160)
    body: str = ""
    pinned: bool = False
    audience: Literal["all", "property", "room", "tenant"] = "all"
    audience_id: str | None = None
    kind: Literal[
        "general", "rent", "maintenance", "rules", "event", "emergency"
    ] = "general"
    publish_at: datetime | None = None
    expires_at: datetime | None = None
    notify: bool = True


class NoticeUpdate(BaseModel):
    title: str | None = Field(default=None, min_length=2, max_length=160)
    body: str | None = None
    pinned: bool | None = None
    audience: Literal["all", "property", "room", "tenant"] | None = None
    audience_id: str | None = None
    kind: Literal[
        "general", "rent", "maintenance", "rules", "event", "emergency"
    ] | None = None
    publish_at: datetime | None = None
    expires_at: datetime | None = None


class NoticeOut(ORMModel):
    id: str
    property_id: str
    title: str
    body: str
    pinned: bool
    audience: str = "all"
    audience_id: str | None = None
    kind: str = "general"
    publish_at: datetime | None = None
    expires_at: datetime | None = None
    published_at: datetime
    property_name: str | None = None
    audience_label: str | None = None


class StaffCreate(BaseModel):
    property_id: str
    full_name: str
    email: EmailStr
    phone: str = ""
    password: str = Field(default="staff123", min_length=6, max_length=128)
    designation: str = ""
    salary: float = 0.0
    joined_on: date
    role: str = Field(default="warden", max_length=32)
    responsibilities: str = ""
    permissions: list[str] = Field(default_factory=list)
    all_properties: bool = False

class StaffUpdate(BaseModel):
    full_name: str | None = None
    phone: str | None = None
    designation: str | None = None
    salary: float | None = None
    role: str | None = None
    responsibilities: str | None = None
    permissions: list[str] | None = None
    all_properties: bool | None = None
    is_active: bool | None = None
    password: str | None = Field(default=None, min_length=6, max_length=128)

class StaffOut(ORMModel):
    id: str
    property_id: str
    user_id: str
    designation: str
    salary: float
    joined_on: date
    role: str = "warden"
    responsibilities: str = ""
    permissions: list[str] = Field(default_factory=list)
    all_properties: bool = False
    is_active: bool = True
    full_name: str | None = None
    email: str | None = None
    phone: str | None = None
    property_name: str | None = None
    access_property_ids: list[str] = Field(default_factory=list)

class StaffAccessCreate(BaseModel):
    property_id: str
    can_manage: bool = True
    note: str = ""

class StaffAccessOut(ORMModel):
    id: str
    staff_id: str
    property_id: str
    can_manage: bool
    granted_on: date
    note: str = ""

class MyAccessOut(BaseModel):
    role: str
    permissions: list[str]
    all_properties: bool
    property_ids: list[str]

class ActivityLogOut(ORMModel):
    id: str
    user_id: str | None = None
    action: str
    entity_type: str
    entity_id: str | None = None
    before: dict[str, Any] | None = None
    after: dict[str, Any] | None = None
    ip: str | None = None
    user_agent: str | None = None
    created_at: datetime
    actor_name: str | None = None

class SessionOut(ORMModel):
    id: str
    ip: str | None = None
    user_agent: str | None = None
    created_at: datetime
    last_seen_at: datetime
    revoked_at: datetime | None = None
    is_active: bool = True

class AttendanceCreate(BaseModel):
    staff_id: str
    day: date
    status: Literal["present", "absent", "leave"] = "present"
    note: str = ""


class AttendanceOut(ORMModel):
    id: str
    staff_id: str
    day: date
    status: str
    note: str


# ---------- meals ----------
MealType = Literal["breakfast", "lunch", "dinner"]
RsvpStatus = Literal["joining", "skipping"]


def _validate_serves_at(value: str | None) -> str | None:
    """Serves-at is a local wall-clock time (HH:MM), not a timestamp."""
    if not value:
        return value
    parts = value.split(":")
    if len(parts) != 2 or any(not part.isdigit() for part in parts):
        raise ValueError("serves_at must use HH:MM (24-hour) format")
    hours, minutes = (int(part) for part in parts)
    if hours > 23 or minutes > 59:
        raise ValueError("serves_at must use HH:MM (24-hour) format")
    return value


class MealPlanCreate(BaseModel):
    property_id: str
    served_on: date
    meal_type: MealType = "lunch"
    title: str = Field(min_length=2, max_length=160)
    menu: str = ""
    notes: str = ""
    serves_at: str = Field(default="", max_length=5)
    rsvp_deadline: datetime | None = None
    is_published: bool = True

    @field_validator("serves_at")
    @classmethod
    def _check_serves_at(cls, value: str | None) -> str | None:
        return _validate_serves_at(value)


class MealPlanUpdate(BaseModel):
    served_on: date | None = None
    meal_type: MealType | None = None
    title: str | None = Field(default=None, min_length=2, max_length=160)
    menu: str | None = None
    notes: str | None = None
    serves_at: str | None = Field(default=None, max_length=5)
    rsvp_deadline: datetime | None = None
    is_published: bool | None = None

    @field_validator("serves_at")
    @classmethod
    def _check_serves_at(cls, value: str | None) -> str | None:
        return _validate_serves_at(value)


class MealResponseOut(ORMModel):
    id: str
    meal_id: str
    tenant_id: str
    status: str
    note: str
    updated_at: datetime
    tenant_name: str | None = None

class MealRsvpCreate(BaseModel):
    status: RsvpStatus = "joining"
    note: str = Field(default="", max_length=200)

class MealPlanOut(ORMModel):
    id: str
    property_id: str
    served_on: date
    meal_type: str
    title: str
    menu: str
    notes: str
    serves_at: str
    rsvp_deadline: datetime | None
    is_published: bool
    created_at: datetime
    joining_count: int = 0
    skipping_count: int = 0
    total_tenants: int = 0
    my_response: MealResponseOut | None = None

class MealHeadcountOut(BaseModel):
    meal_id: str
    meal_type: str
    title: str
    serves_at: str
    joining: int
    skipping: int
    no_response: int


# ---------- dashboard ----------
class KpiOut(BaseModel):
    total_beds: int
    occupied_beds: int
    vacant_beds: int
    occupancy_rate: float
    active_tenants: int
    monthly_revenue: float
    collected_this_month: float
    outstanding_dues: float
    open_tickets: int
    monthly_expenses: float
    net_profit: float


class TrendPoint(BaseModel):
    label: str
    value: float


# ---------- dashboard extras (§12) ----------
class DashboardExtrasOut(BaseModel):
    total_properties: int = 0
    total_rooms: int = 0
    total_beds: int = 0
    reserved_beds: int = 0
    maintenance_beds: int = 0
    pending_rent: float = 0.0
    overdue_rent: float = 0.0
    security_deposits: float = 0.0
    upcoming_move_ins: int = 0
    upcoming_move_outs: int = 0
    open_complaints: int = 0
    complaints_this_month: int = 0
    maintenance_cost_this_month: float = 0.0


class DashboardOut(BaseModel):
    kpis: KpiOut
    extras: DashboardExtrasOut = DashboardExtrasOut()
    occupancy_trend: list[TrendPoint]
    revenue_trend: list[TrendPoint]
    revenue_forecast: list[TrendPoint]
    dues_aging: list[TrendPoint]
    churn_reasons: list[TrendPoint]
    property_breakdown: list[dict]

# ---------- documents ----------
class DocumentOut(ORMModel):
    id: str
    owner_type: str
    owner_id: str
    kind: str
    filename: str
    url: str
    uploaded_by: str | None
    created_at: datetime

# ---------- audit ----------
class RentRuleCreate(BaseModel):
    scope: Literal["property", "room", "bed"] = "property"
    room_id: str | None = None
    bed_id: str | None = None
    amount: float = Field(ge=0)
    due_day: int = Field(default=5, ge=1, le=28)
    effective_from: date
    effective_to: date | None = None
    notes: str = ""


class RentRuleUpdate(BaseModel):
    amount: float | None = Field(default=None, ge=0)
    due_day: int | None = Field(default=None, ge=1, le=28)
    effective_from: date | None = None
    effective_to: date | None = None
    notes: str | None = None
    is_active: bool | None = None


class RentRuleOut(ORMModel):
    id: str
    property_id: str
    scope: str
    room_id: str | None
    bed_id: str | None
    amount: float
    due_day: int
    effective_from: date
    effective_to: date | None
    notes: str
    is_active: bool
    created_at: datetime
    room_number: str | None = None
    bed_label: str | None = None


class RentAgreementUpsert(BaseModel):
    rent_amount: float = Field(ge=0)
    due_day: int = Field(default=5, ge=1, le=28)
    escalation_percent: float = Field(default=0.0, ge=0, le=100)
    effective_from: date
    effective_to: date | None = None
    document_id: str | None = None
    notes: str = ""


class RentAgreementOut(ORMModel):
    id: str
    tenancy_id: str
    rent_amount: float
    due_day: int
    escalation_percent: float
    effective_from: date
    effective_to: date | None
    document_id: str | None
    notes: str
    created_at: datetime


class DepositEntryCreate(BaseModel):
    kind: Literal["collected", "refunded", "deducted"] = "collected"
    amount: float = Field(gt=0)
    reason: str = ""
    occurred_on: date | None = None


class DepositEntryOut(ORMModel):
    id: str
    tenancy_id: str
    tenant_id: str
    kind: str
    amount: float
    reason: str
    occurred_on: date
    payment_id: str | None
    created_at: datetime


class DepositSummaryOut(BaseModel):
    tenancy_id: str
    deposit_amount: float
    collected: float
    refunded: float
    deducted: float
    balance: float
    entries: list[DepositEntryOut] = []


class DepositRefundRequest(BaseModel):
    amount: float | None = Field(default=None, gt=0)
    reason: str = "Deposit refunded on move-out"
    occurred_on: date | None = None


class PaymentReminderOut(ORMModel):
    id: str
    invoice_id: str
    tenant_id: str
    channel: str
    status: str
    message: str
    sent_on: date
    sent_at: datetime


class RemindRequest(BaseModel):
    channel: Literal["in_app", "sms", "email", "whatsapp"] = "in_app"
    message: str = ""


class ReminderRunResult(BaseModel):
    sent: int
    skipped: int
    reminders: list[PaymentReminderOut] = []


class UpiQrOut(BaseModel):
    invoice_id: str
    payee_vpa: str
    payee_name: str
    amount: float
    currency: str = "INR"
    note: str
    upi_intent: str
    qr_payload: str
    qr_svg: str
    qr_png: str = ""


class ReceiptOut(BaseModel):
    payment_id: str
    receipt_number: str
    issued_to: str
    property_name: str
    invoice_period: str
    amount: float
    method: str
    paid_at: datetime
    lines: list[dict] = []


# ---------- reports ----------
class IncomeExpenseBucket(BaseModel):
    label: str
    income: float
    expense: float
    net: float


class IncomeExpenseOut(BaseModel):
    date_from: date
    date_to: date
    property_id: str | None = None
    income: float
    expense: float
    net: float
    buckets: list[IncomeExpenseBucket] = []
    expense_by_category: list[ExpenseSummaryRow] = []


class MaintenanceSummaryOut(BaseModel):
    date_from: date
    date_to: date
    property_id: str | None = None
    open_tickets: int
    resolved_tickets: int
    total_cost: float
    by_category: list[ExpenseSummaryRow] = []
    by_staff: list[dict] = []

# ---------- visitors ----------
class VisitorCheckIn(BaseModel):
    property_id: str
    tenant_id: str | None = None
    full_name: str = Field(min_length=1, max_length=120)
    phone: str = ""
    relation: str = ""
    purpose: str = ""
    id_type: str = ""
    id_number: str = ""
    vehicle_no: str = ""
    badge_no: str = ""
    notes: str = ""
    expected_at: datetime | None = None

class VisitorUpdate(BaseModel):
    full_name: str | None = None
    phone: str | None = None
    relation: str | None = None
    purpose: str | None = None
    id_type: str | None = None
    id_number: str | None = None
    vehicle_no: str | None = None
    badge_no: str | None = None
    notes: str | None = None
    expected_at: datetime | None = None
    is_blacklisted: bool | None = None

class VisitorOut(ORMModel):
    id: str
    org_id: str
    property_id: str
    tenant_id: str | None = None
    full_name: str
    phone: str = ""
    relation: str = ""
    purpose: str = ""
    id_type: str = ""
    id_number: str = ""
    photo_url: str = ""
    vehicle_no: str = ""
    badge_no: str = ""
    is_blacklisted: bool = False
    status: str
    expected_at: datetime | None = None
    checked_in_at: datetime | None = None
    checked_out_at: datetime | None = None
    notes: str = ""
    created_at: datetime

    property_name: str | None = None
    tenant_name: str | None = None
    tenant_room: str | None = None

class VisitorLogOut(ORMModel):
    id: str
    visitor_id: str
    action: str
    note: str = ""
    actor_id: str | None = None
    actor_name: str | None = None
    created_at: datetime

class VisitorCheckOut(BaseModel):
    note: str = ""

class VisitorStatsOut(BaseModel):
    property_id: str | None = None
    on_site: int
    expected_today: int
    checked_out_today: int
    total: int


# ---------- notifications ----------
NotificationKind = Literal[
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
]


class NotificationOut(ORMModel):
    id: str
    user_id: str
    property_id: str | None = None
    kind: str
    channel: str = "in_app"
    title: str
    body: str = ""
    related_type: str | None = None
    related_id: str | None = None
    sent_at: datetime
    read_at: datetime | None = None
    is_read: bool = False


class NotificationCreate(BaseModel):
    """Staff-initiated push into someone's inbox."""

    user_ids: list[str] = Field(min_length=1)
    kind: NotificationKind = "announcement"
    title: str = Field(min_length=2, max_length=160)
    body: str = ""
    property_id: str | None = None
    related_type: str | None = None
    related_id: str | None = None


class UnreadCountOut(BaseModel):
    unread: int


class MarkReadResult(BaseModel):
    marked: int


class NoticePublishResult(BaseModel):
    notice: NoticeOut
    notified: int

# ---------- reports ----------
class OccupancySummaryOut(BaseModel):
    properties: int = 0
    rooms: int = 0
    beds: int = 0
    occupied: int = 0
    vacant: int = 0
    reserved: int = 0
    maintenance: int = 0
    occupancy_rate: float = 0.0

class OccupancyBucketOut(BaseModel):
    beds: int = 0
    occupied: int = 0
    vacant: int = 0
    reserved: int = 0
    maintenance: int = 0
    occupancy_rate: float = 0.0
    rooms: int = 0
    property_id: str | None = None
    property_name: str | None = None
    building_id: str | None = None
    building_name: str | None = None
    room_id: str | None = None
    room: str | None = None
    floor: int | None = None
    base_rent: float | None = None

class OccupancyReportOut(BaseModel):
    summary: OccupancySummaryOut
    by_property: list[OccupancyBucketOut] = []
    by_building: list[OccupancyBucketOut] = []
    by_room: list[OccupancyBucketOut] = []
    status_mix: list[TrendPoint] = []

class OverdueInvoiceOut(BaseModel):
    invoice_id: str
    period: str
    due_date: date
    total: float
    amount_paid: float
    balance: float
    days_overdue: int
    status: str

class CollectionPointOut(BaseModel):
    label: str
    invoiced: float
    collected: float

class PaymentsReportOut(BaseModel):
    period: str
    property_id: str | None = None
    invoiced: float = 0.0
    collected: float = 0.0
    outstanding: float = 0.0
    collection_rate: float = 0.0
    invoice_count: int = 0
    payment_count: int = 0
    by_method: list[TrendPoint] = []
    by_status: list[TrendPoint] = []
    overdue: list[OverdueInvoiceOut] = []
    trend: list[CollectionPointOut] = []

class TenantReportRowOut(BaseModel):
    tenancy_id: str
    tenant_id: str
    tenant_name: str = ""
    email: str = ""
    phone: str = ""
    property_name: str = ""
    rent_amount: float = 0.0
    deposit_amount: float = 0.0
    start_date: date
    end_date: date | None = None
    expected_move_out_date: date | None = None
    status: str = "active"
    kyc_verified: bool = False
    move_out_reason: str = ""

class TenantReportSummaryOut(BaseModel):
    active_tenants: int = 0
    ended_tenancies: int = 0
    total_tenancies: int = 0
    move_ins_this_month: int = 0
    move_outs_this_month: int = 0
    upcoming_move_ins: int = 0
    upcoming_move_outs: int = 0
    average_rent: float = 0.0
    average_stay_days: float = 0.0
    deposits_held: float = 0.0
    kyc_pending: int = 0


class TenantsReportOut(BaseModel):
    summary: TenantReportSummaryOut
    status_mix: list[TrendPoint] = []
    churn_reasons: list[TrendPoint] = []
    active_tenancies: list[TenantReportRowOut] = []
    upcoming_move_outs: list[TenantReportRowOut] = []
    recent_move_outs: list[TenantReportRowOut] = []
