from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, Field


class Profile(BaseModel):
    id: str
    email: str | None = None
    full_name: str | None = None
    avatar_url: str | None = None
    role: Literal["artist", "patron", "admin"] = "patron"
    is_verified: bool = False


class Artist(BaseModel):
    id: UUID
    profile_id: str
    display_name: str
    bio: str | None = None
    city: str | None = None
    disciplines: list[str] = []
    hourly_rate_inr: int | None = None
    created_at: datetime


class ArtistPage(BaseModel):
    items: list[Artist]
    limit: int
    offset: int


class CreateOrderRequest(BaseModel):
    # TODO: derive the amount server-side from what is being bought; never trust the client.
    amount_paise: int = Field(ge=100, le=50_000_000)
    purpose: str = Field(min_length=1, max_length=64)
    artist_id: UUID | None = None


class OrderResponse(BaseModel):
    order_id: str
    amount_paise: int
    currency: str
    key_id: str


class VerifyPaymentRequest(BaseModel):
    razorpay_order_id: str
    razorpay_payment_id: str
    razorpay_signature: str


class AuthorizeUrlResponse(BaseModel):
    authorize_url: str
