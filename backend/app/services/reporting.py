"""Report builders for occupancy, payments, tenants and dashboard extras.

`analytics.build_dashboard` owns the KPI cards; the functions here return
*rows* (per room, per month, per tenant) that are reused by the reports screen
and partly by the dashboard.

Ownership note — `Room` and `Bed` carry no `org_id`. Scope them through
`property_id` -> `Property.org_id`, never `Bed.org_id`.
"""

from __future__ import annotations

import calendar
from datetime import date, timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import (
    Bed,
    Building,
    DepositLedger,
    Expense,
    Invoice,
    Payment,
    Property,
    RentAgreement,
    Room,
    Tenancy,
    TenantProfile,
    Ticket,
    User,
)


def _month_bounds(period: str) -> tuple[date, date]:
    year, month = (int(part) for part in period.split("-"))
    last = calendar.monthrange(year, month)[1]
    return date(year, month, 1), date(year, month, last)


def _shift_month(anchor: date, delta: int) -> date:
    month = anchor.month - 1 + delta
    year = anchor.year + month // 12
    return date(year, month % 12 + 1, 1)


def _property_ids(db: Session, org_id: str, property_id: str | None) -> list[str]:
    stmt = select(Property.id).where(Property.org_id == org_id)
    if property_id:
        stmt = stmt.where(Property.id == property_id)
    return list(db.scalars(stmt))


# ---------------------------------------------------------------------------
# Occupancy report
# ---------------------------------------------------------------------------


def occupancy_report(
    db: Session, org_id: str, *, property_id: str | None = None
) -> dict:
    """Bed-level occupancy roll-up at building / room / property granularity.

    Returns four blocks the UI renders as a table plus a per-property summary:
      summary      : totals + rate
      by_property  : one row per property
      by_building  : one row per building (unassigned rooms bucket to "—")
      by_room      : one row per room with its bed counts
      status_mix   : counts of vacant / occupied / reserved / maintenance
    """
    property_ids = _property_ids(db, org_id, property_id)
    if not property_ids:
        return {
            "summary": {
                "properties": 0,
                "rooms": 0,
                "beds": 0,
                "occupied": 0,
                "vacant": 0,
                "reserved": 0,
                "maintenance": 0,
                "occupancy_rate": 0.0,
            },
            "by_property": [],
            "by_building": [],
            "by_room": [],
            "status_mix": [],
        }

    properties = {
        p.id: p
        for p in db.scalars(select(Property).where(Property.id.in_(property_ids)))
    }
    rooms = list(db.scalars(select(Room).where(Room.property_id.in_(property_ids))))
    room_by_id = {r.id: r for r in rooms}
    beds = (
        list(db.scalars(select(Bed).where(Bed.room_id.in_(room_by_id.keys()))))
        if room_by_id
        else []
    )
    buildings = {
        b.id: b
        for b in db.scalars(select(Building).where(Building.property_id.in_(property_ids)))
    }

    def _counts(bed_list: list[Bed]) -> dict[str, int]:
        counts = {"occupied": 0, "vacant": 0, "reserved": 0, "maintenance": 0}
        for bed in bed_list:
            counts[bed.status] = counts.get(bed.status, 0) + 1
        return counts

    total = _counts(beds)
    total_beds = len(beds)
    summary = {
        "properties": len(properties),
        "rooms": len(rooms),
        "beds": total_beds,
        **total,
        "occupancy_rate": round(total["occupied"] / total_beds * 100, 1) if total_beds else 0.0,
    }

    beds_by_room: dict[str, list[Bed]] = {}
    for bed in beds:
        beds_by_room.setdefault(bed.room_id, []).append(bed)

    by_property: list[dict] = []
    by_building: dict[str, dict] = {}
    by_room: list[dict] = []

    for room in rooms:
        room_beds = beds_by_room.get(room.id, [])
        counts = _counts(room_beds)
        rate = round(counts["occupied"] / len(room_beds) * 100, 1) if room_beds else 0.0
        prop = properties.get(room.property_id)
        building = buildings.get(room.building_id) if room.building_id else None
        building_key = building.id if building else f"{room.property_id}:none"

        by_room.append(
            {
                "room_id": room.id,
                "room": room.number,
                "floor": room.floor,
                "property_id": room.property_id,
                "property_name": prop.name if prop else "",
                "building_name": building.name if building else "",
                "beds": len(room_beds),
                **counts,
                "occupancy_rate": rate,
                "base_rent": room.base_rent,
            }
        )

        bucket = by_building.setdefault(
            building_key,
            {
                "building_id": building.id if building else None,
                "building_name": building.name if building else "Unassigned",
                "property_id": room.property_id,
                "property_name": prop.name if prop else "",
                "rooms": 0,
                "beds": 0,
                "occupied": 0,
                "vacant": 0,
                "reserved": 0,
                "maintenance": 0,
            },
        )
        bucket["rooms"] += 1
        bucket["beds"] += len(room_beds)
        for key in ("occupied", "vacant", "reserved", "maintenance"):
            bucket[key] += counts[key]

    per_property: dict[str, dict] = {}
    for row in by_room:
        bucket = per_property.setdefault(
            row["property_id"],
            {
                "property_id": row["property_id"],
                "property_name": row["property_name"],
                "rooms": 0,
                "beds": 0,
                "occupied": 0,
                "vacant": 0,
                "reserved": 0,
                "maintenance": 0,
            },
        )
        bucket["rooms"] += 1
        bucket["beds"] += row["beds"]
        for key in ("occupied", "vacant", "reserved", "maintenance"):
            bucket[key] += row[key]

    for bucket in list(by_building.values()) + list(per_property.values()):
        bucket["occupancy_rate"] = (
            round(bucket["occupied"] / bucket["beds"] * 100, 1) if bucket["beds"] else 0.0
        )
    by_property = sorted(per_property.values(), key=lambda r: r["property_name"])

    status_mix = [
        {"label": label, "value": float(total[key])}
        for key, label in (
            ("occupied", "Occupied"),
            ("vacant", "Vacant"),
            ("reserved", "Reserved"),
            ("maintenance", "Maintenance"),
        )
    ]

    return {
        "summary": summary,
        "by_property": by_property,
        "by_building": sorted(
            by_building.values(), key=lambda r: (r["property_name"], r["building_name"])
        ),
        "by_room": by_room,
        "status_mix": status_mix,
    }


