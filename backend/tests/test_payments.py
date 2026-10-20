import hashlib
import hmac
import json

from app.services.razorpay import RazorpayGateway
from app.workers import tasks

gateway = RazorpayGateway("rzp_test_key", "test_secret", "test_webhook_secret")


def _sign(secret: str, msg: bytes) -> str:
    return hmac.new(secret.encode(), msg, hashlib.sha256).hexdigest()


def test_payment_signature_roundtrip():
    sig = _sign("test_secret", b"order_1|pay_1")
    assert gateway.verify_payment_signature("order_1", "pay_1", sig)
    assert not gateway.verify_payment_signature("order_1", "pay_2", sig)


def test_webhook_rejects_bad_signature(client):
    res = client.post("/webhooks/razorpay", content=b"{}", headers={"X-Razorpay-Signature": "nope"})
    assert res.status_code == 400


def test_webhook_enqueues_valid_event(client, monkeypatch):
    queued = []
    monkeypatch.setattr(tasks.process_razorpay_event, "delay", queued.append)
    body = json.dumps({"event": "payment.captured"}).encode()
    res = client.post(
        "/webhooks/razorpay",
        content=body,
        headers={"X-Razorpay-Signature": _sign("test_webhook_secret", body)},
    )
    assert res.status_code == 202
    assert queued == [{"event": "payment.captured"}]


def test_profile_from_clerk_picks_primary_email():
    profile = tasks.profile_from_clerk(
        {
            "id": "user_1",
            "first_name": "Meera",
            "last_name": None,
            "primary_email_address_id": "e2",
            "email_addresses": [
                {"id": "e1", "email_address": "old@example.com"},
                {"id": "e2", "email_address": "meera@example.com"},
            ],
        }
    )
    assert profile["email"] == "meera@example.com"
    assert profile["full_name"] == "Meera"
