"""DigiLocker OAuth 2.0 + PKCE client (integration-ready).

DigiLocker access requires partner onboarding (via MeitY / an API Setu partner).
Endpoint paths and response fields below follow the public OAuth docs; confirm them
against the specification you receive with your credentials before going live.
"""

import base64
import hashlib
import secrets
from typing import Any
from urllib.parse import urlencode

import httpx


class DigiLockerClient:
    def __init__(
        self, base_url: str, client_id: str, client_secret: str, redirect_uri: str
    ) -> None:
        self._base_url = base_url.rstrip("/")
        self._client_id = client_id
        self._client_secret = client_secret
        self._redirect_uri = redirect_uri

    @property
    def enabled(self) -> bool:
        return bool(self._client_id and self._client_secret and self._redirect_uri)

    @staticmethod
    def new_pkce_pair() -> tuple[str, str]:
        verifier = secrets.token_urlsafe(64)
        digest = hashlib.sha256(verifier.encode()).digest()
        challenge = base64.urlsafe_b64encode(digest).rstrip(b"=").decode()
        return verifier, challenge

    def build_authorize_url(self, state: str, code_challenge: str) -> str:
        params = {
            "response_type": "code",
            "client_id": self._client_id,
            "redirect_uri": self._redirect_uri,
            "state": state,
            "code_challenge": code_challenge,
            "code_challenge_method": "S256",
        }
        return f"{self._base_url}/1/authorize?{urlencode(params)}"

    def exchange_code(self, code: str, code_verifier: str) -> dict[str, Any]:
        res = httpx.post(
            f"{self._base_url}/1/token",
            data={
                "grant_type": "authorization_code",
                "code": code,
                "client_id": self._client_id,
                "client_secret": self._client_secret,
                "redirect_uri": self._redirect_uri,
                "code_verifier": code_verifier,
            },
            timeout=20,
        )
        res.raise_for_status()
        return res.json()

    def fetch_user_details(self, access_token: str) -> dict[str, Any]:
        # TODO: confirm path/fields (e.g. digilockerid, name, dob, eaadhaar) with partner docs.
        res = httpx.get(
            f"{self._base_url}/1/user",
            headers={"Authorization": f"Bearer {access_token}"},
            timeout=20,
        )
        res.raise_for_status()
        return res.json()
