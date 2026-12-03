from __future__ import annotations

import os
import tempfile
from collections.abc import Iterator
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import Session, sessionmaker

TMP_DIR = tempfile.mkdtemp(prefix="pgms-test-")
os.environ["PGMS_DATABASE_URL"] = f"sqlite:///{Path(TMP_DIR) / 'test.db'}"
os.environ["PGMS_UPLOAD_DIR"] = str(Path(TMP_DIR) / "uploads")
os.environ["PGMS_SECRET_KEY"] = "test-secret"

from app.db.base import Base  # noqa: E402
from app.db.session import get_db  # noqa: E402
from app.main import app  # noqa: E402

engine = create_engine(os.environ["PGMS_DATABASE_URL"], connect_args={"check_same_thread": False})
TestingSession = sessionmaker(bind=engine, autoflush=False, expire_on_commit=False)


@pytest.fixture(autouse=True)
def _schema() -> Iterator[None]:
    Base.metadata.drop_all(bind=engine)
    Base.metadata.create_all(bind=engine)
    yield


@pytest.fixture
def db() -> Iterator[Session]:
    session = TestingSession()
    try:
        yield session
    finally:
        session.close()


@pytest.fixture
def client() -> Iterator[TestClient]:
    def override() -> Iterator[Session]:
        session = TestingSession()
        try:
            yield session
        finally:
            session.close()

    app.dependency_overrides[get_db] = override
    with TestClient(app) as test_client:
        yield test_client
    app.dependency_overrides.clear()


@pytest.fixture
def owner(client: TestClient) -> dict:
    response = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Test Stays",
            "full_name": "Owner One",
            "email": "owner@test.dev",
            "password": "secret123",
        },
    )
    assert response.status_code == 201, response.text
    body = response.json()
    return {"token": body["tokens"]["access_token"], "org_id": body["user"]["org_id"]}


@pytest.fixture
def auth(owner: dict) -> dict[str, str]:
    return {"Authorization": f"Bearer {owner['token']}"}


@pytest.fixture
def make_property(client: TestClient, auth: dict):
    """Factory so later phases can create properties with custom payloads."""

    def _make(name: str = "Sunrise", **overrides) -> str:
        payload = {"name": name, "city": "Bengaluru", "late_fee_flat": 100, "fine_grace_days": 0}
        payload.update(overrides)
        response = client.post("/api/v1/properties", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()["id"]

    return _make


@pytest.fixture
def property_id(make_property) -> str:
    return make_property()


@pytest.fixture
def second_property_id(make_property) -> str:
    return make_property("Lakeview")


@pytest.fixture
def make_room(client: TestClient, auth: dict):
    """Factory so later phases can create rooms with custom payloads."""

    def _make(property: str, number: str = "101", beds: list[str] | None = None, **overrides) -> dict:
        payload = {
            "number": number,
            "room_type": "shared",
            "base_rent": 10000,
            "beds": [{"label": label} for label in (beds or [f"{number}-A", f"{number}-B"])],
        }
        payload.update(overrides)
        response = client.post(f"/api/v1/properties/{property}/rooms", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()

    return _make


@pytest.fixture
def room(make_room, property_id: str) -> dict:
    return make_room(property_id)


@pytest.fixture
def make_tenant(client: TestClient, auth: dict):
    """Factory so later phases can create tenants with custom payloads."""

    def _make(full_name: str = "Tenant One", email: str = "tenant@test.dev", **overrides) -> dict:
        payload = {"full_name": full_name, "email": email, "phone": "999"}
        payload.update(overrides)
        response = client.post("/api/v1/tenants", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()

    return _make


@pytest.fixture
def tenant(make_tenant) -> dict:
    return make_tenant()


@pytest.fixture
def make_building(client: TestClient, auth: dict):
    """Factory for buildings; available once the building endpoints land."""

    def _make(property: str, name: str = "Block A", code: str = "A", **overrides) -> dict:
        payload = {"name": name, "code": code, "floors": 3}
        payload.update(overrides)
        response = client.post(f"/api/v1/properties/{property}/buildings", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()

    return _make


@pytest.fixture
def make_visitor(client: TestClient, auth: dict):
    """Factory for visitors; available once the visitor endpoints land."""

    def _make(property: str, tenant_id: str, name: str = "Guest One", **overrides) -> dict:
        payload = {"property_id": property, "tenant_id": tenant_id, "full_name": name, "phone": "900"}
        payload.update(overrides)
        response = client.post("/api/v1/visitors/check-in", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()

    return _make


@pytest.fixture
def make_rent_rule(client: TestClient, auth: dict):
    """Factory for rent rules; available once the rent-rule endpoints land."""

    def _make(property: str, amount: float = 10000, **overrides) -> dict:
        payload = {"amount": amount, "effective_from": "2026-01-01"}
        payload.update(overrides)
        response = client.post(f"/api/v1/properties/{property}/rent-rules", headers=auth, json=payload)
        assert response.status_code == 201, response.text
        return response.json()

    return _make
