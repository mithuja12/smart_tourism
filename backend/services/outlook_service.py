"""The crowd estimate for each opening hour of today, or of tomorrow once closed."""
from datetime import datetime, time, timedelta

from services.crowd_service import estimate_crowd
from services.weather_service import weather_at


def hourly_outlook(place, now, forecast=(), learned=None):
    now = now.replace(tzinfo=None)
    opens, closes = (time.fromisoformat(place[key]) for key in ("opens", "closes"))
    last_hour = closes.hour - (closes.minute == 0)
    today = now.hour <= last_hour and now.time() < closes
    day = now.date() if today else now.date() + timedelta(days=1)

    hours = []
    for hour in range(opens.hour, last_hour + 1):
        when = datetime.combine(day, time(hour))
        weather = weather_at(forecast, when, place["timezone"])
        crowd = estimate_crowd(when, place, weather["condition"] if weather else "", learned)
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
        "best": min(ahead, key=lambda h: (h["wait_minutes"], h["crowd_percentage"])),
    }
