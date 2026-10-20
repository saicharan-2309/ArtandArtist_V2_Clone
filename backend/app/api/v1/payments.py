from uuid import uuid4

import httpx
from fastapi import APIRouter, HTTPException

from app.api.deps import PaymentServiceDep, RazorpayDep
from app.core.security import CurrentUserDep
from app.schemas.models import CreateOrderRequest, OrderResponse, VerifyPaymentRequest

router = APIRouter(prefix="/payments", tags=["payments"])


@router.post("/orders", response_model=OrderResponse, status_code=201)
def create_order(
    body: CreateOrderRequest,
    user: CurrentUserDep,
    gateway: RazorpayDep,
    payments: PaymentServiceDep,
) -> OrderResponse:
    if not gateway.enabled:
        raise HTTPException(status_code=503, detail="payments not configured")
    notes = {"profile_id": user.id, "purpose": body.purpose}
    if body.artist_id:
        notes["artist_id"] = str(body.artist_id)
    try:
        order = gateway.create_order(body.amount_paise, f"rcpt_{uuid4().hex[:20]}", notes)
    except httpx.HTTPError as exc:
        raise HTTPException(status_code=502, detail="payment gateway error") from exc
    payments.record_order(user.id, order, body.purpose)
    return OrderResponse(
        order_id=order["id"],
        amount_paise=order["amount"],
        currency=order["currency"],
        key_id=gateway.key_id,
    )


@router.post("/verify")
def verify_payment(
    body: VerifyPaymentRequest,
    user: CurrentUserDep,
    gateway: RazorpayDep,
    payments: PaymentServiceDep,
) -> dict[str, str]:
    if not gateway.verify_payment_signature(
        body.razorpay_order_id, body.razorpay_payment_id, body.razorpay_signature
    ):
        raise HTTPException(status_code=400, detail="invalid payment signature")
    if not payments.mark_authorized(user.id, body.razorpay_order_id, body.razorpay_payment_id):
        raise HTTPException(status_code=404, detail="order not found")
    # Final state (captured/failed) arrives via the Razorpay webhook.
    return {"status": "authorized"}
