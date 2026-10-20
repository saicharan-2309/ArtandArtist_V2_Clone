import json
import secrets

import httpx
import sentry_sdk
from fastapi import APIRouter, HTTPException
from fastapi.responses import RedirectResponse

from app.api.deps import DigiLockerDep, RedisDep, VerificationServiceDep
from app.core.config import get_settings
from app.core.security import CurrentUserDep
from app.schemas.models import AuthorizeUrlResponse

router = APIRouter(prefix="/verification", tags=["verification"])

_STATE_TTL_SECONDS = 600


def _state_key(state: str) -> str:
    return f"digilocker:state:{state}"


@router.get("/digilocker/authorize", response_model=AuthorizeUrlResponse)
def digilocker_authorize(
    user: CurrentUserDep, digilocker: DigiLockerDep, cache: RedisDep
) -> AuthorizeUrlResponse:
    if not digilocker.enabled:
        raise HTTPException(status_code=503, detail="digilocker not configured")
    state = secrets.token_urlsafe(24)
    verifier, challenge = digilocker.new_pkce_pair()
    cache.set(
        _state_key(state),
        json.dumps({"user_id": user.id, "verifier": verifier}),
        ex=_STATE_TTL_SECONDS,
    )
    return AuthorizeUrlResponse(authorize_url=digilocker.build_authorize_url(state, challenge))


@router.get("/digilocker/callback", include_in_schema=False)
def digilocker_callback(
    digilocker: DigiLockerDep,
    cache: RedisDep,
    verifications: VerificationServiceDep,
    code: str | None = None,
    state: str | None = None,
    error: str | None = None,
) -> RedirectResponse:
    """Browser redirect target; sends the user back into the app via deep link."""
    deep_link = get_settings().app_deep_link

    def back(status: str) -> RedirectResponse:
        return RedirectResponse(f"{deep_link}?status={status}", status_code=302)

    if error or not code or not state:
        return back("cancelled")
    raw = cache.getdel(_state_key(state))
    if raw is None:
        return back("expired")
    pending = json.loads(raw)
    try:
        tokens = digilocker.exchange_code(code, pending["verifier"])
        details = digilocker.fetch_user_details(tokens["access_token"])
    except (httpx.HTTPError, KeyError) as exc:
        sentry_sdk.capture_exception(exc)
        return back("failed")
    verifications.mark_verified(pending["user_id"], "digilocker", details)
    return back("success")
