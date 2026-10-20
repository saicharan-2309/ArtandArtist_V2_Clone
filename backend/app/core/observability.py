import sentry_sdk

from app.core.config import Settings


def init_sentry(settings: Settings) -> None:
    """FastAPI and Celery integrations are enabled automatically when installed."""
    if not settings.sentry_dsn:
        return
    sentry_sdk.init(
        dsn=settings.sentry_dsn,
        environment=settings.app_env,
        traces_sample_rate=settings.sentry_traces_sample_rate,
        send_default_pii=False,
    )
