import os
from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import select
from sqlalchemy.orm import Session

import main
from db.models import WaitReport
from db.session import get_engine
from services import report_service
from services.crowd_service import estimate_crowd
from services.place_service import find_place
from services.report_service import learn
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

NOW = datetime(2027, 2, 10, 4, 0, tzinfo=timezone.utc)
NINE = datetime(2027, 2, 10, 9, 30, tzinfo=main.ZoneInfo("Asia/Kolkata"))


def reports(count, waited, expected=20, hour=9, age_days=0):
    return [("bryant-park", NOW - timedelta(days=age_days), hour, waited, expected)] * count


def factor(rows, hour=9):
    return learn(rows, NOW)["bryant-park"][hour][0]


def test_more_reports_move_the_estimate_further():
    assert 1 < factor(reports(1, 40)) < factor(reports(5, 40)) < factor(reports(100, 40)) < 2
    assert factor(reports(100, 40)) > 1.9
    assert factor(reports(5, 0)) < 1
    assert factor(reports(5, 20)) == 1


def test_old_distant_and_extreme_reports_count_less():
    assert factor(reports(3, 40, age_days=180)) < factor(reports(3, 40))
    assert factor(reports(3, 40), hour=10) < factor(reports(3, 40))
    assert 12 not in learn(reports(3, 40), NOW)["bryant-park"]
    assert factor(reports(1, 240)) == factor(reports(1, 80))
    assert learn([], NOW) == {}


@pytest.mark.parametrize("times", [0, 0.3, 0.7, 1, 1.5, 2.5, 4])
def test_level_percentage_and_wait_agree(times):
    place = find_place("Bryant Park")
    learned = {"bryant-park": {h: (times, 2) for h in range(24)}}
    for hour in range(24):
        crowd = estimate_crowd(NINE.replace(hour=hour), place, learned=learned)
        level = crowd["crowd_level"]
        low, high = {"Low": (0, 34), "Medium": (35, 69), "High": (70, 100)}[level]
        assert low <= crowd["crowd_percentage"] <= high
        shortest, longest = {"Low": (0, 14), "Medium": (15, 29), "High": (30, 999)}[level]
        assert shortest <= crowd["wait_minutes"] <= longest
        assert crowd["source"] == "estimate"
        assert crowd["visitor_reports"] == 2


def send(client, wait, visitor="1.1.1.1", place="Bryant Park", **extra):
    return client.post(
        "/reports",
        json={"place": place, "wait_minutes": wait, **extra},
        headers={"X-Forwarded-For": visitor},
    )


def test_reports_are_saved_and_change_the_estimate(client, monkeypatch):
    monkeypatch.setattr(main, "_local_now", lambda place: NINE)
    before = client.get("/crowd", params={"destination": "Bryant Park"}).json()
    assert before["visitor_reports"] == 0

    first = send(client, 90)
    if not os.getenv("DATABASE_URL"):
        assert first.status_code == 503  # never pretend that it was saved
        return
    assert first.status_code == 201
    assert first.json()["crowd"]["wait_minutes"] > before["wait_minutes"]
    assert send(client, 90, "2.2.2.2", hours_ago=1).status_code == 201

    after = client.get("/crowd", params={"destination": "Bryant Park"}).json()
    assert after["visitor_reports"] == 2
    assert after["wait_minutes"] > first.json()["crowd"]["wait_minutes"]
    other = client.get("/crowd", params={"destination": "Guna Caves"}).json()
    assert other["visitor_reports"] == 0

    with Session(get_engine()) as session:
        saved = session.scalars(select(WaitReport).order_by(WaitReport.id)).all()
        assert [r.hour for r in saved] == [9, 8]
        assert saved[0].visited_at == NINE
        assert saved[0].expected_minutes == before["wait_minutes"]

    report_service._cache.clear()  # as after a restart
    again = client.get("/crowd", params={"destination": "Bryant Park"}).json()
    assert again == after


def test_repeated_reports_are_limited(client, monkeypatch):
    if not os.getenv("DATABASE_URL"):
        pytest.skip("needs Postgres")
    monkeypatch.setattr(report_service, "PLACE_LIMIT", 3)
    assert send(client, 5).status_code == 201
    assert send(client, 5).status_code == 429
    assert send(client, 5, place="Guna Caves").status_code == 201
    assert send(client, 5, "2.2.2.2").status_code == 201
    assert send(client, 5, "3.3.3.3").status_code == 201
    assert send(client, 5, "4.4.4.4").status_code == 429


def test_bad_reports_are_rejected(client):
    assert send(client, -1).status_code == 422
    assert send(client, 241).status_code == 422
    assert send(client, 5, hours_ago=13).status_code == 422
    assert send(client, 5, place="Paris").status_code == 404


def test_unreachable_database_does_not_block_estimates_or_use_up_the_limit(monkeypatch):
    get_engine.cache_clear()
    report_service._recent.clear()
    monkeypatch.setenv("DATABASE_URL", "postgresql://u:p@127.0.0.1:1/none")
    assert report_service.corrections() == {}
    place = {"slug": "bryant-park"}
    for _ in range(2):
        with pytest.raises(report_service.ReportsUnavailable):
            report_service.save_report(place, NINE, 5, 8, "1.1.1.1")
    get_engine.cache_clear()


def test_reports_change_the_plan(client, monkeypatch):
    slow = {"bryant-park": {h: (3, 9) for h in range(24)}}
    ask = {"region": "kodaikanal", "start_date": "2030-02-13", "days": 1, "place": "bryant-park"}
    monkeypatch.setattr(main, "corrections", lambda: {})
    before = client.get("/plan", params=ask).json()["total_wait_minutes"]
    monkeypatch.setattr(main, "corrections", lambda: slow)
    assert client.get("/plan", params=ask).json()["total_wait_minutes"] > before
