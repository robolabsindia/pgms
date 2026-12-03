from __future__ import annotations

from fastapi import HTTPException, status


class AppError(HTTPException):
    def __init__(self, detail: str, status_code: int = status.HTTP_400_BAD_REQUEST) -> None:
        super().__init__(status_code=status_code, detail=detail)


def not_found(what: str) -> AppError:
    return AppError(f"{what} not found", status.HTTP_404_NOT_FOUND)


def forbidden(detail: str = "You do not have access to this resource") -> AppError:
    return AppError(detail, status.HTTP_403_FORBIDDEN)


def conflict(detail: str) -> AppError:
    return AppError(detail, status.HTTP_409_CONFLICT)
