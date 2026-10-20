import os

# Must be set before the app (and its cached settings) is imported.
os.environ.update(
    {
        "APP_ENV": "test",
        "CLERK_ISSUER": "https://test.clerk.accounts.dev",
        "RAZORPAY_KEY_ID": "rzp_test_key",
        "RAZORPAY_KEY_SECRET": "test_secret",
        "RAZORPAY_WEBHOOK_SECRET": "test_webhook_secret",
        "SENTRY_DSN": "",
    }
)

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.core.security import CurrentUser, get_current_user  # noqa: E402
from app.main import app  # noqa: E402

TEST_USER = CurrentUser(id="user_test_123", session_id="sess_1", claims={"sub": "user_test_123"})


@pytest.fixture
def client():
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()


@pytest.fixture
def authed_client(client):
    app.dependency_overrides[get_current_user] = lambda: TEST_USER
    return client
