"""Builds a timed trip plan that avoids queues, rain and unnecessary driving.

It searches over visiting orders, keeping the most promising partial plans at
each step (a beam search), so it stays fast as more places are added.
"""
from dataclasses import dataclass
from datetime import datetime, time, timedelta
from math import asin, cos, radians, sin, sqrt

from services.calendar_service import day_effect
from services.crowd_service import estimate_crowd
from services.weather_service import WET, weather_at

TRAFFIC_FACTOR = 1.5  # assumed: stored driving times are for empty roads
PARKING_MINUTES = 10  # assumed: parking and walking in after each drive
ROAD_FACTOR, ROAD_KMH = 1.5, 27  # straight line to hill road, from stored trips
LUNCH_FROM, LUNCH_MINUTES = time(12, 30), 60
WAIT_WEIGHT = 3  # avoiding queues matters more than avoiding a short drive
WEATHER_PENALTY = {  # as minutes of waiting, so that empty but wet hours do not win
    condition: WAIT_WEIGHT * minutes
    for condition, minutes in {"thunderstorm": 90, "rain": 40, "drizzle": 15}.items()
}
BEAM_WIDTH = 400


@dataclass(frozen=True)
class State:
    day: int
    now: datetime
    at: str | None  # None means the starting point, such as a hotel
    had_lunch: bool
    cost: float = 0
    stops: tuple = ()
    visited: frozenset = frozenset()


def _estimate_drive(a, b):
    lat1, lon1, lat2, lon2 = map(radians, (*a, *b))
    h = sin((lat2 - lat1) / 2) ** 2 + cos(lat1) * cos(lat2) * sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371 * asin(sqrt(h)) * ROAD_FACTOR / ROAD_KMH * 60


class Planner:
    def __init__(self, places, times, forecast, start, days, day_end, learned=None):
        """`days` lists each day's local start; `start` is a (lat, lon) pair."""
        self.places = {p["slug"]: p for p in places}
        self.times = times
        self.forecast = forecast
        self.start = start
        self.days = days
        self.day_end = day_end
        self.learned = learned

    def _position(self, slug):
        place = self.places.get(slug)
        return (place["lat"], place["lon"]) if place else self.start

    def _drive(self, a, b):
        minutes = self.times.get((a, b))
        if minutes is None:
            minutes = _estimate_drive(self._position(a), self._position(b))
        return round(minutes * TRAFFIC_FACTOR)

    def _visit(self, state, slug):
        """State after visiting `slug` next, or None if it does not fit."""
        place = self.places[slug]
        drive = self._drive(state.at, slug)
        arrive = state.now + timedelta(minutes=drive + PARKING_MINUTES)
        lunch = not state.had_lunch and arrive.time() >= LUNCH_FROM
        if lunch:
            arrive += timedelta(minutes=LUNCH_MINUTES)

        today = arrive.date()
        opens = datetime.combine(today, time.fromisoformat(place["opens"]))
        closes = datetime.combine(today, time.fromisoformat(place["closes"]))
        begin = max(arrive, opens)
        weather = weather_at(self.forecast, begin, place["timezone"])
        condition = weather["condition"] if weather else ""
        crowd = estimate_crowd(begin, place, condition, self.learned)
        leave = begin + timedelta(minutes=crowd["wait_minutes"] + place["visit_minutes"])
        home = leave + timedelta(minutes=self._drive(slug, None))
        if leave > closes or home > datetime.combine(today, self.day_end):
            return None

        idle = (begin - arrive).total_seconds() / 60
        cost = drive + idle + WAIT_WEIGHT * crowd["wait_minutes"]
        cost += crowd["crowd_percentage"] / 5  # prefer quieter visits
        cost += WEATHER_PENALTY.get(condition.lower(), 0)
        stop = {
            "place": place, "arrive": begin, "leave": leave, "drive": drive,
            "idle": idle, "lunch": lunch, "crowd": crowd, "weather": weather,
        }
        return State(
            state.day, leave, slug, state.had_lunch or lunch, state.cost + cost,
            state.stops + ((state.day, stop),), state.visited | {slug},
        )

    def _end_day(self, state):
        cost = self._drive(state.at, None) if state.at else 0
        return self._first(state.day + 1, state.cost + cost, state.stops, state.visited)

    def _first(self, day, cost=0, stops=(), visited=frozenset()):
        now = self.days[day]
        return State(day, now, None, now.time() > LUNCH_FROM, cost, stops, visited)

    def solve(self):
        beam, best = [self._first(0)], None
        while beam:
            following = {}
            for state in beam:
                total = state.cost + (self._drive(state.at, None) if state.at else 0)
                rank = (-len(state.visited), total)
                if best is None or rank < best[0]:
                    best = (rank, state)
                options = [self._visit(state, s) for s in self.places if s not in state.visited]
                if state.day + 1 < len(self.days):
                    options.append(self._end_day(state))
                for new in filter(None, options):
                    key = (new.day, new.at, new.visited, new.had_lunch)
                    old = following.get(key)
                    if old is None or (new.cost, new.now) < (old.cost, old.now):
                        following[key] = new
            beam = sorted(
                following.values(), key=lambda s: (-len(s.visited), s.cost)
            )[:BEAM_WIDTH]
        return best[1]

    def nearest_first(self):
        """The trip if you always drove to the nearest open place next."""
        state = self._first(0)
        while True:
            options = [self._visit(state, s) for s in self.places if s not in state.visited]
            options = [new for new in options if new]
            if options:
                state = min(options, key=lambda new: (
                    new.stops[-1][1]["idle"] > 0, new.stops[-1][1]["drive"], new.at,
                ))
            elif state.day + 1 < len(self.days):
                state = self._end_day(state)
            else:
                return state

    def waiting(self, state):
        return sum(stop["crowd"]["wait_minutes"] for _, stop in state.stops)

    def rainy_stops(self, state):
        return sum(
            stop["weather"] is not None and stop["weather"]["condition"].lower() in WET
            for _, stop in state.stops
        )

    def driving(self, state):
        last = {day: stop["place"]["slug"] for day, stop in state.stops}
        return sum(stop["drive"] for _, stop in state.stops) + sum(
            self._drive(slug, None) for slug in last.values()
        )


