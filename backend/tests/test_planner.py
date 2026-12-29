import time as clock
from datetime import datetime, time, timedelta
from itertools import permutations

import main
from db.seed import load_seed, load_travel_times
from services import weather_service
from services.place_service import _to_dict
from services.planner_service import Planner, build_plan
from tests.test_api import client  # noqa: F401  (runs on files and Postgres)

REGION = load_seed()[0]
PLACES = [_to_dict(p, REGION, REGION["seasons"]) for p in REGION["places"][:5]]
ALL_SLUGS = [p["slug"] for p in REGION["places"]]
TIMES = {(t["from"], t["to"]): t["minutes"] for t in load_travel_times()}
START = (REGION["lat"], REGION["lon"])
MONDAY = datetime(2027, 1, 4, 8)
END = time(18, 30)


def plan(places=PLACES, days=2, forecast=(), end=END):
    mornings = [MONDAY + timedelta(days=n) for n in range(days)]
    return build_plan(places, TIMES, list(forecast), START, mornings, end)


def test_every_pair_has_a_travel_time():
    assert set(TIMES) == set(permutations(ALL_SLUGS, 2))


def test_plan_is_physically_possible():
    result = plan()
    assert result["not_scheduled"] == []
    hours = {p["slug"]: p for p in PLACES}
    seen = []
    for day in result["days"]:
        free_at = datetime.strptime(day["leave_at"], "%H:%M")
        for stop in day["stops"]:
            arrive = datetime.strptime(stop["arrive"], "%H:%M")
            leave = datetime.strptime(stop["leave"], "%H:%M")
            lunch = 60 if stop["lunch_before"] else 0
            assert arrive >= free_at + timedelta(minutes=stop["drive_minutes"] + lunch)
            assert hours[stop["slug"]]["opens"] <= stop["arrive"]
            assert stop["leave"] <= hours[stop["slug"]]["closes"]
            seen.append(stop["slug"])
            free_at = leave
        assert day["back_by"] <= "18:30"
    assert len(seen) == len(set(seen)) == 5


def test_no_visiting_order_beats_the_plan_on_one_day():
    planner = Planner(PLACES, TIMES, [], START, [MONDAY], END)
    best = planner.solve()

    def total(state):
        return state.cost + planner._drive(state.at, None)

    totals = []
    for order in permutations(planner.places):
        state = planner._first(0)
        for slug in order:
            state = state and planner._visit(state, slug)
        if state:
            totals.append(total(state))
    assert len(best.visited) == 5
    assert total(best) <= min(totals) + 0.01


def test_rain_moves_visits_to_the_dry_day():
    zone = weather_service.ZoneInfo(REGION["timezone"])
    forecast = []
    for hour in range(0, 48, 3):
        moment = MONDAY.replace(hour=0) + timedelta(hours=hour)
        condition = "Thunderstorm" if hour < 24 else "Clear"
        forecast.append((moment.replace(tzinfo=zone).timestamp(), {
            "temperature": 15, "humidity": 80, "condition": condition, "description": condition,
        }))
    wet, dry = plan(forecast=forecast)["days"]
    assert len(dry["stops"]) > len(wet["stops"])


def test_places_that_do_not_fit_are_reported():
    result = plan(days=1, end=time(11, 0))
    visited = sum(len(d["stops"]) for d in result["days"])
    assert visited + len(result["not_scheduled"]) == 5
    assert result["not_scheduled"]


def test_fifteen_places_stay_fast():
    many = [{**PLACES[n % 5], "slug": f"p{n}", "lat": 10.2 + n / 200} for n in range(15)]
    began = clock.perf_counter()
    plan(many, days=5)
    assert clock.perf_counter() - began < 8


def test_comparison_only_claims_a_saving_for_the_same_places():
    for count in range(3, 8):
        places = [_to_dict(p, REGION, REGION["seasons"]) for p in REGION["places"][:count]]
        for days in (1, 2):
            result = plan(places, days=days)
            other = result["comparison"]
            ours = {s["slug"] for d in result["days"] for s in d["stops"]}
            theirs = {s["slug"] for s in other["stops"]}
            assert other["wait_minutes"] == sum(s["wait_minutes"] for s in other["stops"])
            assert len(other["missed"]) == len(ours - theirs)
            if ours == theirs:
                saved = other["wait_minutes"] - result["total_wait_minutes"]
                assert other["saved_minutes"] == saved
            else:
                assert other["saved_minutes"] is None


def test_comparison_counts_the_visits_kept_out_of_the_rain():
    zone = weather_service.ZoneInfo(REGION["timezone"])
    # Rain until 13:00, so the plan has a reason to start late.
    forecast = [(
        (MONDAY.replace(hour=0) + timedelta(hours=h)).replace(tzinfo=zone).timestamp(),
        {"temperature": 15, "humidity": 80, "description": "",
         "condition": "Rain" if h < 13 or 24 <= h else "Clear"},
    ) for h in range(48)]
    other = plan(PLACES[:4], days=2, forecast=forecast)["comparison"]
    assert other["dry_stops_gained"] >= 0


def test_nearest_first_drives_to_the_nearest_open_place():
    planner = Planner(PLACES, TIMES, [], START, [MONDAY.replace(hour=10)], END)
    first = planner.nearest_first().stops[0][1]
    assert first["drive"] == min(planner._drive(None, slug) for slug in planner.places)


def test_plan_endpoint(client, monkeypatch):  # noqa: F811
    def no_forecast(city):
        raise weather_service.WeatherError("down")

    monkeypatch.setattr(main, "get_forecast", no_forecast)
    tomorrow = (datetime.now() + timedelta(days=2)).date().isoformat()
    ask = lambda **kw: client.get(
        "/plan", params={"region": "kodaikanal", "start_date": tomorrow, **kw}
    )
    body = ask(place=[p["slug"] for p in PLACES]).json()
    assert sum(len(d["stops"]) for d in body["days"]) == 5
    chosen = ask(place=["bryant-park", "guna-caves"], days=1).json()
    assert {s["slug"] for s in chosen["days"][0]["stops"]} == {"bryant-park", "guna-caves"}
    assert ask(region="paris").status_code == 404
    assert ask(place="nowhere").status_code == 404
    assert ask(start_date="2020-01-01").status_code == 422
    assert ask(days=9).status_code == 422
    assert ask(start_lat=10.2).status_code == 422
