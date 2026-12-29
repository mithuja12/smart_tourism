from datetime import datetime

import main
from services.alternative_service import find_alternatives
from services.crowd_service import estimate_crowd
from services.place_service import find_place, list_places, travel_times
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

BUSY = {"bryant-park": {h: (4, 9) for h in range(24)}}
NOON = datetime(2030, 2, 13, 12, tzinfo=main.ZoneInfo("Asia/Kolkata"))


def suggest(when=NOON, learned=BUSY, places=None):
    place = find_place("Bryant Park")
    crowd = estimate_crowd(when, place, learned=learned)
    return crowd, find_alternatives(
        place, crowd, when, places or list_places(), travel_times(), learned=learned
    )


def test_suggests_quieter_places_that_are_open():
    crowd, found = suggest()
    assert crowd["crowd_level"] == "High"
    assert 1 <= len(found) <= 2
    for item in found:
        assert item["slug"] != "bryant-park"
        assert item["wait_minutes"] <= crowd["wait_minutes"] - 10
    totals = [a["drive_minutes"] + a["wait_minutes"] for a in found]
    assert totals == sorted(totals)


def test_no_suggestions_when_quiet_closed_or_in_another_town():
    assert suggest(learned={"bryant-park": {h: (0, 9) for h in range(24)}})[1] == []
    assert suggest(NOON.replace(hour=21))[1] == []
    assert suggest(NOON.replace(hour=18, minute=30))[1] == []
    elsewhere = [{**p, "region_slug": "ooty"} for p in list_places()]
    assert suggest(places=elsewhere)[1] == []


def test_tourism_includes_alternatives(client, monkeypatch):
    monkeypatch.setattr(main, "_local_now", lambda place: NOON)
    monkeypatch.setattr(main, "corrections", lambda: BUSY)
    ask = {"destination": "Bryant Park"}
    assert client.get("/tourism", params=ask).json()["alternatives"]
    monkeypatch.setattr(main, "corrections", lambda: {"bryant-park": {12: (0, 9)}})
    assert client.get("/tourism", params=ask).json()["alternatives"] == []