# ---------------------------------------------------------------------------
# Payment report
# ---------------------------------------------------------------------------


def payments_report(
    db: Session,
    org_id: str,
    *,
    property_id: str | None = None,
    period: str | None = None,
) -> dict:
    """Collection performance for one month plus a 6-month running trend.

    `period` defaults to the current month. Amounts come from `Payment` rows so
    partial payments and multiple receipts per invoice are all counted.
    """
    today = date.today()
    period = period or f"{today.year:04d}-{today.month:02d}"
    _month_bounds(period)  # validates the period format

    invoice_stmt = select(Invoice).where(
        Invoice.org_id == org_id,
        Invoice.status != "void",
        Invoice.period == period,
    )
    if property_id:
        invoice_stmt = invoice_stmt.where(Invoice.property_id == property_id)
    invoices = list(db.scalars(invoice_stmt))

    # Collections belong to a month by the invoice they settle, not by the
    # calendar day the money arrived: a late payment for August still counts
    # towards August's collection rate.
    invoice_ids = [inv.id for inv in invoices]
    payments = (
        list(
            db.scalars(
                select(Payment).where(
                    Payment.org_id == org_id,
                    Payment.invoice_id.in_(invoice_ids),
                )
            )
        )
        if invoice_ids
        else []
    )

    invoiced = round(sum(inv.total for inv in invoices), 2)
    collected = round(sum(p.amount for p in payments), 2)
    outstanding = round(sum(max(inv.total - inv.amount_paid, 0.0) for inv in invoices), 2)

    method_breakdown: dict[str, float] = {}
    for payment in payments:
        method_breakdown[payment.method] = round(
            method_breakdown.get(payment.method, 0.0) + payment.amount, 2
        )

    status_breakdown: dict[str, int] = {}
    for invoice in invoices:
        status_breakdown[invoice.status] = status_breakdown.get(invoice.status, 0) + 1

    overdue = [
        {
            "invoice_id": inv.id,
            "period": inv.period,
            "due_date": inv.due_date,
            "total": inv.total,
            "amount_paid": inv.amount_paid,
            "balance": round(inv.total - inv.amount_paid, 2),
            "days_overdue": (today - inv.due_date).days,
            "status": inv.status,
        }
        for inv in invoices
        if inv.total - inv.amount_paid > 0.01 and inv.due_date < today
    ]
    overdue.sort(key=lambda r: r["days_overdue"], reverse=True)

    trend: list[dict] = []
    for offset in range(5, -1, -1):
        anchor = _shift_month(today.replace(day=1), -offset)
        key = f"{anchor.year:04d}-{anchor.month:02d}"
        period_invoices = list(
            db.scalars(
                select(Invoice).where(
                    Invoice.org_id == org_id,
                    Invoice.status != "void",
                    Invoice.period == key,
                    *([Invoice.property_id == property_id] if property_id else []),
                )
            )
        )
        period_payment_stmt = select(Payment).where(
            Payment.org_id == org_id,
            Payment.invoice_id.in_([inv.id for inv in period_invoices]),
        )
        period_payments = (
            list(db.scalars(period_payment_stmt)) if period_invoices else []
        )
        trend.append(
            {
                "label": key,
                "invoiced": round(sum(inv.total for inv in period_invoices), 2),
                "collected": round(sum(p.amount for p in period_payments), 2),
            }
        )

    return {
        "period": period,
        "property_id": property_id,
        "invoiced": invoiced,
        "collected": collected,
        "outstanding": outstanding,
        "collection_rate": round(collected / invoiced * 100, 1) if invoiced else 0.0,
        "invoice_count": len(invoices),
        "payment_count": len(payments),
        "by_method": [
            {"label": method, "value": amount}
            for method, amount in sorted(method_breakdown.items(), key=lambda kv: -kv[1])
        ],
        "by_status": [
            {"label": status, "value": float(count)}
            for status, count in sorted(status_breakdown.items())
        ],
        "overdue": overdue,
        "trend": trend,
    }


