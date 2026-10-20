from functools import lru_cache
from typing import Literal

from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_env: Literal["dev", "test", "staging", "prod"] = "dev"
    api_v1_prefix: str = "/api/v1"
    cors_origins: list[str] = ["*"]

    # Supabase. The service role key bypasses RLS, so every query must be scoped to the caller.
    supabase_url: str = ""
    supabase_service_role_key: SecretStr = SecretStr("")

    # Clerk
    clerk_issuer: str = ""
    clerk_authorized_parties: list[str] = []
    clerk_webhook_secret: SecretStr = SecretStr("")

    redis_url: str = "redis://localhost:6379/0"

    sentry_dsn: str = ""
    sentry_traces_sample_rate: float = 0.1

    # Razorpay
    razorpay_key_id: str = ""
    razorpay_key_secret: SecretStr = SecretStr("")
    razorpay_webhook_secret: SecretStr = SecretStr("")

    # DigiLocker. Endpoint paths must be confirmed against the partner docs you receive.
    digilocker_client_id: str = ""
    digilocker_client_secret: SecretStr = SecretStr("")
    digilocker_redirect_uri: str = ""
    digilocker_base_url: str = "https://digilocker.meripehchaan.gov.in/public/oauth2"
    app_deep_link: str = "artonym://verification/complete"

    @property
    def clerk_jwks_url(self) -> str:
        return f"{self.clerk_issuer.rstrip('/')}/.well-known/jwks.json"


@lru_cache
def get_settings() -> Settings:
    return Settings()
