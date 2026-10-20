from typing import Any

from app.core.clients import get_supabase
from app.services.repositories import PaymentService
from app.workers.celery_app import celery_app

_RETRY = {"autoretry_for": (Exception,), "retry_backoff": True, "max_retries": 5}

_RAZORPAY_STATUS = {
    "payment.authorized": "authorized",
    "payment.captured": "captured",
    "payment.failed": "failed",
}


def profile_from_clerk(data: dict[str, Any]) -> dict[str, Any]:
    primary_id = data.get("primary_email_address_id")
    email = next(
        (e["email_address"] for e in data.get("email_addresses", []) if e.get("id") == primary_id),
        None,
    )
    full_name = " ".join(p for p in (data.get("first_name"), data.get("last_name")) if p) or None
    return {
        "id": data["id"],
        "email": email,
        "full_name": full_name,
        "avatar_url": data.get("image_url"),
    }


@celery_app.task(name="clerk.sync_user", **_RETRY)
def sync_clerk_user(event_type: str, data: dict[str, Any]) -> None:
    profiles = get_supabase().table("profiles")
    if event_type in ("user.created", "user.updated"):
        profiles.upsert(profile_from_clerk(data), on_conflict="id").execute()
    elif event_type == "user.deleted":
        profiles.delete().eq("id", data["id"]).execute()


@celery_app.task(name="razorpay.process_event", **_RETRY)
def process_razorpay_event(event: dict[str, Any]) -> None:
    status = _RAZORPAY_STATUS.get(event.get("event", ""))
    if status is None:
        return
    payment = event["payload"]["payment"]["entity"]
    PaymentService(get_supabase()).apply_gateway_status(payment["order_id"], payment["id"], status)


@celery_app.task(name="artworks.generate_thumbnail", **_RETRY)
def generate_artwork_thumbnail(artwork_id: str, storage_path: str) -> None:
    # TODO: download from Supabase Storage, resize (e.g. Pillow), upload to thumbnails/.
    raise NotImplementedError
