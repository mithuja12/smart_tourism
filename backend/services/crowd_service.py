"""Rule-based crowd estimate.

These are assumptions, not measurements. They replace a model that was trained
on random data and answered "High" at nearly every hour. Visitor reports
gradually correct them (see report_service).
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
LEVELS = (  # name, percentage range, usual wait, its midpoint, longest wait
    ("Low", 0, 34, "5-10 min", 8, 14),
    ("Medium", 35, 69, "15-25 min", 20, 29),
    ("High", 70, 100, "30-45 min", 38, None),
)


def estimate_crowd(when, place, condition="", learned=None):
    """Estimate the crowd at `place` at local time `when`.

    `learned` holds the corrections from visitor reports for all places.
    """
    score = HOURLY.get(when.hour, NIGHT) * place["popularity"]
    day_factor, reasons = day_effect(when.date(), place["state"], place["seasons"])
    score *= day_factor
    score *= WEATHER_FACTOR.get(condition.lower(), 1.0)
    percentage = max(0, min(100, round(score)))

    level, _, _, wait, minutes, _ = next(x for x in LEVELS if percentage <= x[2])

    factor, reports = (learned or {}).get(place["slug"], {}).get(when.hour, (1, 0))
    if reports:
        minutes = round(minutes * factor)
        wait = f"~{minutes} min"
        # Keep the level and percentage in line with the corrected wait.
        level, lowest, highest, *_ = next(
            x for x in LEVELS if x[5] is None or minutes <= x[5]
        )
        percentage = max(lowest, min(highest, percentage))

    return {
        "crowd_percentage": percentage,
        "crowd_level": level,
        "waiting_time": wait,
        "wait_minutes": minutes,
        "parking_available": max(0, PARKING_SLOTS - int(percentage * 0.6)),
        "parking_total": PARKING_SLOTS,
        "busy_because": list(reasons),
        "source": "estimate",
        "visitor_reports": reports,
    }
