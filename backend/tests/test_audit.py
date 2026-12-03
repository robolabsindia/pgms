from __future__ import annotations

from fastapi.testclient import TestClient
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import ActivityLog

def test_mutating_request_is_audited(
    client: TestClient, auth: dict, db: Session, property_id: str
) -> None:
    response = client.post(
        f"/api/v1/properties/{property_id}/rooms",
        headers=auth,
        json={"number": "AUD-1", "room_type": "single", "base_rent": 9000, "beds": [{"label": "AUD-1-A"}]},
    )
    assert response.status_code == 201, response.text

    rows = list(db.scalars(select(ActivityLog).where(ActivityLog.action == "post")))
    assert any(row.entity_type == "properties" for row in rows)
    assert any(row.user_id for row in rows)

def test_failed_request_is_not_audited(client: TestClient, auth: dict, db: Session) -> None:
    response = client.post("/api/v1/tenants", headers=auth, json={"full_name": ""})
    assert response.status_code == 422, response.text

    rows = list(db.scalars(select(ActivityLog).where(ActivityLog.entity_type == "tenants")))
    assert rows == []

def test_audit_never_stores_secrets(client: TestClient, db: Session) -> None:
    response = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Audit Stays",
            "full_name": "Owner Audit",
            "email": "audit@test.dev",
            "password": "secret123",
        },
    )
    assert response.status_code == 201, response.text

    rows = list(db.scalars(select(ActivityLog)))
    assert rows, "expected an audit row for registration"
    for row in rows:
        assert "secret123" not in str(row.before)
        assert "secret123" not in str(row.after)