def _compare(planner, final):
    """The same places visited nearest first, to show what the plan gains."""
    usual = planner.nearest_first()
    same = usual.visited == final.visited
    return {
        "wait_minutes": planner.waiting(usual),
        "drive_minutes": planner.driving(usual),
        # Waiting is only comparable when both trips visit the same places.
        "saved_minutes": planner.waiting(usual) - planner.waiting(final) if same else None,
        "dry_stops_gained": (
            planner.rainy_stops(usual) - planner.rainy_stops(final) if same else 0
        ),
        "missed": [
            p["name"] for slug, p in planner.places.items()
            if slug in final.visited - usual.visited
        ],
        "stops": [{
            "slug": s["place"]["slug"],
            "day": day + 1,
            "arrive": s["arrive"].strftime("%H:%M"),
            "wait_minutes": s["crowd"]["wait_minutes"],
            "crowd_level": s["crowd"]["crowd_level"],
        } for day, s in usual.stops],
    }


def _reason(stop):
    level = stop["crowd"]["crowd_level"]
    text = {"Low": "Usually quiet", "Medium": "Moderate crowd", "High": "Usually busy"}[level]
    text += f' at this time, about {stop["crowd"]["wait_minutes"]} min wait'
    if stop["weather"]:
        text += f'. Forecast: {stop["weather"]["description"]}'
    return text + "."


def build_plan(places, times, forecast, start, days, day_end, learned=None):
    planner = Planner(places, times, forecast, start, days, day_end, learned)
    final = planner.solve()

    result = []
    for number, day_start in enumerate(days):
        stops = [stop for day, stop in final.stops if day == number]
        result.append({
            "date": day_start.date().isoformat(),
            "busy_because": list(
                day_effect(day_start.date(), places[0]["state"], places[0]["seasons"])[1]
            ),
            "leave_at": day_start.strftime("%H:%M") if stops else None,
            "back_by": (
                stops[-1]["leave"]
                + timedelta(minutes=planner._drive(stops[-1]["place"]["slug"], None))
            ).strftime("%H:%M") if stops else None,
            "stops": [{
                "slug": s["place"]["slug"],
                "name": s["place"]["name"],
                "arrive": s["arrive"].strftime("%H:%M"),
                "leave": s["leave"].strftime("%H:%M"),
                "drive_minutes": s["drive"],
                "wait_minutes": s["crowd"]["wait_minutes"],
                "crowd_level": s["crowd"]["crowd_level"],
                "weather": s["weather"],
                "lunch_before": s["lunch"],
                "hours_verified": s["place"]["hours_verified"],
                "note": s["place"]["note"],
                "reason": _reason(s),
            } for s in stops],
        })

    return {
        "days": result,
        "comparison": _compare(planner, final),
        "not_scheduled": [p["name"] for p in places if p["slug"] not in final.visited],
        "total_drive_minutes": planner.driving(final),
        "total_wait_minutes": planner.waiting(final),
        "assumptions": [
            "Crowds and waiting times are estimates, not measurements.",
            "Driving times use OpenStreetMap roads plus an allowance for traffic, not live traffic.",
            "Opening hours are unverified unless marked otherwise.",
        ],
    }
