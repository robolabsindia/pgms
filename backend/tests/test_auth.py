from __future__ import annotations

from fastapi.testclient import TestClient


def test_register_login_and_me(client: TestClient) -> None:
    register = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Acme PG",
            "full_name": "Owner",
            "email": "owner@acme.dev",
            "password": "secret123",
        },
    )
    assert register.status_code == 201
    body = register.json()
    assert body["user"]["role"] == "owner"
    assert body["tokens"]["access_token"]

    login = client.post(
        "/api/v1/auth/login", json={"email": "owner@acme.dev", "password": "secret123"}
    )
    assert login.status_code == 200

    me = client.get(
        "/api/v1/auth/me",
        headers={"Authorization": f"Bearer {login.json()['tokens']['access_token']}"},
    )
    assert me.status_code == 200
    assert me.json()["email"] == "owner@acme.dev"


def test_duplicate_email_rejected(client: TestClient) -> None:
    payload = {
        "org_name": "Acme PG",
        "full_name": "Owner",
        "email": "dup@acme.dev",
        "password": "secret123",
    }
    assert client.post("/api/v1/auth/register", json=payload).status_code == 201
    assert client.post("/api/v1/auth/register", json=payload).status_code == 409


def test_bad_password_rejected(client: TestClient, owner: dict) -> None:
    response = client.post(
        "/api/v1/auth/login", json={"email": "owner@test.dev", "password": "wrong"}
    )
    assert response.status_code == 401


def test_refresh_rotates_tokens(client: TestClient) -> None:
    register = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Acme PG",
            "full_name": "Owner",
            "email": "refresh@acme.dev",
            "password": "secret123",
        },
    )
    refresh_token = register.json()["tokens"]["refresh_token"]
    refreshed = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_token})
    assert refreshed.status_code == 200
    assert refreshed.json()["access_token"]


def test_missing_token_is_401(client: TestClient) -> None:
    assert client.get("/api/v1/properties").status_code == 401
