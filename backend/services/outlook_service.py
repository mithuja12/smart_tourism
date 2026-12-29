"""The crowd estimate for each opening hour, and a better hour for a busy place."""
from datetime import datetime, time, timedelta

from services.crowd_service import estimate_crowd
from services.weather_service import WET, weather_at

MIN_SAVING = 10  # minutes of waiting that make another hour worthwhile


def hourly_outlook(place, now, forecast=(), learned=None):
    now = now.replace(tzinfo=None)
    opens, closes = (time.fromisoformat(place[key]) for key in ("opens", "closes"))
    last_hour = closes.hour - (closes.minute == 0)
    today = now.hour <= last_hour and now.time() < closes
    day = now.date() if today else now.date() + timedelta(days=1)

    hours, wet = [], set()
    for hour in range(opens.hour, last_hour + 1):
        when = datetime.combine(day, time(hour))
        weather = weather_at(forecast, when, place["timezone"])
        condition = weather["condition"] if weather else ""
        if condition.lower() in WET:
            wet.add(hour)
        crowd = estimate_crowd(when, place, condition, learned)
        hours.append({
            "hour": hour,
            "crowd_level": crowd["crowd_level"],
            "crowd_percentage": crowd["crowd_percentage"],
            "wait_minutes": crowd["wait_minutes"],
        })
    ahead = [h for h in hours if not today or h["hour"] >= now.hour]
    return {
        "day": "today" if today else "tomorrow",
        "current_hour": now.hour if today else None,
        "hours": hours,
        "best": min(ahead, key=lambda h: (
            h["hour"] in wet, h["wait_minutes"], h["crowd_percentage"],
        )),
    }


def better_hour(place, now, crowd, forecast=(), learned=None):
    """When to come instead of now, or None if waiting for it is not worth it.

    Looks at the rest of today first, then at tomorrow. Leaves time for the
    whole visit, and never suggests an hour that is quiet because of rain.
    """
    if crowd["crowd_level"] == "Low":
        return None
    now = now.replace(tzinfo=None)
    opens, closes = (time.fromisoformat(place[key]) for key in ("opens", "closes"))
    for day in ("today", "tomorrow"):
        on = now.date() + timedelta(days=day == "tomorrow")
        begin, end = datetime.combine(on, opens), datetime.combine(on, closes)
        options = []
        for hour in range(opens.hour, closes.hour + 1):
            when = datetime.combine(on, time(hour))
            weather = weather_at(forecast, when, place["timezone"])
            condition = weather["condition"] if weather else ""
            there = estimate_crowd(when, place, condition, learned)
            wait = there["wait_minutes"]
            leave = when + timedelta(minutes=wait + place["visit_minutes"])
            if (
                when > now and when >= begin and leave <= end
                and condition.lower() not in WET
                and crowd["wait_minutes"] - wait >= MIN_SAVING
            ):
                options.append((wait, hour, there["crowd_level"]))
        if options:
            wait, hour, level = min(options)
            return {
                "day": day, "hour": hour, "wait_minutes": wait, "crowd_level": level,
                "saves_minutes": crowd["wait_minutes"] - wait,
            }
    return None
