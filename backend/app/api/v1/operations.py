from __future__ import annotations

from datetime import date, datetime, time

from fastapi import APIRouter, Query, UploadFile
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.api.deps import AdminUser, CurrentUser, DbSession, StaffUser, scoped_org_id
from app.core.errors import AppError, conflict, forbidden, not_found
from app.db.base import utcnow
from app.models import (
    Bed,
    MaintenanceActivity,
    MealPlan,
    MealResponse,
    Notice,
    Property,
    Room,
    Tenancy,
    Ticket,
    TicketComment,
    User,
)
from app.schemas import (
    MealHeadcountOut,
    MealPlanCreate,
    MealPlanOut,
    MealPlanUpdate,
    MealResponseOut,
    MaintenanceActivityCreate,
    MaintenanceActivityOut,
    MealRsvpCreate,
    NoticeCreate,
    NoticeOut,
    NoticePublishResult,
    NoticeUpdate,
    TicketCommentCreate,
    TicketCommentOut,
    TicketCreate,
    TicketOut,
    TicketUpdate,
)
from app.services import notifications as notifications_service
from app.services.storage import storage

router = APIRouter(tags=["operations"])


def _ticket_out(db: Session, ticket: Ticket) -> TicketOut:
    out = TicketOut.model_validate(ticket)
    raiser = db.get(User, ticket.raised_by)
    out.raised_by_name = raiser.full_name if raiser else None
    if ticket.assigned_to:
        assignee = db.get(User, ticket.assigned_to)
        out.assigned_to_name = assignee.full_name if assignee else None
    if ticket.room_id:
        room = db.get(Room, ticket.room_id)
        out.room_number = room.number if room else None
    out.comments = []
    for comment in ticket.comments:
        item = TicketCommentOut.model_validate(comment)
        author = db.get(User, comment.author_id)
        item.author_name = author.full_name if author else None
        out.comments.append(item)
    return out


@router.get("/tickets", response_model=list[TicketOut])
def list_tickets(
    db: DbSession,
    user: StaffUser,
    property_id: str | None = None,
    status: str | None = None,
) -> list[TicketOut]:
    stmt = select(Ticket).where(Ticket.org_id == scoped_org_id(user))
    if property_id:
        stmt = stmt.where(Ticket.property_id == property_id)
    if status:
        stmt = stmt.where(Ticket.status == status)
    tickets = db.scalars(stmt.order_by(Ticket.created_at.desc())).all()
    return [_ticket_out(db, t) for t in tickets]


@router.post("/tickets", response_model=TicketOut, status_code=201)
def create_ticket(payload: TicketCreate, db: DbSession, user: CurrentUser) -> TicketOut:
    if user.role == "tenant":
        tenancy = db.scalar(
            select(Tenancy).where(Tenancy.tenant_id == user.id, Tenancy.status == "active")
        )
        if tenancy is None:
            raise AppError("You need an active tenancy to raise a ticket")
        property_id = tenancy.property_id
        bed = db.get(Bed, tenancy.bed_id)
        room_id = bed.room_id if bed else None
    else:
        property_id = payload.property_id
        room_id = payload.room_id
        prop = db.get(Property, property_id)
        if prop is None or prop.org_id != scoped_org_id(user):
            raise not_found("Property")

    ticket = Ticket(
        org_id=user.org_id or "",
        property_id=property_id,
        room_id=room_id,
        raised_by=user.id,
        title=payload.title,
        description=payload.description,
        category=payload.category,
        priority=payload.priority,
    )
    db.add(ticket)
    db.commit()
    db.refresh(ticket)
    return _ticket_out(db, ticket)


@router.get("/tickets/{ticket_id}", response_model=TicketOut)
def get_ticket(ticket_id: str, db: DbSession, user: CurrentUser) -> TicketOut:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None:
        raise not_found("Ticket")
    if user.role == "tenant" and ticket.raised_by != user.id:
        raise not_found("Ticket")
    if user.role != "tenant" and ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    return _ticket_out(db, ticket)


