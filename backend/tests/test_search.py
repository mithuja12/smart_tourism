import pytest
from fastapi.testclient import TestClient

import main
from services import search_service

ITEM = {"display_name": "Hill Hotel, Lake Road, Kodaikanal", "lat": "10.23", "lon": "77.49"}
ASK = {"region": "kodaikanal", "q": "hill hotel"}


@pytest.fixture
def client(monkeypatch):
    search_service._cache.clear()
    monkeypatch.setattr(search_service, "GAP_SECONDS", 0)
    return TestClient(main.app)


def test_finds_hotels_near_the_town_once(client, monkeypatch):
    calls = []

    class Response:
        def raise_for_status(self): ...
        def json(self): return [ITEM]

    def get(url, params, **kwargs):
        calls.append(params)
        return Response()

    monkeypatch.setattr(search_service.requests, "get", get)
    expected = [{"name": "Hill Hotel", "address": "Lake Road, Kodaikanal", "lat": 10.23, "lon": 77.49}]
    assert client.get("/search", params=ASK).json() == expected
    assert client.get("/search", params={**ASK, "q": " HILL  Hotel "}).json() == expected
    assert len(calls) == 1
    west, north, east, south = map(float, calls[0]["viewbox"].split(","))
    assert west < 77.4937 < east and south < 10.2324 < north


def test_search_failure_is_503_and_not_remembered(client, monkeypatch):
    def fail(*args, **kwargs):
        raise search_service.requests.ConnectionError

    monkeypatch.setattr(search_service.requests, "get", fail)
    assert client.get("/search", params=ASK).status_code == 503
    assert not search_service._cache


def test_bad_searches_are_rejected(client):
    assert client.get("/search", params={**ASK, "q": "  a "}).status_code == 422
    assert client.get("/search", params={**ASK, "region": "paris"}).status_code == 404


def test_start_and_hours_change_the_plan(client):
    ask = {"region": "kodaikanal", "start_date": "2030-02-13", "days": 1}
    day = client.get("/plan", params={
        **ask, "start_lat": 10.30, "start_lon": 77.55, "day_start": "10:00", "day_end": "16:00",
    }).json()["days"][0]
    usual = client.get("/plan", params=ask).json()["days"][0]
    assert day["leave_at"] == "10:00" and day["back_by"] <= "16:00"
    assert day["stops"][0]["drive_minutes"] > usual["stops"][0]["drive_minutes"]


def test_lookup_suggests_names_then_the_map(client, monkeypatch):
    calls = []

    def request(query, lat, lon):
        calls.append(query)
        return [ITEM] if "hotel" in query else []

    monkeypatch.setattr(search_service, "_request", request)
    look = lambda q: client.get("/lookup", params={"region": "kodaikanal", "q": q}).json()
    assert look("briant park")["did_you_mean"][0] == "Bryant Park"
    assert look("piller")["did_you_mean"] == ["Pillar Rocks"]
    assert calls == []  # the map is not needed for a typo

    found = look("hill hotel")
    assert found["did_you_mean"] == []
    assert found["on_map"][0]["name"] == "Hill Hotel"
    assert found["on_map"][0]["nearest"] == "Bryant Park"
    assert found["on_map"][0]["nearest_km"] < 1
    assert look("Eiffel Tower") == {"did_you_mean": [], "on_map": []}
