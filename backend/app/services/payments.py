from __future__ import annotations

from typing import Protocol

from app.core.errors import AppError


class PaymentGateway(Protocol):
    def charge(self, amount: float, reference: str) -> str: ...


class MockGateway:
    """Simulated gateway. Replace with Razorpay/Stripe behind the same protocol."""

    def charge(self, amount: float, reference: str) -> str:
        if amount <= 0:
            raise AppError("Charge amount must be positive")
        return f"MOCKPAY-{reference[:10].upper()}"


gateway: PaymentGateway = MockGateway()
