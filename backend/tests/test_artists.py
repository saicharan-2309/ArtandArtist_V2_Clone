from app.api.deps import get_artist_service
from app.main import app

ARTIST = {
    "id": "6f1c2a7e-0d7c-4a8e-9a43-2a1d0c9b7e11",
    "profile_id": "user_1",
    "display_name": "Meera Iyer",
    "bio": "Tanjore painting",
    "city": "Chennai",
    "disciplines": ["painting"],
    "hourly_rate_inr": 1500,
    "created_at": "2026-10-01T10:00:00Z",
}


class FakeArtistService:
    def __init__(self):
        self.last_search = None

    def search(self, query, limit, offset):
        self.last_search = (query, limit, offset)
        return [ARTIST]

    def get(self, artist_id):
        return ARTIST if str(artist_id) == ARTIST["id"] else None


def test_search_artists(client):
    fake = FakeArtistService()
    app.dependency_overrides[get_artist_service] = lambda: fake
    res = client.get("/api/v1/artists", params={"q": " tanjore ", "limit": 5})
    assert res.status_code == 200
    assert res.json()["items"][0]["display_name"] == "Meera Iyer"
    assert fake.last_search == ("tanjore", 5, 0)


def test_get_artist_not_found(client):
    app.dependency_overrides[get_artist_service] = FakeArtistService
    res = client.get("/api/v1/artists/00000000-0000-0000-0000-000000000000")
    assert res.status_code == 404


def test_limit_is_bounded(client):
    app.dependency_overrides[get_artist_service] = FakeArtistService
    assert client.get("/api/v1/artists", params={"limit": 500}).status_code == 422
