import redis
from fastapi import APIRouter, HTTPException

from app.api.deps import RedisDep

router = APIRouter(tags=["health"])


@router.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@router.get("/health/ready")
def ready(cache: RedisDep) -> dict[str, str]:
    try:
        cache.ping()
    except redis.RedisError as exc:
        raise HTTPException(status_code=503, detail="redis unavailable") from exc
    return {"status": "ready"}
