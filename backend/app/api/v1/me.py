from fastapi import APIRouter

from app.api.deps import ProfileServiceDep
from app.core.security import CurrentUserDep
from app.schemas.models import Profile

router = APIRouter(prefix="/me", tags=["me"])


@router.get("", response_model=Profile)
def read_me(user: CurrentUserDep, profiles: ProfileServiceDep) -> Profile:
    return Profile.model_validate(profiles.get_or_create(user.id))
