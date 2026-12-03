from __future__ import annotations

from fastapi import APIRouter, UploadFile

from app.api.deps import DbSession, StaffUser, scoped_org_id
from app.schemas import DocumentOut
from app.services import documents as document_service

router = APIRouter(tags=["documents"])

@router.get("/documents", response_model=list[DocumentOut])
def list_documents(
    db: DbSession,
    user: StaffUser,
    owner_type: str,
    owner_id: str,
) -> list[DocumentOut]:
    rows = document_service.for_owner(db, scoped_org_id(user), owner_type, owner_id)
    return [DocumentOut.model_validate(row) for row in rows]

@router.get("/documents/{document_id}", response_model=DocumentOut)
def get_document(document_id: str, db: DbSession, user: StaffUser) -> DocumentOut:
    return DocumentOut.model_validate(document_service.get(db, scoped_org_id(user), document_id))

@router.post("/documents", response_model=DocumentOut, status_code=201)
def upload_document(
    db: DbSession,
    user: StaffUser,
    file: UploadFile,
    owner_type: str,
    owner_id: str,
    kind: str = "",
) -> DocumentOut:
    doc = document_service.attach(
        db,
        org_id=scoped_org_id(user),
        owner_type=owner_type,
        owner_id=owner_id,
        kind=kind,
        upload=file,
        uploaded_by=user.id,
    )
    db.commit()
    db.refresh(doc)
    return DocumentOut.model_validate(doc)
