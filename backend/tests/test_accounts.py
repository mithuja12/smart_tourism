import os
import time

import jwt
import pytest
from cryptography.hazmat.primitives.asymmetric import ec
from sqlalchemy import delete
from sqlalchemy.orm import Session

from db.models import Favourite, SavedTrip
from db.session import get_engine
from services import account_service, auth_service
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

URL = "https://project.supabase.co"
KEY = ec.generate_private_key(ec.SECP256R1())


def headers(user="ann", key=KEY, algorithm="ES256", **changes):
    claims = {
        "sub": user, "aud": "authenticated", "iss": f"{URL}/auth/v1",
        "exp": time.time() + 60, **changes,
    }
    claims = {k: v for k, v in claims.items() if v is not None}
    return {"Authorization": "Bearer " + jwt.encode(claims, key, algorithm)}


@pytest.fixture
def api(client, monkeypatch):  # noqa: F811
    if not os.getenv("DATABASE_URL"):
        pytest.skip("needs Postgres")
    monkeypatch.setenv("SUPABASE_URL", URL)
    monkeypatch.setattr(auth_service, "_signing_key", lambda url, token: KEY.public_key())
    with Session(get_engine()) as session, session.begin():
        session.execute(delete(SavedTrip))
        session.execute(delete(Favourite))
    return client


def test_only_valid_tokens_are_accepted(api):
    get = lambda **kw: api.get("/me/trips", **kw).status_code
    assert get(headers=headers()) == 200
    assert get() == 401
    other = ec.generate_private_key(ec.SECP256R1())
    bad = [
        headers(key=other),
        headers(key="x" * 40, algorithm="HS256"),
        headers(key=None, algorithm="none"),
        headers(exp=time.time() - 60),
        headers(exp=None),
        headers(aud="anon"),
        headers(iss="https://evil.example/auth/v1"),
        {"Authorization": "Bearer nonsense"},
    ]
    assert [get(headers=h) for h in bad] == [401] * len(bad)


def test_trips_belong_to_one_user(api, monkeypatch):
    trip = {"title": "New Year", "plan": {"days": [{"stops": []}]}}
    saved = api.post("/me/trips", json=trip, headers=headers())
    assert saved.status_code == 201
    path = f'/me/trips/{saved.json()["id"]}'

    mine = api.get("/me/trips", headers=headers()).json()
    assert [(t["title"], t["plan"]) for t in mine] == [("New Year", trip["plan"])]
    assert api.get("/me/trips", headers=headers("bob")).json() == []
    assert api.delete(path, headers=headers("bob")).status_code == 404

    monkeypatch.setattr(account_service, "MAX_TRIPS", 1)
    assert api.post("/me/trips", json=trip, headers=headers()).status_code == 409
    assert api.post("/me/trips", json=trip, headers=headers("bob")).status_code == 201
    big = {"title": "x", "plan": {"a": "x" * 100_001}}
    assert api.post("/me/trips", json=big, headers=headers("eve")).status_code == 413

    assert api.delete(path, headers=headers()).status_code == 204
    assert api.get("/me/trips", headers=headers()).json() == []


def test_favourites(api):
    path = "/me/favourites/bryant-park"
    assert api.put(path, headers=headers()).status_code == 204
    assert api.put(path, headers=headers()).status_code == 204  # twice is fine
    assert api.get("/me/favourites", headers=headers()).json() == ["bryant-park"]
    assert api.get("/me/favourites", headers=headers("bob")).json() == []
    assert api.put("/me/favourites/nowhere", headers=headers()).status_code == 404
    assert api.delete(path, headers=headers()).status_code == 204
    assert api.get("/me/favourites", headers=headers()).json() == []


def test_accounts_can_be_switched_off(client, monkeypatch):  # noqa: F811
    assert client.get("/me/trips", headers=headers()).status_code == 503
