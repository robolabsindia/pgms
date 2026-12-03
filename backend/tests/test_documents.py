from __future__ import annotations

from fastapi.testclient import TestClient

def test_upload_and_list_documents(client: TestClient, auth: dict, tenant: dict) -> None:
    response = client.post(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "tenant", "owner_id": tenant["id"], "kind": "kyc"},
        files={"file": ("aadhaar.pdf", b"%PDF-1.4 fake", "application/pdf")},
    )
    assert response.status_code == 201, response.text
    body = response.json()
    assert body["owner_type"] == "tenant"
    assert body["kind"] == "kyc"
    assert body["url"].startswith("/uploads/tenant/")

    listed = client.get(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "tenant", "owner_id": tenant["id"]},
    )
    assert listed.status_code == 200, listed.text
    assert [row["id"] for row in listed.json()] == [body["id"]]

def test_upload_rejects_unknown_owner_type(client: TestClient, auth: dict, tenant: dict) -> None:
    response = client.post(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "spaceship", "owner_id": tenant["id"]},
        files={"file": ("a.pdf", b"%PDF-1.4 fake", "application/pdf")},
    )
    assert response.status_code == 404, response.text

def test_upload_rejects_unsupported_suffix(client: TestClient, auth: dict, tenant: dict) -> None:
    response = client.post(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "tenant", "owner_id": tenant["id"]},
        files={"file": ("notes.exe", b"MZ", "application/octet-stream")},
    )
    assert response.status_code == 400, response.text

def test_documents_are_org_scoped(client: TestClient, auth: dict, tenant: dict) -> None:
    created = client.post(
        "/api/v1/documents",
        headers=auth,
        params={"owner_type": "tenant", "owner_id": tenant["id"]},
        files={"file": ("a.pdf", b"%PDF-1.4 fake", "application/pdf")},
    )
    assert created.status_code == 201, created.text

    other = client.post(
        "/api/v1/auth/register",
        json={
            "org_name": "Other Stays",
            "full_name": "Owner Two",
            "email": "other@test.dev",
            "password": "secret123",
        },
    )
    assert other.status_code == 201, other.text
    other_auth = {"Authorization": f"Bearer {other.json()['tokens']['access_token']}"}

    response = client.get(f"/api/v1/documents/{created.json()['id']}", headers=other_auth)
    assert response.status_code == 404, response.text
