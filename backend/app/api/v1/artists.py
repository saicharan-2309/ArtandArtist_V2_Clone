from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, HTTPException, Query

from app.api.deps import ArtistServiceDep
from app.schemas.models import Artist, ArtistPage

router = APIRouter(prefix="/artists", tags=["artists"])


@router.get("", response_model=ArtistPage)
def search_artists(
    artists: ArtistServiceDep,
    q: Annotated[str, Query(max_length=100)] = "",
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
    offset: Annotated[int, Query(ge=0)] = 0,
) -> ArtistPage:
    rows = artists.search(q.strip(), limit, offset)
    return ArtistPage(items=[Artist.model_validate(r) for r in rows], limit=limit, offset=offset)


@router.get("/{artist_id}", response_model=Artist)
def get_artist(artist_id: UUID, artists: ArtistServiceDep) -> Artist:
    row = artists.get(artist_id)
    if row is None:
        raise HTTPException(status_code=404, detail="artist not found")
    return Artist.model_validate(row)