@router.patch("/tickets/{ticket_id}", response_model=TicketOut)
def update_ticket(
    ticket_id: str, payload: TicketUpdate, db: DbSession, user: StaffUser
) -> TicketOut:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None or ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    data = payload.model_dump(exclude_unset=True)
    if "status" in data:
        ticket.status = data["status"]
        ticket.resolved_at = utcnow() if data["status"] in {"resolved", "closed"} else None
    if "assigned_to" in data:
        ticket.assigned_to = data["assigned_to"]
    if "priority" in data:
        ticket.priority = data["priority"]
    if "cost" in data:
        ticket.cost = data["cost"]
    if "resolution_notes" in data:
        ticket.resolution_notes = data["resolution_notes"]
    if "sla_due_at" in data:
        ticket.sla_due_at = data["sla_due_at"]

    if data.get("status") in {"in_progress", "resolved", "closed"}:
        notifications_service.notify(
            db,
            org_id=ticket.org_id,
            user_ids=[ticket.raised_by],
            kind="maintenance",
            title=f"Ticket {ticket.status.replace('_', ' ')}: {ticket.title}"[:160],
            body=ticket.resolution_notes or f"Your request is now {ticket.status.replace('_', ' ')}.",
            property_id=ticket.property_id,
            related_type="ticket",
            related_id=ticket.id,
        )

    db.commit()
    db.refresh(ticket)
    return _ticket_out(db, ticket)


def _activity_out(db: Session, row: MaintenanceActivity) -> MaintenanceActivityOut:
    out = MaintenanceActivityOut.model_validate(row)
    if row.staff_id:
        staff = db.get(User, row.staff_id)
        out.staff_name = staff.full_name if staff else None
    return out


@router.get("/tickets/{ticket_id}/activities", response_model=list[MaintenanceActivityOut])
def list_activities(ticket_id: str, db: DbSession, user: CurrentUser) -> list[MaintenanceActivityOut]:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None:
        raise not_found("Ticket")
    if user.role == "tenant" and ticket.raised_by != user.id:
        raise not_found("Ticket")
    if user.role != "tenant" and ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    rows = db.scalars(
        select(MaintenanceActivity)
        .where(MaintenanceActivity.ticket_id == ticket.id)
        .order_by(MaintenanceActivity.occurred_at)
    ).all()
    return [_activity_out(db, row) for row in rows]


@router.post(
    "/tickets/{ticket_id}/activities", response_model=MaintenanceActivityOut, status_code=201
)
def add_activity(
    ticket_id: str,
    payload: MaintenanceActivityCreate,
    db: DbSession,
    user: StaffUser,
) -> MaintenanceActivityOut:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None or ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    row = MaintenanceActivity(
        org_id=ticket.org_id,
        ticket_id=ticket.id,
        staff_id=payload.staff_id or user.id,
        action=payload.action,
        notes=payload.notes,
        cost=payload.cost,
        occurred_at=payload.occurred_at or utcnow(),
    )
    db.add(row)
    # Rolling cost: the ticket total tracks every logged activity.
    if payload.cost:
        ticket.cost = round(ticket.cost + payload.cost, 2)
    db.commit()
    db.refresh(row)
    return _activity_out(db, row)


@router.delete("/tickets/{ticket_id}/activities/{activity_id}", status_code=204)
def delete_activity(
    ticket_id: str, activity_id: str, db: DbSession, user: StaffUser
) -> None:
    row = db.get(MaintenanceActivity, activity_id)
    if row is None or row.ticket_id != ticket_id or row.org_id != scoped_org_id(user):
        raise not_found("Maintenance activity")
    ticket = db.get(Ticket, ticket_id)
    if ticket is not None and row.cost:
        ticket.cost = round(max(ticket.cost - row.cost, 0.0), 2)
    db.delete(row)
    db.commit()


@router.post("/tickets/{ticket_id}/comments", response_model=TicketCommentOut, status_code=201)
def add_comment(
    ticket_id: str, payload: TicketCommentCreate, db: DbSession, user: CurrentUser
) -> TicketCommentOut:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None:
        raise not_found("Ticket")
    if user.role == "tenant" and ticket.raised_by != user.id:
        raise not_found("Ticket")
    if user.role != "tenant" and ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    comment = TicketComment(ticket_id=ticket.id, author_id=user.id, body=payload.body)
    db.add(comment)
    db.commit()
    db.refresh(comment)
    out = TicketCommentOut.model_validate(comment)
    out.author_name = user.full_name
    return out


