"""Rule-based crowd estimate.

These are assumptions, not measurements. They replace a model that was trained
on random data and answered "High" at nearly every hour. Real visitor reports
should replace them once we have some.
"""

from services.calendar_service import day_effect

# Typical share of a place's daily peak at each hour of an ordinary weekday.
HOURLY = {
    6: 10, 7: 15, 8: 25, 9: 40, 10: 55, 11: 65, 12: 60, 13: 50,
    14: 55, 15: 65, 16: 70, 17: 60, 18: 35, 19: 15,
}
NIGHT = 5
WEATHER_FACTOR = {"thunderstorm": 0.5, "rain": 0.65, "drizzle": 0.8}
PARKING_SLOTS = 60  # placeholder capacity, not a surveyed number


def estimate_crowd(when, place, condition=""):
    """Estimate the crowd at `place` at local time `when`."""
    score = HOURLY.get(when.hour, NIGHT) * place["popularity"]
    day_factor, reasons = day_effect(when.date(), place["state"], place["seasons"])
    score *= day_factor
    score *= WEATHER_FACTOR.get(condition.lower(), 1.0)
    percentage = max(0, min(100, round(score)))

    if percentage < 35:
        level, wait, minutes = "Low", "5-10 min", 8
    elif percentage < 70:
        level, wait, minutes = "Medium", "15-25 min", 20
    else:
        level, wait, minutes = "High", "30-45 min", 38

    return {
        "crowd_percentage": percentage,
        "crowd_level": level,
        "waiting_time": wait,
        "wait_minutes": minutes,
        "parking_available": max(0, PARKING_SLOTS - int(percentage * 0.6)),
        "parking_total": PARKING_SLOTS,
        "busy_because": list(reasons),
        "source": "estimate",
    }
