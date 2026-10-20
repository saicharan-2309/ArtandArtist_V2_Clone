from typing import Annotated

import redis
from fastapi import Depends

from app.core.clients import get_redis, get_supabase
from app.core.config import get_settings
from app.services.digilocker import DigiLockerClient
from app.services.razorpay import RazorpayGateway
from app.services.repositories import (
    ArtistService,
    PaymentService,
    ProfileService,
    VerificationService,
)


def get_profile_service() -> ProfileService:
    return ProfileService(get_supabase())


def get_artist_service() -> ArtistService:
    return ArtistService(get_supabase())


def get_payment_service() -> PaymentService:
    return PaymentService(get_supabase())


def get_verification_service() -> VerificationService:
    return VerificationService(get_supabase())


def get_razorpay() -> RazorpayGateway:
    s = get_settings()
    return RazorpayGateway(
        s.razorpay_key_id,
        s.razorpay_key_secret.get_secret_value(),
        s.razorpay_webhook_secret.get_secret_value(),
    )


def get_digilocker() -> DigiLockerClient:
    s = get_settings()
    return DigiLockerClient(
        s.digilocker_base_url,
        s.digilocker_client_id,
        s.digilocker_client_secret.get_secret_value(),
        s.digilocker_redirect_uri,
    )


ProfileServiceDep = Annotated[ProfileService, Depends(get_profile_service)]
ArtistServiceDep = Annotated[ArtistService, Depends(get_artist_service)]
PaymentServiceDep = Annotated[PaymentService, Depends(get_payment_service)]
VerificationServiceDep = Annotated[VerificationService, Depends(get_verification_service)]
RazorpayDep = Annotated[RazorpayGateway, Depends(get_razorpay)]
DigiLockerDep = Annotated[DigiLockerClient, Depends(get_digilocker)]
RedisDep = Annotated[redis.Redis, Depends(get_redis)]
