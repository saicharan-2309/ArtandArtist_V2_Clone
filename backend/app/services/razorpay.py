"""Razorpay integration (integration-ready).

Flow: create order on the server -> app opens Razorpay checkout -> app posts the
signature back to /payments/verify -> Razorpay webhook (payment.captured) is the
source of truth for the final status.
"""

import hashlib
import hmac
from typing import Any

import httpx

API_BASE = "https://api.razorpay.com/v1"


def _hmac_sha256(secret: str, message: bytes) -> str:
    return hmac.new(secret.encode(), message, hashlib.sha256).hexdigest()


class RazorpayGateway:
    def __init__(self, key_id: str, key_secret: str, webhook_secret: str) -> None:
        self.key_id = key_id
        self._key_secret = key_secret
        self._webhook_secret = webhook_secret

    @property
    def enabled(self) -> bool:
        return bool(self.key_id and self._key_secret)

    def create_order(
        self, amount_paise: int, receipt: str, notes: dict[str, str], currency: str = "INR"
    ) -> dict[str, Any]:
        res = httpx.post(
            f"{API_BASE}/orders",
            auth=(self.key_id, self._key_secret),
            json={"amount": amount_paise, "currency": currency, "receipt": receipt, "notes": notes},
            timeout=15,
        )
        res.raise_for_status()
        return res.json()

    def verify_payment_signature(self, order_id: str, payment_id: str, signature: str) -> bool:
        if not self._key_secret:
            return False
        expected = _hmac_sha256(self._key_secret, f"{order_id}|{payment_id}".encode())
        return hmac.compare_digest(expected, signature)

    def verify_webhook_signature(self, body: bytes, signature: str) -> bool:
        if not self._webhook_secret:
            return False
        return hmac.compare_digest(_hmac_sha256(self._webhook_secret, body), signature)