# ---------------------------------------------------------------------------
# Tenant report
# ---------------------------------------------------------------------------


def tenants_report(
    db: Session,
    org_id: str,
    *,
    property_id: str | None = None,
) -> dict:
    """Census of residents: status mix, movement in/out, deposits, churn."""
    today = date.today()
    month_start = today.replace(day=1)
    month_end = date(today.year, today.month, calendar.monthrange(today.year, today.month)[1])

    tenancy_stmt = select(Tenancy).where(Tenancy.org_id == org_id)
    if property_id:
        tenancy_stmt = tenancy_stmt.where(Tenancy.property_id == property_id)
    tenancies = list(db.scalars(tenancy_stmt))

    active = [t for t in tenancies if t.status == "active"]
    ended = [t for t in tenancies if t.status == "ended"]

    profiles = {
        p.user_id: p
        for p in db.scalars(select(TenantProfile).where(TenantProfile.org_id == org_id))
    }
    users = {
        u.id: u
        for u in db.scalars(
            select(User).where(
                User.id.in_({t.tenant_id for t in tenancies} or {""})
            )
        )
    }
    property_names = {
        p.id: p.name
        for p in db.scalars(select(Property).where(Property.org_id == org_id))
    }

    status_mix: dict[str, int] = {}
    for profile in profiles.values():
        status_mix[profile.status] = status_mix.get(profile.status, 0) + 1

    move_ins = [t for t in active if month_start <= t.start_date <= month_end]
    move_outs = [t for t in ended if t.end_date and month_start <= t.end_date <= month_end]
    upcoming_move_ins = [t for t in active if t.start_date > today]
    upcoming_move_outs = [
        t
        for t in tenancies
        if t.status in ("active", "notice")
        and t.expected_move_out_date is not None
        and today <= t.expected_move_out_date <= today + timedelta(days=30)
    ]

    def _row(tenancy: Tenancy) -> dict:
        profile = profiles.get(tenancy.tenant_id)
        user = users.get(tenancy.tenant_id)
        return {
            "tenancy_id": tenancy.id,
            "tenant_id": tenancy.tenant_id,
            "tenant_name": user.full_name if user else "",
            "email": user.email if user else "",
            "phone": user.phone if user else "",
            "property_name": property_names.get(tenancy.property_id, ""),
            "rent_amount": tenancy.rent_amount,
            "deposit_amount": tenancy.deposit_amount,
            "start_date": tenancy.start_date,
            "end_date": tenancy.end_date,
            "expected_move_out_date": tenancy.expected_move_out_date,
            "status": tenancy.status,
            "kyc_verified": profile.kyc_verified if profile else False,
            "move_out_reason": tenancy.move_out_reason or tenancy.exit_reason,
        }

    churn: dict[str, int] = {}
    for tenancy in ended:
        reason = (
            tenancy.move_out_reason or tenancy.exit_reason or "Not specified"
        ).strip() or "Not specified"
        churn[reason] = churn.get(reason, 0) + 1

    deposits_in = db.scalar(
        select(func.coalesce(func.sum(DepositLedger.amount), 0.0)).where(
            DepositLedger.org_id == org_id, DepositLedger.kind == "collected"
        )
    )
    deposits_out = db.scalar(
        select(func.coalesce(func.sum(DepositLedger.amount), 0.0)).where(
            DepositLedger.org_id == org_id,
            DepositLedger.kind.in_(["refunded", "deducted"]),
        )
    )

    avg_rent = round(sum(t.rent_amount for t in active) / len(active), 2) if active else 0.0
    avg_stay = (
        round(
            sum((t.end_date - t.start_date).days for t in ended if t.end_date) / len(ended),
            1,
        )
        if ended
        else 0.0
    )

    return {
        "summary": {
            "active_tenants": len(active),
            "ended_tenancies": len(ended),
            "total_tenancies": len(tenancies),
            "move_ins_this_month": len(move_ins),
            "move_outs_this_month": len(move_outs),
            "upcoming_move_ins": len(upcoming_move_ins),
            "upcoming_move_outs": len(upcoming_move_outs),
            "average_rent": avg_rent,
            "average_stay_days": avg_stay,
            "deposits_held": round(float(deposits_in or 0.0) - float(deposits_out or 0.0), 2),
            "kyc_pending": sum(1 for p in profiles.values() if not p.kyc_verified),
        },
        "status_mix": [
            {"label": status, "value": float(count)}
            for status, count in sorted(status_mix.items())
        ],
        "churn_reasons": [
            {"label": reason, "value": float(count)}
            for reason, count in sorted(churn.items(), key=lambda kv: -kv[1])
        ],
        "active_tenancies": [_row(t) for t in active],
        "upcoming_move_outs": [_row(t) for t in upcoming_move_outs],
        "recent_move_outs": [_row(t) for t in sorted(ended, key=lambda t: t.end_date or date.min, reverse=True)[:20]],
    }


