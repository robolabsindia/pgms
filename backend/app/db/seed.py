from __future__ import annotations

from datetime import date, datetime, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.security import hash_password
from app.db.base import Base
from app.db.session import SessionLocal, engine
from app.models import (
    ActivityLog,
    Admission,
    Asset,
    Bed,
    Building,
    DepositLedger,
    Expense,
    Invoice,
    InvoiceLine,
    MaintenanceActivity,
    MealPlan,
    MealResponse,
    Notice,
    Notification,
    Organization,
    Payment,
    PaymentReminder,
    Property,
    RefreshSession,
    RentAgreement,
    RentRule,
    Room,
    StaffAttendance,
    StaffProfile,
    StaffPropertyAccess,
    Tenancy,
    TenancyEvent,
    TenantProfile,
    Document,
    Ticket,
    TicketComment,
    User,
    UtilityReading,
    Visitor,
    VisitorLog,
)
from app.services import billing, lifecycle
from app.services import rent as rent_service

DEMO_EMAIL = "owner@pgms.dev"
DEMO_PASSWORD = "owner123"


def seed_if_empty() -> None:
    db = SessionLocal()
    try:
        if db.scalar(select(Organization).limit(1)) is None:
            seed(db)
    finally:
        db.close()


def seed(db: Session) -> None:
    today = date.today()
    month_start = today.replace(day=1)
    period = f"{today.year:04d}-{today.month:02d}"

    org = Organization(name="Sunrise Stays")
    db.add(org)
    db.flush()

    owner = User(
        org_id=org.id,
        email=DEMO_EMAIL,
        phone="+91 98765 43210",
        full_name="Ravi Menon",
        password_hash=hash_password(DEMO_PASSWORD),
        role="owner",
    )
    manager = User(
        org_id=org.id,
        email="manager@pgms.dev",
        phone="+91 98765 43211",
        full_name="Priya Nair",
        password_hash=hash_password("manager123"),
        role="manager",
    )
    db.add_all([owner, manager])
    db.flush()

    properties = [
        Property(
            org_id=org.id,
            name="Sunrise Residency",
            property_type="boys",
            status="active",
            address="14, 3rd Cross, Indiranagar",
            city="Bengaluru",
            state="Karnataka",
            pincode="560038",
            contact_name="Priya Nair",
            contact_phone="+91 98765 43211",
            contact_email="manager@pgms.dev",
            description="Boys PG with 7 rooms across two floors.",
            amenities=["wifi", "food", "laundry", "power_backup", "cctv"],
            rules={"gate_close": "23:00", "guests": "day_only", "smoking": "prohibited"},
            fine_grace_days=5,
            late_fee_flat=200,
            late_fee_percent=2,
            rent_due_day=5,
            notice_period_days=30,
            move_out_policy="30 days written notice; deposit refunded within 7 working days "
            "of checkout after damage assessment.",
            default_occupancy_type="shared",
            default_max_occupants=2,
        ),
        Property(
            org_id=org.id,
            name="Lakeview PG",
            property_type="co_living",
            status="active",
            address="8, Lake Road, Koramangala",
            city="Bengaluru",
            state="Karnataka",
            pincode="560034",
            contact_name="Ravi Menon",
            contact_phone="+91 98765 43210",
            contact_email=DEMO_EMAIL,
            description="Co-living block with 3 rooms overlooking the lake.",
            amenities=["wifi", "food", "gym", "parking", "cctv"],
            rules={"gate_close": "00:00", "guests": "allowed", "smoking": "prohibited"},
            fine_grace_days=3,
            late_fee_flat=150,
            late_fee_percent=1.5,
            rent_due_day=7,
            notice_period_days=15,
            move_out_policy="15 days written notice.",
            default_occupancy_type="single",
            default_max_occupants=1,
        ),
    ]
    db.add_all(properties)
    db.flush()

    buildings = [
        Building(
            org_id=org.id,
            property_id=properties[0].id,
            name="Sunrise Block A",
            code="SUN-A",
            floors=2,
            notes="Main block with the mess on the ground floor.",
        ),
        Building(
            org_id=org.id,
            property_id=properties[1].id,
            name="Lakeview House",
            code="LAK-H",
            floors=2,
        ),
    ]
    db.add_all(buildings)
    db.flush()

    # (building, number, floor, occupancy_type, max_occupants, is_ac, rent, bed_labels)
    room_specs = [
        (buildings[0], "101", 1, "single", 1, True, 14000, ["A"]),
        (buildings[0], "102", 1, "shared", 2, False, 9000, ["A", "B"]),
        (buildings[0], "201", 2, "shared", 3, True, 11000, ["A", "B", "C"]),
        (buildings[0], "202", 2, "single", 1, False, 12500, ["A"]),
        (buildings[1], "A1", 1, "shared", 2, False, 8500, ["A", "B"]),
        (buildings[1], "A2", 1, "shared", 2, True, 10500, ["A", "B"]),
        (buildings[1], "B1", 2, "single", 1, True, 15000, ["A"]),
    ]
    rooms: list[Room] = []
    for building, number, floor, occupancy, max_occ, is_ac, rent, labels in room_specs:
        room = Room(
            property_id=building.property_id,
            building_id=building.id,
            number=number,
            code=number,
            floor=floor,
            room_type=occupancy,
            occupancy_type=occupancy,
            max_occupants=max_occ,
            status="active",
            is_ac=is_ac,
            base_rent=rent,
        )
        for label in labels:
            room.beds.append(Bed(label=label, code=f"{number}-{label}", status="vacant"))
        db.add(room)
        rooms.append(room)
    db.flush()

    tenant_specs = [
        ("Aarav Sharma", "aarav@example.com", "+91 90000 00001", "Student", "IIT Madras"),
        ("Diya Patel", "diya@example.com", "+91 90000 00002", "Software Engineer", "Infosys"),
        ("Kabir Rao", "kabir@example.com", "+91 90000 00003", "Analyst", "Deloitte"),
        ("Meera Iyer", "meera@example.com", "+91 90000 00004", "Designer", "Zoho"),
        ("Rohan Gupta", "rohan@example.com", "+91 90000 00005", "Student", "Christ University"),
        ("Sara Khan", "sara@example.com", "+91 90000 00006", "Nurse", "Manipal Hospital"),
        ("Vikram Singh", "vikram@example.com", "+91 90000 00007", "Engineer", "Wipro"),
        ("Ananya Bose", "ananya@example.com", "+91 90000 00008", "Teacher", "DPS School"),
    ]
    tenants: list[User] = []
    for name, email, phone, occupation, employer in tenant_specs:
        tenant = User(
            org_id=org.id,
            email=email,
            phone=phone,
            full_name=name,
            password_hash=hash_password("tenant123"),
            role="tenant",
        )
        db.add(tenant)
        db.flush()
        db.add(
            TenantProfile(
                user_id=tenant.id,
                org_id=org.id,
                id_type="Aadhaar",
                id_number=f"XXXX-XXXX-{1000 + len(tenants)}",
                permanent_address=f"{name}'s hometown",
                occupation=f"{occupation} at {employer}",
                emergency_name="Family Contact",
                emergency_phone="+91 90000 11111",
                emergency_relation="Parent",
                kyc_verified=len(tenants) % 2 == 0,
            )
        )
        tenants.append(tenant)
    db.flush()

    bed_pool = [bed for room in rooms for bed in room.beds]
    tenancies: list[Tenancy] = []
    for index, tenant in enumerate(tenants):
        bed = bed_pool[index]
        room = next(room for room in rooms if bed in room.beds)
        rent = bed.rent_override or room.base_rent
        start = month_start - timedelta(days=60 + index * 12)
        tenancy = Tenancy(
            org_id=org.id,
            property_id=room.property_id,
            bed_id=bed.id,
            tenant_id=tenant.id,
            rent_amount=rent,
            deposit_amount=rent,
            start_date=start,
            expected_move_out_date=month_start + timedelta(days=120),
            status="notice" if index == 2 else "active",
            notice_given_on=month_start - timedelta(days=6) if index == 2 else None,
        )
        bed.status = "occupied"
        db.add(tenancy)
        db.flush()
        db.add(
            Admission(
                org_id=org.id,
                property_id=room.property_id,
                tenant_id=tenant.id,
                tenancy_id=tenancy.id,
                bed_id=bed.id,
                admission_number=f"ADM-{start:%Y%m}-{index + 1:04d}",
                status="active",
                move_in_date=start,
                rent_amount=rent,
                deposit_amount=rent,
                deposit_paid=rent if index != 1 else rent / 2,
                notes="Walk-in admission, Aadhaar verified." if index == 0 else None,
            )
        )
        db.add_all(
            [
                TenancyEvent(
                    org_id=org.id,
                    tenancy_id=tenancy.id,
                    kind="admitted",
                    occurred_at=datetime.combine(start, datetime.min.time()),
                    payload={"rent": rent, "bed": bed.code},
                ),
                TenancyEvent(
                    org_id=org.id,
                    tenancy_id=tenancy.id,
                    kind="checked_in",
                    occurred_at=datetime.combine(start, datetime.min.time()),
                    payload={"bed": bed.code},
                ),
            ]
        )
        tenancies.append(tenancy)
    db.flush()

    notice_tenancy = tenancies[2]
    db.add(
        TenancyEvent(
            org_id=org.id,
            tenancy_id=notice_tenancy.id,
            kind="notice_given",
            occurred_at=datetime.combine(month_start - timedelta(days=6), datetime.min.time()),
            payload={"notice_days": 30},
        )
    )

    # one ended tenancy for churn analytics
    churn_tenant = User(
        org_id=org.id,
        email="left@example.com",
        phone="+91 90000 00009",
        full_name="Nikhil Verma",
        password_hash=hash_password("tenant123"),
        role="tenant",
    )
    db.add(churn_tenant)
    db.flush()
    db.add(TenantProfile(user_id=churn_tenant.id, org_id=org.id, kyc_verified=True))
    churn_start = month_start - timedelta(days=300)
    churn_end = month_start - timedelta(days=30)
    churn_tenancy = Tenancy(
        org_id=org.id,
        property_id=properties[0].id,
        bed_id=bed_pool[-1].id,
        tenant_id=churn_tenant.id,
        rent_amount=9000,
        deposit_amount=9000,
        start_date=churn_start,
        end_date=churn_end,
        status="ended",
        checked_in_at=datetime.combine(churn_start, datetime.min.time()),
        checked_out_at=datetime.combine(churn_end, datetime.min.time()),
        exit_reason="Found a place closer to work",
        move_out_reason="Found a place closer to work",
    )
    db.add(churn_tenancy)
    db.flush()
    db.add(
        Admission(
            org_id=org.id,
            property_id=properties[0].id,
            tenant_id=churn_tenant.id,
            tenancy_id=churn_tenancy.id,
            bed_id=bed_pool[-1].id,
            admission_number=f"ADM-{churn_start:%Y%m}-0001",
            status="completed",
            move_in_date=churn_start,
            actual_move_out_date=churn_end,
            rent_amount=9000,
            deposit_amount=9000,
            deposit_paid=9000,
            deposit_refunded=9000,
            notes="Left on good terms.",
        )
    )
    db.add_all(
        [
            TenancyEvent(
                org_id=org.id,
                tenancy_id=churn_tenancy.id,
                kind="admitted",
                occurred_at=datetime.combine(churn_start, datetime.min.time()),
                payload={"rent": 9000, "bed": bed_pool[-1].code},
            ),
            TenancyEvent(
                org_id=org.id,
                tenancy_id=churn_tenancy.id,
                kind="checked_out",
                occurred_at=datetime.combine(churn_end, datetime.min.time()),
                payload={"reason": "Found a place closer to work", "deposit_refunded": 9000},
            ),
        ]
    )

    db.add_all(
        [
            UtilityReading(
                org_id=org.id,
                property_id=properties[0].id,
                room_id=rooms[0].id,
                kind="electricity",
                units=120,
                rate_per_unit=8,
                reading_date=month_start + timedelta(days=2),
            ),
            UtilityReading(
                org_id=org.id,
                property_id=properties[0].id,
                kind="water",
                units=40,
                rate_per_unit=15,
                reading_date=month_start + timedelta(days=2),
            ),
            UtilityReading(
                org_id=org.id,
                property_id=properties[1].id,
                room_id=rooms[4].id,
                kind="electricity",
                units=95,
                rate_per_unit=8,
                reading_date=month_start + timedelta(days=3),
            ),
        ]
    )
    db.commit()

    for prop in properties:
        billing.generate_invoices(db, org.id, prop.id, period, due_day=10)

    invoices = db.scalars(select(Invoice).where(Invoice.org_id == org.id)).all()
    for index, invoice in enumerate(invoices):
        if index % 3 == 0:
            continue
        amount = invoice.total if index % 3 == 1 else round(invoice.total / 2, 2)
        payment = Payment(
            org_id=org.id,
            invoice_id=invoice.id,
            tenant_id=invoice.tenant_id,
            amount=amount,
            method="upi" if index % 2 else "cash",
            reference=f"SEED-{index:03d}",
            recorded_by=owner.id,
        )
        invoice.amount_paid = amount
        billing._sync_status(invoice)
        db.add(payment)
        db.flush()
        payment.receipt_number = rent_service.next_receipt_number(
            db, org.id, invoice.issue_date
        )

    # --- rent rules, agreements, deposits and reminders (Phase 3) -----------
    db.add_all(
        [
            RentRule(
                org_id=org.id,
                property_id=properties[0].id,
                scope="property",
                amount=7500,
                due_day=5,
                effective_from=month_start - timedelta(days=365),
                notes="Baseline rent for Sunrise Residency.",
            ),
            RentRule(
                org_id=org.id,
                property_id=properties[0].id,
                scope="property",
                amount=8200,
                due_day=5,
                effective_from=month_start,
                notes="Annual revision from this month.",
            ),
            RentRule(
                org_id=org.id,
                property_id=properties[0].id,
                scope="room",
                room_id=rooms[0].id,
                amount=9500,
                due_day=3,
                effective_from=month_start - timedelta(days=180),
                notes="AC double sharing carries a premium.",
            ),
            RentRule(
                org_id=org.id,
                property_id=properties[0].id,
                scope="bed",
                room_id=rooms[0].id,
                bed_id=rooms[0].beds[0].id,
                amount=10500,
                due_day=3,
                effective_from=month_start - timedelta(days=90),
                notes="Window bed, premium view.",
            ),
            RentRule(
                org_id=org.id,
                property_id=properties[1].id,
                scope="property",
                amount=6800,
                due_day=7,
                effective_from=month_start - timedelta(days=200),
                notes="Baseline rent for Lakeview Annex.",
            ),
        ]
    )

    db.add(
        RentAgreement(
            org_id=org.id,
            tenancy_id=tenancies[0].id,
            rent_amount=9800,
            due_day=2,
            escalation_percent=8,
            effective_from=tenancies[0].start_date,
            notes="Negotiated at move-in; 8% annual escalation.",
        )
    )

    db.add_all(
        [
            DepositLedger(
                org_id=org.id,
                tenancy_id=tenancies[0].id,
                tenant_id=tenancies[0].tenant_id,
                kind="collected",
                amount=9800,
                reason="Deposit collected on move-in",
                occurred_on=tenancies[0].start_date,
                created_by=owner.id,
            ),
            DepositLedger(
                org_id=org.id,
                tenancy_id=tenancies[1].id,
                tenant_id=tenancies[1].tenant_id,
                kind="collected",
                amount=4500,
                reason="Part deposit collected",
                occurred_on=tenancies[1].start_date,
                created_by=manager.id,
            ),
            DepositLedger(
                org_id=org.id,
                tenancy_id=tenancies[2].id,
                tenant_id=tenancies[2].tenant_id,
                kind="collected",
                amount=7500,
                reason="Deposit collected on move-in",
                occurred_on=tenancies[2].start_date,
                created_by=manager.id,
            ),
            DepositLedger(
                org_id=org.id,
                tenancy_id=tenancies[2].id,
                tenant_id=tenancies[2].tenant_id,
                kind="deducted",
                amount=1200,
                reason="Deep-clean and broken chair",
                occurred_on=month_start + timedelta(days=2),
                created_by=manager.id,
            ),
            DepositLedger(
                org_id=org.id,
                tenancy_id=churn_tenancy.id,
                tenant_id=churn_tenancy.tenant_id,
                kind="collected",
                amount=9000,
                reason="Deposit collected on move-in",
                occurred_on=churn_start,
                created_by=owner.id,
            ),
            DepositLedger(
                org_id=org.id,
                tenancy_id=churn_tenancy.id,
                tenant_id=churn_tenancy.tenant_id,
                kind="refunded",
                amount=9000,
                reason="Deposit refunded on move-out",
                occurred_on=churn_end,
                created_by=owner.id,
            ),
        ]
    )

    # previous month invoices for revenue trend
    prev_month = (month_start - timedelta(days=1)).replace(day=1)
    prev_period = f"{prev_month.year:04d}-{prev_month.month:02d}"
    for prop in properties:
        billing.generate_invoices(db, org.id, prop.id, prev_period, due_day=10)
    for invoice in db.scalars(select(Invoice).where(Invoice.period == prev_period)).all():
        invoice.amount_paid = invoice.total
        invoice.status = "paid"

    db.flush()

    # Nudge a couple of live invoices into overdue so reminders have a target.
    overdue = db.scalars(
        select(Invoice)
        .where(
            Invoice.org_id == org.id,
            Invoice.status.in_(("issued", "partial", "overdue")),
        )
        .limit(2)
    ).all()
    for offset, invoice in enumerate(overdue):
        invoice.status = "overdue"
        invoice.due_date = date.today() - timedelta(days=12 + offset)
        db.add(
            PaymentReminder(
                org_id=org.id,
                invoice_id=invoice.id,
                tenant_id=invoice.tenant_id,
                channel="in_app",
                status="sent",
                message=(
                    f"Rent of {invoice.total:,.0f} for {invoice.period} is overdue. "
                    f"{invoice.amount_paid and 'Part payment received. ' or ''}"
                    "Please clear the balance at the earliest."
                ),
                sent_on=date.today() - timedelta(days=5 + offset),
                sent_by=manager.id,
            )
        )

    db.add_all(
        [
            Expense(
                org_id=org.id,
                property_id=properties[0].id,
                category="salary",
                description="Housekeeping salary",
                amount=18000,
                spent_on=month_start + timedelta(days=1),
                created_by=owner.id,
            ),
            Expense(
                org_id=org.id,
                property_id=properties[0].id,
                category="maintenance",
                description="Plumbing repair - 2nd floor",
                amount=2400,
                spent_on=month_start + timedelta(days=4),
                created_by=owner.id,
            ),
            Expense(
                org_id=org.id,
                property_id=properties[1].id,
                category="groceries",
                description="Kitchen supplies",
                amount=7600,
                spent_on=month_start + timedelta(days=3),
                created_by=manager.id,
            ),
            Expense(
                org_id=org.id,
                property_id=properties[1].id,
                category="utilities",
                description="Water tanker",
                amount=3200,
                spent_on=month_start + timedelta(days=6),
                created_by=manager.id,
            ),
        ]
    )

    # --- recurring bills, receipts and paid history (Phase 4) ----------------
    salaries = Expense(
        org_id=org.id,
        property_id=properties[0].id,
        category="salary",
        description="Cook salary",
        amount=14000,
        spent_on=month_start + timedelta(days=1),
        vendor="Ramesh Kumar",
        payment_method="bank",
        is_recurring=True,
        recurrence="monthly",
        next_due_on=month_start + timedelta(days=32),
        created_by=owner.id,
    )
    electricity = Expense(
        org_id=org.id,
        property_id=properties[1].id,
        category="utilities",
        description="Electricity bill",
        amount=8600,
        spent_on=month_start + timedelta(days=5),
        vendor="BESCOM",
        payment_method="upi",
        is_recurring=True,
        recurrence="monthly",
        next_due_on=month_start + timedelta(days=36),
        paid_at=datetime.combine(month_start + timedelta(days=5), datetime.min.time())
        + timedelta(hours=11),
        created_by=manager.id,
    )
    groceries = Expense(
        org_id=org.id,
        property_id=properties[0].id,
        category="groceries",
        description="Weekly vegetables",
        amount=2600,
        spent_on=month_start + timedelta(days=7),
        vendor="Local market",
        payment_method="cash",
        is_recurring=True,
        recurrence="weekly",
        next_due_on=month_start + timedelta(days=14),
        created_by=owner.id,
    )
    db.add_all([salaries, electricity, groceries])
    db.flush()

    bill = Document(
        org_id=org.id,
        owner_type="expense",
        owner_id=electricity.id,
        kind="bill",
        filename="electricity-bill.pdf",
        url="/uploads/expense/bill/electricity-bill.pdf",
        uploaded_by=manager.id,
    )
    db.add(bill)
    db.flush()
    electricity.bill_id = bill.id

    db.add_all(
        [
            Asset(
                org_id=org.id,
                property_id=properties[0].id,
                room_id=rooms[0].id,
                name="Split AC",
                category="appliance",
                quantity=1,
                condition="good",
                value=32000,
            ),
            Asset(
                org_id=org.id,
                property_id=properties[0].id,
                name="Study table",
                category="furniture",
                quantity=6,
                condition="good",
                value=18000,
            ),
            Asset(
                org_id=org.id,
                property_id=properties[1].id,
                name="Refrigerator",
                category="appliance",
                quantity=2,
                condition="fair",
                value=26000,
            ),
        ]
    )

    tickets = [
        Ticket(
            org_id=org.id,
            property_id=properties[0].id,
            room_id=rooms[2].id,
            raised_by=tenants[2].id,
            title="Leaking tap in bathroom",
            description="The tap keeps dripping all night.",
            category="plumbing",
            priority="high",
            status="in_progress",
            assigned_to=manager.id,
        ),
        Ticket(
            org_id=org.id,
            property_id=properties[0].id,
            room_id=rooms[1].id,
            raised_by=tenants[1].id,
            title="Wi-Fi keeps dropping",
            description="Connection drops every evening around 8pm.",
            category="internet",
            priority="normal",
            status="open",
        ),
        Ticket(
            org_id=org.id,
            property_id=properties[1].id,
            room_id=rooms[4].id,
            raised_by=tenants[4].id,
            title="Geyser not heating",
            description="Hot water stopped working since yesterday.",
            category="appliance",
            priority="urgent",
            status="resolved",
            assigned_to=manager.id,
            resolution_notes="Replaced thermostat and flushed the tank.",
            resolved_at=month_start + timedelta(days=2),
            sla_due_at=month_start + timedelta(days=4),
        ),
    ]
    tickets[0].sla_due_at = month_start + timedelta(days=2)
    db.add_all(tickets)
    db.flush()
    db.add(
        TicketComment(
            ticket_id=tickets[0].id,
            author_id=manager.id,
            body="Plumber scheduled for tomorrow morning.",
        )
    )
    db.flush()

    activities = [
        MaintenanceActivity(
            org_id=org.id,
            ticket_id=tickets[0].id,
            staff_id=manager.id,
            action="visit",
            notes="Plumber inspected the bathroom tap.",
            cost=0,
            occurred_at=month_start + timedelta(days=1, hours=10),
        ),
        MaintenanceActivity(
            org_id=org.id,
            ticket_id=tickets[0].id,
            staff_id=manager.id,
            action="part",
            notes="Replaced the ceramic cartridge.",
            cost=380,
            occurred_at=month_start + timedelta(days=1, hours=12),
        ),
        MaintenanceActivity(
            org_id=org.id,
            ticket_id=tickets[2].id,
            staff_id=manager.id,
            action="repair",
            notes="Swapped the heating element.",
            cost=850,
            occurred_at=month_start + timedelta(days=2, hours=9),
        ),
    ]
    db.add_all(activities)
    for activity in activities:
        if activity.cost:
            ticket = next(t for t in tickets if t.id == activity.ticket_id)
            ticket.cost = round(ticket.cost + activity.cost, 2)

    db.add_all(
        [
            Notice(
                org_id=org.id,
                property_id=properties[0].id,
                title="Water supply interruption",
                body="Tank cleaning on Saturday 10am-1pm. Please store water.",
                pinned=True,
                audience="all",
                kind="maintenance",
                created_by=owner.id,
            ),
            Notice(
                org_id=org.id,
                property_id=properties[0].id,
                title="Rent due reminder",
                body="Rent for this month is due on the 10th. Pay via the app to avoid late fees.",
                audience="property",
                kind="rent",
                created_by=manager.id,
            ),
            Notice(
                org_id=org.id,
                property_id=properties[1].id,
                title="Weekend breakfast menu",
                body="Idli, dosa and poha on rotation. Feedback welcome!",
                audience="all",
                kind="event",
                created_by=manager.id,
            ),
            Notice(
                org_id=org.id,
                property_id=properties[0].id,
                title="Gate closes at 11pm from Monday",
                body="Night entry after 11pm needs the guard's permission. Carry your ID card.",
                pinned=True,
                audience="all",
                kind="rules",
                created_by=owner.id,
            ),
            Notice(
                org_id=org.id,
                property_id=properties[0].id,
                title="Diwali dinner on the terrace",
                body="Bring a dish. Sign-up sheet is at the reception.",
                audience="property",
                kind="event",
                publish_at=datetime.utcnow() + timedelta(days=12),
                created_by=manager.id,
            ),
        ]
    )

    cook = User(
        org_id=org.id,
        email="cook@pgms.dev",
        phone="+91 90000 22222",
        full_name="Lakshmi Devi",
        password_hash=hash_password("staff123"),
        role="staff",
    )
    guard = User(
        org_id=org.id,
        email="guard@pgms.dev",
        phone="+91 90000 22223",
        full_name="Suresh Kumar",
        password_hash=hash_password("staff123"),
        role="staff",
    )
    db.add_all([cook, guard])
    db.flush()
    db.add_all(
        [
            StaffProfile(
                org_id=org.id,
                property_id=properties[0].id,
                user_id=cook.id,
                designation="Cook",
                salary=22000,
                joined_on=month_start - timedelta(days=400),
            ),
            StaffProfile(
                org_id=org.id,
                property_id=properties[1].id,
                user_id=guard.id,
                designation="Security",
                salary=18000,
                joined_on=month_start - timedelta(days=200),
            ),
        ]
    )

    # Meal planner: today and tomorrow for the first property, so the feature is
    # demoable straight after seeding.
    meal_specs = [
        (today, "breakfast", "Masala dosa & coconut chutney", "Masala dosa\nCoconut chutney\nFilter coffee", "07:30"),
        (today, "lunch", "South Indian thali", "Rice\nSambar\nRasam\nBeans poriyal\nCurd\nPapad", "13:00"),
        (today, "dinner", "Chapati & paneer butter masala", "Chapati (3)\nPaneer butter masala\nJeera rice\nSalad", "20:00"),
        (today + timedelta(days=1), "breakfast", "Poha & banana", "Kanda poha\nBanana\nTea", "07:30"),
        (today + timedelta(days=1), "lunch", "Rajma chawal", "Rajma\nSteamed rice\nOnion salad\nButtermilk", "13:00"),
        (today + timedelta(days=1), "dinner", "Lemon rice & curd", "Lemon rice\nCurd rice\nPotato fry", "20:00"),
    ]
    meals: list[MealPlan] = []
    for served_on, meal_type, title, menu, serves_at in meal_specs:
        meal = MealPlan(
            org_id=org.id,
            property_id=properties[0].id,
            served_on=served_on,
            meal_type=meal_type,
            title=title,
            menu=menu,
            serves_at=serves_at,
            is_published=True,
            created_by=manager.id,
        )
        db.add(meal)
        meals.append(meal)
    db.flush()

    # A few residents have already answered today's meals.
    db.add_all(
        [
            MealResponse(
                org_id=org.id,
                meal_id=meals[1].id,
                tenant_id=tenants[0].id,
                status="joining",
            ),
            MealResponse(
                org_id=org.id,
                meal_id=meals[1].id,
                tenant_id=tenants[1].id,
                status="joining",
                note="Will be 10 minutes late",
            ),
            MealResponse(
                org_id=org.id,
                meal_id=meals[1].id,
                tenant_id=tenants[2].id,
                status="skipping",
                note="Eating out",
            ),
            MealResponse(
                org_id=org.id,
                meal_id=meals[2].id,
                tenant_id=tenants[0].id,
                status="joining",
            ),
        ]
    )

    # --- visitors: a live front desk (Phase 5) ------------------------------
    now = datetime.utcnow()
    visitor_rows = [
        {
            "full_name": "Anitha Rao",
            "phone": "9845012211",
            "relation": "parent",
            "purpose": "Dropping off luggage",
            "id_type": "aadhaar",
            "id_number": "XXXX-2211",
            "status": "checked_in",
            "tenant": tenants[0],
            "checked_in_at": now - timedelta(hours=2),
            "badge_no": "V-01",
        },
        {
            "full_name": "Kiran Shetty",
            "phone": "9900123344",
            "relation": "friend",
            "purpose": "Study group",
            "status": "checked_in",
            "tenant": tenants[1],
            "checked_in_at": now - timedelta(minutes=45),
            "vehicle_no": "KA05MN7788",
        },
        {
            "full_name": "Swiggy delivery",
            "phone": "9000800011",
            "relation": "delivery",
            "purpose": "Food delivery",
            "status": "checked_out",
            "tenant": tenants[2],
            "checked_in_at": now - timedelta(hours=5),
            "checked_out_at": now - timedelta(hours=4, minutes=50),
        },
        {
            "full_name": "Deepa Menon",
            "phone": "9741090909",
            "relation": "family",
            "purpose": "Weekend stay",
            "status": "expected",
            "tenant": tenants[0],
            "expected_at": now + timedelta(hours=6),
        },
        {
            "full_name": "Unknown caller",
            "phone": "9000000000",
            "relation": "other",
            "purpose": "Asked for room 203",
            "status": "denied",
            "tenant": None,
            "notes": "No ID proof and refused to sign the register",
        },
    ]

    visitors: list[Visitor] = []
    for row in visitor_rows:
        tenant_user = row.pop("tenant")
        visitor = Visitor(
            org_id=org.id,
            property_id=properties[0].id,
            tenant_id=tenant_user.id if tenant_user is not None else None,
            created_by=owner.id,
            **row,
        )
        visitors.append(visitor)
    db.add_all(visitors)
    db.flush()

    logs: list[VisitorLog] = []
    for visitor in visitors:
        created = visitor.expected_at or visitor.checked_in_at or now
        if visitor.status == "expected":
            logs.append(
                VisitorLog(
                    org_id=org.id,
                    visitor_id=visitor.id,
                    action="registered",
                    note="Pass reserved by the resident",
                    actor_id=owner.id,
                    created_at=created - timedelta(hours=3),
                )
            )
            continue
        logs.append(
            VisitorLog(
                org_id=org.id,
                visitor_id=visitor.id,
                action="checked_in",
                note="ID verified at the gate",
                actor_id=manager.id,
                created_at=visitor.checked_in_at or created,
            )
        )
        if visitor.checked_out_at is not None:
            logs.append(
                VisitorLog(
                    org_id=org.id,
                    visitor_id=visitor.id,
                    action="checked_out",
                    note="Gate pass returned",
                    actor_id=manager.id,
                    created_at=visitor.checked_out_at,
                )
            )
        if visitor.status == "denied":
            logs.append(
                VisitorLog(
                    org_id=org.id,
                    visitor_id=visitor.id,
                    action="denied",
                    note="No ID proof",
                    actor_id=manager.id,
                    created_at=created,
                )
            )
    db.add_all(logs)

    # --- notifications: a populated in-app inbox (Phase 6) -------------------
    now = datetime.utcnow()
    primary = tenants[0]
    overdue_invoice = db.scalars(
        select(Invoice)
        .where(Invoice.org_id == org.id, Invoice.tenant_id == primary.id)
        .order_by(Invoice.due_date)
    ).first()
    inbox = [
        Notification(
            org_id=org.id,
            user_id=primary.id,
            property_id=properties[0].id,
            kind="rent_due",
            title="Rent is due on the 10th",
            body=(
                f"Your {overdue_invoice.period} rent is due."
                if overdue_invoice is not None
                else "Your rent is due on the 10th."
            ),
            related_type="invoice",
            related_id=overdue_invoice.id if overdue_invoice is not None else None,
            sent_at=now - timedelta(days=2),
        ),
        Notification(
            org_id=org.id,
            user_id=primary.id,
            property_id=properties[0].id,
            kind="maintenance",
            title="Geyser repair scheduled",
            body="A technician will visit tomorrow between 10am and 12pm.",
            related_type="ticket",
            related_id=tickets[0].id,
            sent_at=now - timedelta(hours=9),
            read_at=now - timedelta(hours=6),
        ),
        Notification(
            org_id=org.id,
            user_id=primary.id,
            property_id=properties[0].id,
            kind="notice",
            title="Gate closes at 11pm from Monday",
            body="Night entry after 11pm needs the guard's permission.",
            sent_at=now - timedelta(days=1),
        ),
        Notification(
            org_id=org.id,
            user_id=primary.id,
            property_id=properties[0].id,
            kind="visitor",
            title="Visitor checked in",
            body="Your guest has been logged at the front desk.",
            sent_at=now - timedelta(hours=3),
        ),
        Notification(
            org_id=org.id,
            user_id=manager.id,
            property_id=properties[0].id,
            kind="rent_overdue",
            title="4 invoices are overdue",
            body="Open Billing to review the aging report.",
            sent_at=now - timedelta(hours=5),
        ),
        Notification(
            org_id=org.id,
            user_id=owner.id,
            kind="announcement",
            title="Monthly summary is ready",
            body="Income, expenses and occupancy for the last month.",
            sent_at=now - timedelta(days=3),
            read_at=now - timedelta(days=2),
        ),
    ]
    # --- staff: role-scoped access, attendance and an audit trail
    warden_user = User(
        org_id=org.id,
        email="warden2@pgms.dev",
        full_name="Divya Rao",
        phone="9000000002",
        password_hash=hash_password("staff123"),
        role="staff",
        is_active=True,
    )
    db.add(warden_user)
    db.flush()

    night_warden = StaffProfile(
        org_id=org.id,
        user_id=warden_user.id,
        property_id=properties[0].id,
        designation="Night warden",
        salary=24000,
        joined_on=today - timedelta(days=95),
        role="warden",
        responsibilities="Night rounds, gate duty",
        permissions=["maintenance.manage", "visitors.manage"],
        all_properties=False,
    )
    db.add(night_warden)
    db.flush()

    # Give the heritage staff explicit roles so the roster is not all "warden".
    cook_staff = db.scalar(
        select(StaffProfile).where(
            StaffProfile.org_id == org.id, StaffProfile.user_id == cook.id
        )
    )
    if cook_staff is not None:
        cook_staff.role = "cook"
        cook_staff.permissions = []
        cook_staff.all_properties = True

    # The seeded guard covers the second property only.
    guard_staff = db.scalar(
        select(StaffProfile).where(
            StaffProfile.org_id == org.id, StaffProfile.user_id == guard.id
        )
    )
    if guard_staff is not None:
        guard_staff.role = "guard"
        guard_staff.permissions = ["maintenance.manage", "visitors.manage"]
        guard_staff.all_properties = False
        db.add(
            StaffPropertyAccess(
                org_id=org.id,
                staff_id=guard_staff.id,
                property_id=properties[0].id,
                can_manage=True,
                note="Covers Sunrise on weekends",
            )
        )

    for offset, status_value in enumerate(("present", "present", "leave")):
        db.add(
            StaffAttendance(
                org_id=org.id,
                staff_id=night_warden.id,
                day=today - timedelta(days=offset),
                status=status_value,
                note="" if status_value == "present" else "Family function",
            )
        )

    trail = [
        ("post", "tenant", tenants[0].id),
        ("patch", "tenancy", tenancies[0].id),
        ("post", "payment", None),
        ("patch", "ticket", tickets[0].id),
        ("post", "visitor", visitors[0].id),
        ("post", "staff", night_warden.id),
    ]
    latest_payment = db.scalar(
        select(Payment.id).where(Payment.org_id == org.id).limit(1)
    )
    for offset, (action, entity_type, entity_id) in enumerate(trail):
        db.add(
            ActivityLog(
                org_id=org.id,
                user_id=owner.id,
                action=action,
                entity_type=entity_type,
                entity_id=latest_payment if entity_type == "payment" else entity_id,
                after={"seeded": True},
                ip="127.0.0.1",
                user_agent="seed/1.0",
                created_at=datetime.now() - timedelta(hours=offset * 5),
            )
        )

    for offset, agent in enumerate(
        ("Mozilla/5.0 (Macintosh)", "Dart/3.14 (dart:io)", "Mozilla/5.0 (iPhone)")
    ):
        db.add(
            RefreshSession(
                org_id=org.id,
                user_id=owner.id,
                token_hash=f"seed-session-{offset:04d}",
                ip="127.0.0.1",
                user_agent=agent,
                created_at=datetime.now() - timedelta(days=offset + 1),
                last_seen_at=datetime.now() - timedelta(hours=offset + 2),
            )
        )

    db.add_all(inbox)

    db.commit()
    print(f"Seeded demo org '{org.name}' — login {DEMO_EMAIL} / {DEMO_PASSWORD}")

def main() -> None:
    """Create any missing tables, then seed. Safe to run repeatedly."""
    Base.metadata.create_all(bind=engine)
    seed_if_empty()


if __name__ == "__main__":
    main()
