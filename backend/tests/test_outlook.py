from datetime import datetime

import pytest

import main
from services.outlook_service import hourly_outlook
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
