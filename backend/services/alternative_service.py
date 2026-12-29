"""Suggests quieter places nearby when the chosen one is busy."""
from datetime import datetime, time, timedelta

from services.crowd_service import estimate_crowd
from services.planner_service import PARKING_MINUTES, TRAFFIC_FACTOR

MIN_SAVING = 10  # minutes of waiting that make a change of plan worthwhile
MAX_RESULTS = 2


def find_alternatives(place, crowd, now, places, times, condition="", learned=None):
    """Places in the same region that are open and quieter on arrival, best first."""
    if crowd["crowd_level"] == "Low":
        return []
    now = now.replace(tzinfo=None)  # opening hours are local too
    found = []
    for other in places:
        minutes = times.get((place["slug"], other["slug"]))
        if other["region_slug"] != place["region_slug"] or minutes is None:
            continue
        drive = round(minutes * TRAFFIC_FACTOR)
        arrive = now + timedelta(minutes=drive + PARKING_MINUTES)
        there = estimate_crowd(arrive, other, condition, learned)
        leave = arrive + timedelta(minutes=there["wait_minutes"] + other["visit_minutes"])
        opens, closes = (
            datetime.combine(now.date(), time.fromisoformat(other[key]))
            for key in ("opens", "closes")
        )
        saving = crowd["wait_minutes"] - there["wait_minutes"]
        if arrive < opens or leave > closes or saving < MIN_SAVING:
            continue
        found.append({
            "slug": other["slug"],
            "name": other["name"],
            "drive_minutes": drive,
            "wait_minutes": there["wait_minutes"],
            "crowd_level": there["crowd_level"],
            "note": other["note"],
        })
    found.sort(key=lambda a: a["drive_minutes"] + a["wait_minutes"])
    return found[:MAX_RESULTS]