@router.post("/tickets/{ticket_id}/photo", response_model=TicketOut)
def upload_ticket_photo(
    ticket_id: str, db: DbSession, user: CurrentUser, file: UploadFile | None = None
) -> TicketOut:
    ticket = db.get(Ticket, ticket_id)
    if ticket is None:
        raise not_found("Ticket")
    if user.role == "tenant" and ticket.raised_by != user.id:
        raise not_found("Ticket")
    if user.role != "tenant" and ticket.org_id != scoped_org_id(user):
        raise not_found("Ticket")
    if file is None:
        raise AppError("A file is required")
    ticket.photo_url = storage.save(file, f"tickets/{ticket.org_id}")
    db.commit()
    db.refresh(ticket)
    return _ticket_out(db, ticket)


@router.get("/me/tickets", response_model=list[TicketOut])
def my_tickets(db: DbSession, user: CurrentUser) -> list[TicketOut]:
    tickets = db.scalars(
        select(Ticket).where(Ticket.raised_by == user.id).order_by(Ticket.created_at.desc())
    ).all()
    return [_ticket_out(db, t) for t in tickets]


def _notice_out(db: Session, notice: Notice) -> NoticeOut:
    out = NoticeOut.model_validate(notice)
    prop = db.get(Property, notice.property_id)
    out.property_name = prop.name if prop else None
    if notice.audience == "tenant":
        user = db.get(User, notice.audience_id) if notice.audience_id else None
        out.audience_label = user.full_name if user else "One resident"
    elif notice.audience == "room":
        room = db.get(Room, notice.audience_id) if notice.audience_id else None
        out.audience_label = f"Room {room.number}" if room else "One room"
    elif notice.audience == "all":
        out.audience_label = "Everyone"
    else:
        out.audience_label = "Whole property"
    return out


@router.get("/notices", response_model=list[NoticeOut])
def list_notices(
    db: DbSession,
    user: CurrentUser,
    property_id: str | None = None,
    kind: str | None = None,
    include_expired: bool = False,
) -> list[NoticeOut]:
    if user.role == "tenant":
        tenancy = db.scalar(
            select(Tenancy).where(Tenancy.tenant_id == user.id, Tenancy.status.in_(["active", "notice"]))
        )
        if tenancy is None:
            return []
        rows = notifications_service.visible_notices(db, tenancy.org_id, tenancy.property_id, user.id)
    else:
        stmt = select(Notice).where(Notice.org_id == scoped_org_id(user))
        if property_id:
            stmt = stmt.where(Notice.property_id == property_id)
        if kind:
            stmt = stmt.where(Notice.kind == kind)
        if not include_expired:
            now = utcnow()
            stmt = stmt.where((Notice.expires_at.is_(None)) | (Notice.expires_at > now))
        rows = list(
            db.scalars(stmt.order_by(Notice.pinned.desc(), Notice.published_at.desc())).all()
        )
    return [_notice_out(db, n) for n in rows]


