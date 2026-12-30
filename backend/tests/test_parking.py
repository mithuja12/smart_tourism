import os
from datetime import datetime, timedelta

import pytest

import main
from db.session import get_engine
from services import parking_service, report_service
from services.parking_service import nearest_parking, summarise
from services.place_service import list_places
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

NOON = datetime(2027, 2, 10, 12, 0, tzinfo=main.ZoneInfo("Asia/Kolkata"))


def report(answer, hours_ago=0):
    at = NOON - timedelta(hours=hours_ago)
    return at, at.hour, answer


def test_nearest_parking_is_close_or_missing():
    found = {p["slug"]: nearest_parking(p) for p in list_places()}
    assert found["pillar-rocks"]["metres"] < 150
    assert found["mannavanur-lake"] is None
    assert all(area["metres"] <= 500 for area in found.values() if area)
    assert sum(area is not None for area in found.values()) == 6


def test_recent_reports_win_over_older_ones():
    reports = [report("full"), report("hard", 1), report("easy", 24), report("easy", 48)]
    assert summarise(reports, NOON) == {"when": "recent", "easy": 0, "hard": 1, "full": 1}
    assert summarise(reports[2:], NOON) == {"when": "usual", "easy": 2, "hard": 0, "full": 0}
    assert summarise([report("easy", 5)], NOON) is None  # another time of day
    assert summarise([], NOON) is None


def send(client, answer, visitor="1.1.1.1", place="Bryant Park", **extra):
    return client.post(
        "/parking-reports",
        json={"place": place, "answer": answer, **extra},
        headers={"X-Forwarded-For": visitor},
    )


def test_reports_are_saved_and_shown(client, monkeypatch):
    now = datetime.now(NOON.tzinfo)
    monkeypatch.setattr(main, "_local_now", lambda place: now)

    def shown(place="Bryant Park"):
        body = client.get("/tourism", params={"destination": place}).json()
        assert not any("parking" in key for key in body["crowd"])  # no made-up spaces
        return body["parking"]

    assert shown()["reports"] is None
    first = send(client, "full")
    if not os.getenv("DATABASE_URL"):
        assert first.status_code == 503  # never pretend that it was saved
        return
    assert first.status_code == 201
    assert send(client, "easy").status_code == 429
    assert send(client, "hard", "2.2.2.2", hours_ago=1).status_code == 201
    # A waiting time from the same visitor is a separate report.
    wait = client.post(
        "/reports", json={"place": "Bryant Park", "wait_minutes": 5},
        headers={"X-Forwarded-For": "1.1.1.1"},
    )
    assert wait.status_code == 201
    parking_service._cache.clear()  # as after a restart
    assert shown()["reports"] == {"when": "recent", "easy": 0, "hard": 1, "full": 1}
    assert shown("Guna Caves")["reports"] is None


def test_bad_reports_are_rejected(client):
    assert send(client, "impossible").status_code == 422
    assert send(client, "easy", hours_ago=13).status_code == 422
    assert send(client, "easy", place="Paris").status_code == 404


def test_unreachable_database_does_not_block_the_page(monkeypatch):
    get_engine.cache_clear()
    report_service._recent.clear()
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:p@127.0.0.1:1/none")
    place = {"slug": "bryant-park", "lat": 10.2311535, "lon": 77.4919964}
    assert parking_service.parking_info(place, NOON)["reports"] is None
    for _ in range(2):
        with pytest.raises(report_service.ReportsUnavailable):
            parking_service.save_parking_report(place, NOON, "easy", "1.1.1.1")
    get_engine.cache_clear()
