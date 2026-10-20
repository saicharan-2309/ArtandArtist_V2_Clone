"""Clerk session-token verification.

The mobile app sends the Clerk session JWT as `Authorization: Bearer <token>`.
We verify it against Clerk's JWKS; the `sub` claim is the Clerk user id, which is
also the primary key of `public.profiles` in Supabase.
"""

from functools import lru_cache
from typing import Annotated, Any

import jwt
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel

from app.core.config import get_settings

_bearer = HTTPBearer(auto_error=False)


class CurrentUser(BaseModel):
    id: str
    session_id: str | None = None
    claims: dict[str, Any]


@lru_cache
def get_jwks_client() -> jwt.PyJWKClient:
    return jwt.PyJWKClient(get_settings().clerk_jwks_url, cache_keys=True, lifespan=3600)


def verify_clerk_token(token: str) -> dict[str, Any]:
    settings = get_settings()
    signing_key = get_jwks_client().get_signing_key_from_jwt(token)
    claims = jwt.decode(
        token,
        signing_key.key,
        algorithms=["RS256"],
        issuer=settings.clerk_issuer,
        options={"require": ["exp", "iat", "iss", "sub"]},
        leeway=5,
    )
    azp = claims.get("azp")
    if settings.clerk_authorized_parties and azp not in settings.clerk_authorized_parties:
        raise jwt.InvalidTokenError("Unauthorized party")
    return claims


def get_current_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> CurrentUser:
    unauthorized = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid or missing bearer token",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise unauthorized
    try:
        claims = verify_clerk_token(credentials.credentials)
    except jwt.PyJWTError as exc:
        raise unauthorized from exc
    return CurrentUser(id=claims["sub"], session_id=claims.get("sid"), claims=claims)


CurrentUserDep = Annotated[CurrentUser, Depends(get_current_user)]
