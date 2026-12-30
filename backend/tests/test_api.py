import os
from datetime import datetime

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import delete, func, select
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

import main
from db.models import Advice, ParkingReport, Season, WaitReport
from db.seed import seed
from db.session import get_engine
from services import (
    advice_service, ai_service, parking_service, place_service, report_service,
    weather_service,
)
from services.crowd_service import estimate_crowd
from services.place_service import find_place

WEATHER = {"temperature": 18.0, "humidity": 80, "condition": "Clouds", "description": "few clouds"}
TEST_DB = os.getenv("TEST_DATABASE_URL")


@pytest.fixture(params=["file", "postgres"])
def client(request, monkeypatch):
    get_engine.cache_clear()
    advice_service._memory.clear()
    weather_service._cache.clear()
    report_service._cache.clear()
    report_service._recent.clear()
    parking_service._cache.clear()
    if request.param == "postgres":
        if not TEST_DB:
            pytest.skip("TEST_DATABASE_URL is not set")
        monkeypatch.setenv("DATABASE_URL", TEST_DB)
        seed(get_engine())
        assert seed(get_engine()) == 19  # running it twice must not duplicate rows
        with Session(get_engine()) as session, session.begin():
            assert session.scalar(select(func.count()).select_from(Season)) == 2
            session.execute(delete(Advice))
            session.execute(delete(WaitReport))
            session.execute(delete(ParkingReport))
    else:
        monkeypatch.delenv("DATABASE_URL", raising=False)
    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    monkeypatch.setattr(main, "get_weather", lambda city: WEATHER)
    monkeypatch.setattr(main, "get_forecast", lambda city: [])
    return TestClient(main.app)


def test_places(client):
    names = [p["name"] for p in client.get("/places").json()]
    assert len(names) == len(set(names)) == 19
    assert "Coaker's Walk" in names


@pytest.mark.parametrize("name", ["Coaker's walk", "COAKER\u2019S WALK", "coakers-walk"])
def test_name_variants_find_the_right_place(client, name):
    body = client.get("/tourism", params={"destination": name}).json()
    assert body["destination"] == "Coaker's Walk"
    assert body["crowd"]["source"] == "estimate"


def test_unknown_place_is_404(client):
    assert client.get("/tourism", params={"destination": "Paris"}).status_code == 404
    assert client.get("/crowd", params={"destination": "Paris"}).status_code == 404


def test_gemini_failure_still_returns_data(client, monkeypatch):
    def fail(*args):
        raise RuntimeError("invalid key")

    monkeypatch.setenv("GEMINI_API_KEY", "bad")
    monkeypatch.setattr(ai_service, "_ask_gemini", fail)
    response = client.get("/tourism", params={"destination": "Bryant Park"})
    assert response.status_code == 200
    assert response.json()["ai_source"] == "rules"
    assert response.json()["ai_recommendation"]


def test_weather_failure_is_503_and_hides_key(client, monkeypatch, caplog):
    def fail(*args, **kwargs):
        raise weather_service.requests.ConnectionError("url?appid=SECRET")

    monkeypatch.setattr(main, "get_weather", weather_service.get_weather)
    monkeypatch.setattr(weather_service.requests, "get", fail)
    response = client.get("/tourism", params={"destination": "Bryant Park"})
    assert response.status_code == 503
    assert "SECRET" not in response.text + caplog.text


def test_unreachable_database_is_503(client, monkeypatch):
    get_engine.cache_clear()
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:p@127.0.0.1:1/none")
    assert client.get("/places").status_code == 503
    get_engine.cache_clear()


def test_crowd_estimate_varies_sensibly():
    place = find_place("Guna Caves")
    ordinary, saturday = datetime(2027, 2, 10), datetime(2027, 2, 13)
    levels = {estimate_crowd(ordinary.replace(hour=h), place)["crowd_level"] for h in range(24)}
    assert {"Low", "Medium", "High"} <= levels
    assert estimate_crowd(saturday.replace(hour=22), place)["crowd_level"] == "Low"
    at = lambda day, **kw: estimate_crowd(day.replace(hour=9), place, **kw)["crowd_percentage"]
    new_year = datetime(2027, 1, 1)
    assert at(new_year) > at(saturday) > at(ordinary) > at(ordinary, condition="Rain")


def test_gemini_advice_is_reused(client, monkeypatch):
    calls = []

    def ask(*args):
        calls.append(args)
        return f"advice {len(calls)}"

    monkeypatch.setenv("GEMINI_API_KEY", "key")
    monkeypatch.setattr(ai_service, "_ask_gemini", ask)
    morning = datetime(2027, 2, 10, 9, tzinfo=main.ZoneInfo("Asia/Kolkata"))
    monkeypatch.setattr(main, "_local_now", lambda place: morning)

    def advice(name="Bryant Park"):
        body = client.get("/tourism", params={"destination": name}).json()
        assert body["ai_source"] == "gemini"
        return body["ai_recommendation"]

    assert advice() == advice() == "advice 1"
    assert advice("Guna Caves") == "advice 2"  # other places are separate

    advice_service._memory.clear()  # as after a restart
    in_postgres = bool(os.getenv("DATABASE_URL"))
    assert advice() == ("advice 1" if in_postgres else "advice 3")

    before = len(calls)
    monkeypatch.setattr(main, "_local_now", lambda place: morning.replace(hour=15))
    advice()
    assert len(calls) == before + 1  # new part of the day, new advice


def test_advice_knows_when_a_place_is_closed(client, monkeypatch):
    def tourism(hour):
        now = datetime(2027, 2, 10, hour, tzinfo=main.ZoneInfo("Asia/Kolkata"))
        monkeypatch.setattr(main, "_local_now", lambda place: now)
        return client.get("/tourism", params={"destination": "Bryant Park"}).json()

    night, noon = tourism(20), tourism(12)
    assert not night["open_now"] and "closed" in night["ai_recommendation"]
    assert noon["open_now"] and "closed" not in noon["ai_recommendation"]


def test_known_places_survive_a_database_outage(monkeypatch):
    results = [["places"], OperationalError("select", {}, Exception("down"))]

    def load():
        result = results.pop(0)
        if isinstance(result, Exception):
            raise result
        return result

    monkeypatch.setattr(place_service, "CACHE_SECONDS", -1)  # always expired
    cached = place_service._cached(load)
    assert cached() == cached() == ["places"]
    assert results == []
