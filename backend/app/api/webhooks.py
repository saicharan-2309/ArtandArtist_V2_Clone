import json
from typing import Annotated

from fastapi import APIRouter, Header, HTTPException, Request
from svix.webhooks import Webhook, WebhookVerificationError

from app.api.deps import RazorpayDep
from app.core.config import get_settings
from app.workers.tasks import process_razorpay_event, sync_clerk_user

router = APIRouter(tags=["webhooks"])


@router.post("/razorpay", status_code=202)
async def razorpay_webhook(
    request: Request,
    gateway: RazorpayDep,
    x_razorpay_signature: Annotated[str | None, Header()] = None,
) -> dict[str, bool]:
    body = await request.body()
    if not x_razorpay_signature or not gateway.verify_webhook_signature(body, x_razorpay_signature):
        raise HTTPException(status_code=400, detail="invalid signature")
    process_razorpay_event.delay(json.loads(body))
    return {"received": True}


@router.post("/clerk", status_code=202)
async def clerk_webhook(request: Request) -> dict[str, bool]:
    secret = get_settings().clerk_webhook_secret.get_secret_value()
    if not secret:
        raise HTTPException(status_code=503, detail="clerk webhook not configured")
    body = await request.body()
    try:
        event = Webhook(secret).verify(body, dict(request.headers))
    except WebhookVerificationError as exc:
        raise HTTPException(status_code=400, detail="invalid signature") from exc
    sync_clerk_user.delay(event["type"], event["data"])
    return {"received": True}
