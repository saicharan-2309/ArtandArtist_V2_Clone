import time
from types import SimpleNamespace

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import rsa

from app.core import security

ISSUER = "https://test.clerk.accounts.dev"


@pytest.fixture
def rsa_key(monkeypatch):
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    fake_jwks = SimpleNamespace(
        get_signing_key_from_jwt=lambda _token: SimpleNamespace(key=key.public_key())
    )
    monkeypatch.setattr(security, "get_jwks_client", lambda: fake_jwks)
    return key


def _token(key, **overrides):
    now = int(time.time())
    claims = {"sub": "user_abc", "sid": "sess_1", "iss": ISSUER, "iat": now, "exp": now + 60}
    claims.update(overrides)
    return jwt.encode(claims, key, algorithm="RS256")


def test_missing_token_is_rejected(client):
    assert client.get("/api/v1/me").status_code == 401


def test_valid_token_is_accepted(rsa_key):
    claims = security.verify_clerk_token(_token(rsa_key))
    assert claims["sub"] == "user_abc"


def test_expired_token_is_rejected(rsa_key):
    with pytest.raises(jwt.ExpiredSignatureError):
        security.verify_clerk_token(_token(rsa_key, exp=int(time.time()) - 60))


def test_wrong_issuer_is_rejected(rsa_key):
    with pytest.raises(jwt.InvalidIssuerError):
        security.verify_clerk_token(_token(rsa_key, iss="https://evil.example"))
