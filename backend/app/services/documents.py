from __future__ import annotations

from fastapi import UploadFile
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.errors import not_found
from app.models import Document
from app.services.storage import storage

# Owner types that may carry documents. Keeps the registry honest.
OWNER_TYPES = {
    "tenant",
    "tenancy",
    "payment",
    "expense",
    "ticket",
    "admission",
    "property",
    "staff",
    "visitor",
}

def attach(
    db: Session,
    *,
    org_id: str,
    owner_type: str,
    owner_id: str,
    kind: str,
    upload: UploadFile,
    uploaded_by: str | None = None,
) -> Document:
    """Store the file on disk and register it against its owner."""
    if owner_type not in OWNER_TYPES:
        raise not_found(f"Document owner type '{owner_type}'")
    url = storage.save(upload, folder=f"{owner_type}/{owner_id}")
    return register(
        db,
        org_id=org_id,
        owner_type=owner_type,
        owner_id=owner_id,
        kind=kind,
        filename=upload.filename or "",
        url=url,
        uploaded_by=uploaded_by,
    )

def register(
    db: Session,
    *,
    org_id: str,
    owner_type: str,
    owner_id: str,
    kind: str,
    filename: str,
    url: str,
    uploaded_by: str | None = None,
) -> Document:
    """Register an already-stored file. Used by flows that save the file themselves."""
    doc = Document(
        org_id=org_id,
        owner_type=owner_type,
        owner_id=owner_id,
        kind=kind,
        filename=filename,
        url=url,
        uploaded_by=uploaded_by,
    )
    db.add(doc)
    db.flush()
    return doc

def for_owner(db: Session, org_id: str, owner_type: str, owner_id: str) -> list[Document]:
    return list(
        db.scalars(
            select(Document)
            .where(
                Document.org_id == org_id,
                Document.owner_type == owner_type,
                Document.owner_id == owner_id,
            )
            .order_by(Document.created_at.desc())
        )
    )

def get(db: Session, org_id: str, document_id: str) -> Document:
    doc = db.get(Document, document_id)
    if doc is None or doc.org_id != org_id:
        raise not_found("Document")
    return doc
