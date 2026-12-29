from datetime import datetime

import pytest

import main
from services.crowd_service import estimate_crowd
from services.outlook_service import better_hour, hourly_outlook
from services.place_service import find_place, list_places
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

DAY = datetime(2027, 2, 10, tzinfo=main.ZoneInfo("Asia/Kolkata"))


def test_outlook_covers_opening_hours_and_looks_ahead():
    park = find_place("Bryant Park")  # 09:00 to 18:00
    morning = hourly_outlook(park, DAY.replace(hour=7))
    assert morning["day"] == "today"
    assert [h["hour"] for h in morning["hours"]] == list(range(9, 18))
    afternoon = hourly_outlook(park, DAY.replace(hour=15))
    assert afternoon["current_hour"] == 15
    assert afternoon["best"]["hour"] >= 15  # not an hour that has passed
    for hour in (18, 23):
        assert hourly_outlook(park, DAY.replace(hour=hour))["day"] == "tomorrow"


@pytest.mark.parametrize("hour", range(24))
def test_every_place_has_an_outlook_at_every_hour(hour):
    for place in list_places():
        assert hourly_outlook(place, DAY.replace(hour=hour, minute=45))["best"]


def test_now_lists_all_places_even_without_weather(client, monkeypatch):  # noqa: F811
    monkeypatch.setattr(main, "_local_now", lambda place: DAY.replace(hour=12))
    body = client.get("/now", params={"region": "kodaikanal"}).json()
    assert len(body["places"]) == 19
    assert body["weather"]["temperature"] == 18.0
    park = next(p for p in body["places"] if p["slug"] == "bryant-park")
    assert park["open_now"] and park["wait_minutes"] and park["crowd_level"]

    def fail(city):
        raise main.WeatherError("down")

    monkeypatch.setattr(main, "get_weather", fail)
    body = client.get("/now", params={"region": "kodaikanal"}).json()
    assert body["weather"] is None and len(body["places"]) == 19
    assert client.get("/now", params={"region": "paris"}).status_code == 404


def _better(name, when, forecast=()):
    place = find_place(name)
    return better_hour(place, when, estimate_crowd(when, place), forecast)


def test_a_busy_place_gets_a_better_hour_with_time_for_the_visit():
    saturday = DAY.replace(day=13, hour=16)
    for name in ("Kodaikanal Lake", "Bryant Park", "Coaker's Walk"):
        place, found = find_place(name), _better(name, saturday)
        assert found["saves_minutes"] >= 10
        stay = found["wait_minutes"] + place["visit_minutes"]
        hours, minutes = map(int, place["closes"].split(":"))
        assert found["hour"] * 60 + stay <= hours * 60 + minutes
        assert found["day"] == "tomorrow" or found["hour"] > 16


def test_no_better_hour_when_quiet():
    assert _better("Kodaikanal Lake", DAY.replace(hour=7)) is None


def test_rain_is_never_suggested_as_the_better_hour():
    noon = DAY.replace(day=13, hour=11)
    rain = {"temperature": 15, "humidity": 90, "condition": "Rain", "description": "rain"}
    midnight = noon.replace(hour=0)
    all_wet = [(midnight.timestamp() + n * 10800, rain) for n in range(16)]
    assert _better("Kodaikanal Lake", noon, all_wet) is None


def test_better_hour_is_served(client, monkeypatch):  # noqa: F811
    monkeypatch.setattr(main, "_local_now", lambda place: DAY.replace(day=13, hour=11))
    listed = client.get("/now", params={"region": "kodaikanal"}).json()["places"]
    lake = next(p for p in listed if p["slug"] == "kodaikanal-lake")
    assert lake["better_hour"]["saves_minutes"] >= 10
    detail = client.get("/tourism", params={"destination": "Kodaikanal Lake"}).json()
    assert detail["better_hour"] == lake["better_hour"]
    monkeypatch.setattr(main, "_local_now", lambda place: DAY.replace(hour=22))
    listed = client.get("/now", params={"region": "kodaikanal"}).json()["places"]
    assert not any(p["better_hour"] for p in listed)
