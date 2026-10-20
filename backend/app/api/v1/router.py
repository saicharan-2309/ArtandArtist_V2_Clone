from fastapi import APIRouter

from app.api.v1 import artists, me, payments, verification

api_router = APIRouter()
api_router.include_router(me.router)
api_router.include_router(artists.router)
api_router.include_router(payments.router)
api_router.include_router(verification.router)
