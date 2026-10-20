from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api import health, webhooks
from app.api.v1.router import api_router
from app.core.config import get_settings
from app.core.observability import init_sentry


def create_app() -> FastAPI:
    settings = get_settings()
    init_sentry(settings)

    is_prod = settings.app_env == "prod"
    app = FastAPI(
        title="Artonym API",
        version="0.1.0",
        docs_url=None if is_prod else "/docs",
        redoc_url=None,
        openapi_url=None if is_prod else "/openapi.json",
    )
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    app.include_router(health.router)
    app.include_router(webhooks.router, prefix="/webhooks")
    app.include_router(api_router, prefix=settings.api_v1_prefix)
    return app


app = create_app()
