"""Thin data-access layer over Supabase (PostgREST)."""

from datetime import UTC, datetime
from typing import Any
from uuid import UUID

from supabase import Client


class ProfileService:
    def __init__(self, db: Client) -> None:
        self._db = db

    def get_or_create(self, user_id: str) -> dict[str, Any]:
        # Normally created by the Clerk webhook; this covers the race on first login.
        self._db.table("profiles").upsert(
            {"id": user_id}, on_conflict="id", ignore_duplicates=True
        ).execute()
        return self._db.table("profiles").select("*").eq("id", user_id).single().execute().data


class ArtistService:
    def __init__(self, db: Client) -> None:
        self._db = db

    def search(self, query: str, limit: int, offset: int) -> list[dict[str, Any]]:
        res = self._db.rpc(
            "search_artists", {"q": query, "max_results": limit, "skip": offset}
        ).execute()
        return res.data or []

    def get(self, artist_id: UUID) -> dict[str, Any] | None:
        res = (
            self._db.table("artists").select("*").eq("id", str(artist_id)).maybe_single().execute()
        )
        return res.data if res else None


class PaymentService:
    def __init__(self, db: Client) -> None:
        self._db = db

    def record_order(self, profile_id: str, order: dict[str, Any], purpose: str) -> None:
        self._db.table("payments").insert(
            {
                "profile_id": profile_id,
                "razorpay_order_id": order["id"],
                "amount_paise": order["amount"],
                "currency": order["currency"],
                "purpose": purpose,
                "status": "created",
            }
        ).execute()

    def mark_authorized(self, profile_id: str, order_id: str, payment_id: str) -> bool:
        res = (
            self._db.table("payments")
            .update({"status": "authorized", "razorpay_payment_id": payment_id})
            .eq("razorpay_order_id", order_id)
            .eq("profile_id", profile_id)
            .eq("status", "created")
            .execute()
        )
        return bool(res.data)

    def apply_gateway_status(self, order_id: str, payment_id: str, status: str) -> None:
        self._db.table("payments").update({"status": status, "razorpay_payment_id": payment_id}).eq(
            "razorpay_order_id", order_id
        ).execute()


class VerificationService:
    def __init__(self, db: Client) -> None:
        self._db = db

    def mark_verified(self, profile_id: str, provider: str, details: dict[str, Any]) -> None:
        # Data minimisation (DPDP Act): store only what is needed to prove verification.
        now = datetime.now(UTC).isoformat()
        self._db.table("verifications").upsert(
            {
                "profile_id": profile_id,
                "provider": provider,
                "status": "verified",
                "reference_id": details.get("digilockerid"),
                "verified_name": details.get("name"),
                "verified_at": now,
            },
            on_conflict="profile_id,provider",
        ).execute()
        self._db.table("profiles").update({"is_verified": True, "verified_at": now}).eq(
            "id", profile_id
        ).execute()