@router.post("/notices", response_model=NoticePublishResult, status_code=201)
def create_notice(payload: NoticeCreate, db: DbSession, user: AdminUser) -> NoticePublishResult:
    org_id = scoped_org_id(user)
    prop = db.get(Property, payload.property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")

    data = payload.model_dump(exclude={"notify"})
    if data["audience"] in ("all", "property"):
        data["audience_id"] = None
    elif data["audience"] in ("room", "tenant") and not data["audience_id"]:
        raise AppError("audience_id is required for room and tenant notices", 400)

    notice = Notice(org_id=org_id, created_by=user.id, **data)
    db.add(notice)
    db.flush()

    notified = 0
    if payload.notify:
        notified = len(notifications_service.publish_notice(db, notice))

    db.commit()
    db.refresh(notice)
    return NoticePublishResult(notice=_notice_out(db, notice), notified=notified)


@router.get("/notices/{notice_id}", response_model=NoticeOut)
def get_notice(notice_id: str, db: DbSession, user: CurrentUser) -> NoticeOut:
    notice = db.get(Notice, notice_id)
    if notice is None or notice.org_id != scoped_org_id(user):
        raise not_found("Notice")
    return _notice_out(db, notice)


@router.patch("/notices/{notice_id}", response_model=NoticeOut)
def update_notice(
    notice_id: str, payload: NoticeUpdate, db: DbSession, user: AdminUser
) -> NoticeOut:
    notice = db.get(Notice, notice_id)
    if notice is None or notice.org_id != scoped_org_id(user):
        raise not_found("Notice")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(notice, key, value)
    if notice.audience in ("all", "property"):
        notice.audience_id = None
    db.commit()
    db.refresh(notice)
    return _notice_out(db, notice)


@router.post("/notices/{notice_id}/publish", response_model=NoticePublishResult)
def publish_notice(notice_id: str, db: DbSession, user: AdminUser) -> NoticePublishResult:
    """Fan an already-saved draft out to the inbox of its audience."""
    notice = db.get(Notice, notice_id)
    if notice is None or notice.org_id != scoped_org_id(user):
        raise not_found("Notice")
    if notice.publish_at is not None and notice.publish_at > utcnow():
        raise conflict("Notice is scheduled for a future publish time")
    rows = notifications_service.publish_notice(db, notice)
    db.commit()
    db.refresh(notice)
    return NoticePublishResult(notice=_notice_out(db, notice), notified=len(rows))


@router.delete("/notices/{notice_id}", status_code=204)
def delete_notice(notice_id: str, db: DbSession, user: AdminUser) -> None:
    notice = db.get(Notice, notice_id)
    if notice is None or notice.org_id != scoped_org_id(user):
        raise not_found("Notice")
    db.delete(notice)
    db.commit()


# ---------- meals ----------
def _meal_counts(db: Session, meal_ids: list[str]) -> dict[str, dict[str, int]]:
    if not meal_ids:
        return {}
    rows = db.execute(
        select(MealResponse.meal_id, MealResponse.status, func.count())
        .where(MealResponse.meal_id.in_(meal_ids))
        .group_by(MealResponse.meal_id, MealResponse.status)
    ).all()
    counts: dict[str, dict[str, int]] = {}
    for meal_id, status, total in rows:
        counts.setdefault(meal_id, {})[status] = total
    return counts


def _my_responses(db: Session, meal_ids: list[str], user: User) -> dict[str, MealResponse]:
    if not meal_ids or user.role != "tenant":
        return {}
    rows = db.scalars(
        select(MealResponse).where(
            MealResponse.meal_id.in_(meal_ids), MealResponse.tenant_id == user.id
        )
    ).all()
    return {row.meal_id: row for row in rows}


def _tenant_totals(db: Session, property_ids: set[str]) -> dict[str, int]:
    if not property_ids:
        return {}
    rows = db.execute(
        select(Tenancy.property_id, func.count())
        .where(Tenancy.property_id.in_(property_ids), Tenancy.status == "active")
        .group_by(Tenancy.property_id)
    ).all()
    return {property_id: total for property_id, total in rows}


def _meals_out(db: Session, meals: list[MealPlan], user: User) -> list[MealPlanOut]:
    ids = [meal.id for meal in meals]
    counts = _meal_counts(db, ids)
    mine = _my_responses(db, ids, user)
    totals = _tenant_totals(db, {meal.property_id for meal in meals})
    results: list[MealPlanOut] = []
    for meal in meals:
        out = MealPlanOut.model_validate(meal)
        bucket = counts.get(meal.id, {})
        out.joining_count = bucket.get("joining", 0)
        out.skipping_count = bucket.get("skipping", 0)
        out.total_tenants = totals.get(meal.property_id, 0)
        response = mine.get(meal.id)
        out.my_response = MealResponseOut.model_validate(response) if response else None
        results.append(out)
    return results


def _active_tenancy(db: Session, user: User) -> Tenancy | None:
    return db.scalar(
        select(Tenancy).where(Tenancy.tenant_id == user.id, Tenancy.status == "active")
    )


@router.get("/meals/headcount", response_model=list[MealHeadcountOut])
def meal_headcount(
    db: DbSession,
    user: StaffUser,
    day: date | None = None,
    property_id: str | None = None,
) -> list[MealHeadcountOut]:
    target = day or date.today()
    stmt = select(MealPlan).where(
        MealPlan.org_id == scoped_org_id(user), MealPlan.served_on == target
    )
    if property_id:
        stmt = stmt.where(MealPlan.property_id == property_id)
    meals = db.scalars(stmt.order_by(MealPlan.serves_at, MealPlan.meal_type)).all()
    counts = _meal_counts(db, [meal.id for meal in meals])
    totals = _tenant_totals(db, {meal.property_id for meal in meals})
    results: list[MealHeadcountOut] = []
    for meal in meals:
        bucket = counts.get(meal.id, {})
        joining = bucket.get("joining", 0)
        skipping = bucket.get("skipping", 0)
        expected = totals.get(meal.property_id, 0)
        results.append(
            MealHeadcountOut(
                meal_id=meal.id,
                meal_type=meal.meal_type,
                title=meal.title,
                serves_at=meal.serves_at,
                joining=joining,
                skipping=skipping,
                no_response=max(expected - joining - skipping, 0),
            )
        )
    return results


# Wall-clock serving times default by meal type when the planner leaves the
# field blank. Meals use local time (the same clock as date.today()).
DEFAULT_SERVES_AT = {"breakfast": "08:00", "lunch": "13:00", "dinner": "20:00"}


def _meal_now() -> datetime:
    return datetime.now()


def _meal_serving_at(served_on: date, serves_at: str | None, meal_type: str) -> datetime:
    wall_clock = (serves_at or "").strip() or DEFAULT_SERVES_AT.get(meal_type, "23:59")
    return datetime.combine(served_on, time.fromisoformat(wall_clock))


def _reject_past_meal(served_on: date, serves_at: str | None, meal_type: str) -> None:
    """Reject meals whose serving time has already passed."""
    if _meal_serving_at(served_on, serves_at, meal_type) < _meal_now():
        raise conflict("Cannot plan a meal for a past serving time")


@router.get("/meals", response_model=list[MealPlanOut])
def list_meals(
    db: DbSession,
    user: CurrentUser,
    property_id: str | None = None,
    from_date: date | None = Query(default=None, alias="from"),
    to: date | None = None,
) -> list[MealPlanOut]:
    stmt = select(MealPlan)
    if user.role == "tenant":
        tenancy = _active_tenancy(db, user)
        if tenancy is None:
            return []
        stmt = stmt.where(
            MealPlan.property_id == tenancy.property_id, MealPlan.is_published.is_(True)
        )
        if from_date is None:
            stmt = stmt.where(MealPlan.served_on >= date.today())
    else:
        stmt = stmt.where(MealPlan.org_id == scoped_org_id(user))
        if property_id:
            stmt = stmt.where(MealPlan.property_id == property_id)
    if from_date:
        stmt = stmt.where(MealPlan.served_on >= from_date)
    if to:
        stmt = stmt.where(MealPlan.served_on <= to)
    meals = db.scalars(stmt.order_by(MealPlan.served_on, MealPlan.serves_at)).all()
    return _meals_out(db, list(meals), user)


@router.get("/meals/{meal_id}", response_model=MealPlanOut)
def get_meal(meal_id: str, db: DbSession, user: CurrentUser) -> MealPlanOut:
    meal = db.get(MealPlan, meal_id)
    if meal is None:
        raise not_found("Meal")
    if user.role == "tenant":
        tenancy = _active_tenancy(db, user)
        if tenancy is None or tenancy.property_id != meal.property_id or not meal.is_published:
            raise not_found("Meal")
    elif meal.org_id != scoped_org_id(user):
        raise not_found("Meal")
    return _meals_out(db, [meal], user)[0]


@router.post("/meals", response_model=MealPlanOut, status_code=201)
def create_meal(payload: MealPlanCreate, db: DbSession, user: AdminUser) -> MealPlanOut:
    org_id = scoped_org_id(user)
    prop = db.get(Property, payload.property_id)
    if prop is None or prop.org_id != org_id:
        raise not_found("Property")
    _reject_past_meal(payload.served_on, payload.serves_at, payload.meal_type)
    clash = db.scalar(
        select(MealPlan).where(
            MealPlan.property_id == payload.property_id,
            MealPlan.served_on == payload.served_on,
            MealPlan.meal_type == payload.meal_type,
        )
    )
    if clash:
        raise conflict(f"{payload.meal_type.title()} is already planned for {payload.served_on}")
    meal = MealPlan(org_id=org_id, created_by=user.id, **payload.model_dump())
    db.add(meal)
    db.commit()
    db.refresh(meal)
    return _meals_out(db, [meal], user)[0]


@router.patch("/meals/{meal_id}", response_model=MealPlanOut)
def update_meal(
    meal_id: str, payload: MealPlanUpdate, db: DbSession, user: AdminUser
) -> MealPlanOut:
    meal = db.get(MealPlan, meal_id)
    if meal is None or meal.org_id != scoped_org_id(user):
        raise not_found("Meal")
    changes = payload.model_dump(exclude_unset=True)
    served_on = changes.get("served_on", meal.served_on)
    meal_type = changes.get("meal_type", meal.meal_type)
    serves_at = changes.get("serves_at", meal.serves_at)
    if any(key in changes for key in ("served_on", "meal_type", "serves_at")):
        _reject_past_meal(served_on, serves_at, meal_type)
    if served_on != meal.served_on or meal_type != meal.meal_type:
        clash = db.scalar(
            select(MealPlan).where(
                MealPlan.property_id == meal.property_id,
                MealPlan.served_on == served_on,
                MealPlan.meal_type == meal_type,
                MealPlan.id != meal.id,
            )
        )
        if clash:
            raise conflict(f"{meal_type.title()} is already planned for {served_on}")
    for key, value in changes.items():
        setattr(meal, key, value)
    db.commit()
    db.refresh(meal)
    return _meals_out(db, [meal], user)[0]


@router.delete("/meals/{meal_id}", status_code=204)
def delete_meal(meal_id: str, db: DbSession, user: AdminUser) -> None:
    meal = db.get(MealPlan, meal_id)
    if meal is None or meal.org_id != scoped_org_id(user):
        raise not_found("Meal")
    db.delete(meal)
    db.commit()


@router.put("/meals/{meal_id}/rsvp", response_model=MealPlanOut)
def rsvp_meal(
    meal_id: str, payload: MealRsvpCreate, db: DbSession, user: CurrentUser
) -> MealPlanOut:
    if user.role != "tenant":
        raise forbidden("Only residents can respond to a meal")
    meal = db.get(MealPlan, meal_id)
    if meal is None:
        raise not_found("Meal")
    tenancy = _active_tenancy(db, user)
    if tenancy is None or tenancy.property_id != meal.property_id or not meal.is_published:
        raise not_found("Meal")
    if meal.rsvp_deadline and utcnow() > meal.rsvp_deadline:
        raise conflict("RSVP for this meal has closed")
    existing = db.scalar(
        select(MealResponse).where(
            MealResponse.meal_id == meal_id, MealResponse.tenant_id == user.id
        )
    )
    if existing:
        existing.status = payload.status
        existing.note = payload.note
        existing.updated_at = utcnow()
    else:
        db.add(
            MealResponse(
                org_id=meal.org_id,
                meal_id=meal_id,
                tenant_id=user.id,
                status=payload.status,
                note=payload.note,
            )
        )
    db.commit()
    db.refresh(meal)
    return _meals_out(db, [meal], user)[0]


@router.delete("/meals/{meal_id}/rsvp", status_code=204)
def clear_rsvp(meal_id: str, db: DbSession, user: CurrentUser) -> None:
    if user.role != "tenant":
        raise forbidden("Only residents can respond to a meal")
    existing = db.scalar(
        select(MealResponse).where(
            MealResponse.meal_id == meal_id, MealResponse.tenant_id == user.id
        )
    )
    if existing is None:
        raise not_found("Response")
    db.delete(existing)
    db.commit()


@router.get("/meals/{meal_id}/responses", response_model=list[MealResponseOut])
def meal_responses(meal_id: str, db: DbSession, user: StaffUser) -> list[MealResponseOut]:
    meal = db.get(MealPlan, meal_id)
    if meal is None or meal.org_id != scoped_org_id(user):
        raise not_found("Meal")
    rows = db.scalars(
        select(MealResponse)
        .where(MealResponse.meal_id == meal_id)
        .order_by(MealResponse.updated_at.desc())
    ).all()
    results: list[MealResponseOut] = []
    for row in rows:
        out = MealResponseOut.model_validate(row)
        account = db.get(User, row.tenant_id)
        if account:
            out.tenant_name = account.full_name
        results.append(out)
    return results