# ---------------------------------------------------------------------------
# Dashboard extras — the 8 KPIs the current KpiOut lacks (§12)
# ---------------------------------------------------------------------------


def dashboard_extras(db: Session, org_id: str, *, property_id: str | None = None) -> dict:
    """Additions to `KpiOut` requested by the spec but not yet modelled.

    total_properties, total_rooms, reserved_beds, security_deposits,
    pending_rent, overdue_rent, upcoming_move_ins, upcoming_move_outs,
    maintenance_open, complaints_this_month.
    """
    today = date.today()
    month_start, month_end = _month_bounds(f"{today.year:04d}-{today.month:02d}")

    property_ids = _property_ids(db, org_id, property_id)
    rooms = (
        list(db.scalars(select(Room).where(Room.property_id.in_(property_ids))))
        if property_ids
        else []
    )
    beds = (
        list(db.scalars(select(Bed).where(Bed.room_id.in_({r.id for r in rooms}))))
        if rooms
        else []
    )

    invoice_stmt = select(Invoice).where(Invoice.org_id == org_id, Invoice.status != "void")
    tenancy_stmt = select(Tenancy).where(Tenancy.org_id == org_id)
    ticket_stmt = select(Ticket).where(Ticket.org_id == org_id)
    if property_id:
        invoice_stmt = invoice_stmt.where(Invoice.property_id == property_id)
        tenancy_stmt = tenancy_stmt.where(Tenancy.property_id == property_id)
        ticket_stmt = ticket_stmt.where(Ticket.property_id == property_id)
    invoices = list(db.scalars(invoice_stmt))
    tenancies = list(db.scalars(tenancy_stmt))
    tickets = list(db.scalars(ticket_stmt))

    pending = sum(
        inv.total - inv.amount_paid
        for inv in invoices
        if inv.total - inv.amount_paid > 0.01 and inv.due_date >= today
    )
    overdue = sum(
        inv.total - inv.amount_paid
        for inv in invoices
        if inv.total - inv.amount_paid > 0.01 and inv.due_date < today
    )

    deposit_stmt = select(DepositLedger).where(DepositLedger.org_id == org_id)
    deposits = list(db.scalars(deposit_stmt))
    held = sum(
        d.amount if d.kind == "collected" else -d.amount if d.kind in ("refunded", "deducted") else 0.0
        for d in deposits
    )

    return {
        "total_properties": len(property_ids),
        "total_rooms": len(rooms),
        "total_beds": len(beds),
        "reserved_beds": sum(1 for bed in beds if bed.status == "reserved"),
        "maintenance_beds": sum(1 for bed in beds if bed.status == "maintenance"),
        "pending_rent": round(pending, 2),
        "overdue_rent": round(overdue, 2),
        "security_deposits": round(held, 2),
        "upcoming_move_ins": sum(1 for t in tenancies if t.status == "active" and t.start_date > today),
        "upcoming_move_outs": sum(
            1
            for t in tenancies
            if t.status in ("active", "notice")
            and t.expected_move_out_date is not None
            and today <= t.expected_move_out_date <= today + timedelta(days=30)
        ),
        "open_complaints": sum(1 for t in tickets if t.status in ("open", "in_progress")),
        "complaints_this_month": sum(
            1
            for t in tickets
            if t.created_at and month_start <= t.created_at.date() <= month_end
        ),
        "maintenance_cost_this_month": round(
            sum(
                t.cost
                for t in tickets
                if t.created_at
                and month_start <= t.created_at.date() <= month_end
            ),
            2,
        ),
    }
