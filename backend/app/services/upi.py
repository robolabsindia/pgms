from __future__ import annotations

import base64
import io
from urllib.parse import urlencode

import segno

from app.core.config import get_settings

settings = get_settings()

def upi_intent(vpa: str, name: str, amount: float, note: str) -> str:
    """Build a UPI deep link (NPCI spec) — the QR is just this string encoded."""
    query = urlencode(
        {
            "pa": vpa,
            "pn": name,
            "am": f"{amount:.2f}",
            "cu": "INR",
            "tn": note,
        }
    )
    return f"upi://pay?{query}"

def qr_svg(payload: str, scale: int = 4) -> str:
    """Inline SVG so the Flutter client can render it without a raster dependency."""
    return segno.make_qr(payload, error="m").svg_inline(scale=scale, dark="#000000", light=None)

def qr_png_data_uri(payload: str, scale: int = 8, border: int = 2) -> str:
    """Raster data URI for clients without an SVG decoder."""
    buffer = io.BytesIO()
    segno.make_qr(payload, error="m").save(
        buffer, kind="png", scale=scale, border=border
    )
    encoded = base64.b64encode(buffer.getvalue()).decode("ascii")
    return f"data:image/png;base64,{encoded}"


def payee() -> tuple[str, str]:
    return settings.upi_vpa, settings.upi_payee_name
