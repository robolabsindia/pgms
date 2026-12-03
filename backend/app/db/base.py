from __future__ import annotations

import uuid
from datetime import date, datetime, time, timedelta, timezone

from sqlalchemy.orm import DeclarativeBase


def new_id() -> str:
    return uuid.uuid4().hex


def utcnow() -> datetime:
    """Naive UTC timestamp so SQLite and Postgres compare consistently."""
    return datetime.now(timezone.utc).replace(tzinfo=None)


LOCAL_UTC_OFFSET = timedelta(hours=5, minutes=30)  # IST


def utc_day_window(day: date) -> tuple[datetime, datetime]:
    """Half-open UTC window covering ``day`` in the operator's local timezone.

    Instant columns (``sent_at``, ``checked_in_at``, ``created_at``) store naive UTC,
    but operators think in local calendar days. Compare those columns against this
    window rather than combining a local date with UTC instants.
    """
    start = datetime.combine(day, time.min) - LOCAL_UTC_OFFSET
    return start, start + timedelta(days=1)


class Base(DeclarativeBase):
    pass
