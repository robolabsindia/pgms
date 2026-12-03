from __future__ import annotations

import shutil
import uuid
from pathlib import Path
from typing import Protocol

from fastapi import UploadFile

from app.core.config import get_settings
from app.core.errors import AppError

settings = get_settings()

ALLOWED_SUFFIXES = {".jpg", ".jpeg", ".png", ".webp", ".pdf"}
MAX_BYTES = 8 * 1024 * 1024


class StorageBackend(Protocol):
    def save(self, upload: UploadFile, folder: str) -> str: ...


class LocalStorage:
    """Disk-backed storage; swap for S3 by implementing the same protocol."""

    def __init__(self, root: str | Path) -> None:
        self.root = Path(root)
        self.root.mkdir(parents=True, exist_ok=True)

    def save(self, upload: UploadFile, folder: str) -> str:
        suffix = Path(upload.filename or "").suffix.lower()
        if suffix not in ALLOWED_SUFFIXES:
            raise AppError(f"Unsupported file type: {suffix or 'unknown'}")
        target_dir = self.root / folder
        target_dir.mkdir(parents=True, exist_ok=True)
        name = f"{uuid.uuid4().hex}{suffix}"
        target = target_dir / name
        with target.open("wb") as handle:
            shutil.copyfileobj(upload.file, handle)
        if target.stat().st_size > MAX_BYTES:
            target.unlink(missing_ok=True)
            raise AppError("File exceeds the 8 MB limit")
        return f"/uploads/{folder}/{name}"


storage: StorageBackend = LocalStorage(settings.upload_dir)
