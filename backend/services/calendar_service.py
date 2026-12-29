"""How busy a day is likely to be: weekends, public holidays and seasons.

Holiday dates are real. The factors are assumptions, relative to an ordinary
weekday (1.0).
"""
from datetime import date, timedelta
from functools import lru_cache

import holidays

DAY_OFF_FACTOR = 1.35
LONG_WEEKEND_FACTOR = 1.6
LONG_WEEKEND_DAYS = 3


@lru_cache
def _state_holidays(state):
    return holidays.country_holidays("IN", subdiv=state, language="en_US")


def _holiday_name(day, state):
    if (day.month, day.day) == (1, 1):
        return "New Year's Day"  # observed, but missing from the library
    return _state_holidays(state).get(day)


def _is_off(day, state):
    return day.weekday() >= 5 or _holiday_name(day, state) is not None


def _days_off_around(day, state):
    """Length of the unbroken run of days off that includes `day`."""
    length = 1
    for step in (timedelta(days=-1), timedelta(days=1)):
        other = day + step
        while _is_off(other, state):
            length += 1
            other += step
    return length


def _in_season(day, starts, ends):
    today = day.strftime("%m-%d")
    if starts <= ends:
        return starts <= today <= ends
    return today >= starts or today <= ends  # runs over New Year


@lru_cache(maxsize=2048)
def day_effect(day: date, state, seasons=()):
    """Return (factor, reasons). Seasons are (name, "MM-DD", "MM-DD", factor)."""
    factor, reasons = 1.0, []
    if _is_off(day, state):
        name = _holiday_name(day, state)
        if name:
            reasons.append(name)
        if _days_off_around(day, state) >= LONG_WEEKEND_DAYS:
            factor = LONG_WEEKEND_FACTOR
            reasons.append("Long weekend")
        else:
            factor = DAY_OFF_FACTOR
            if not name:
                reasons.append("Weekend")

    active = [s for s in seasons if _in_season(day, s[1], s[2])]
    if active:
        season = max(active, key=lambda s: s[3])
        factor *= season[3]
        reasons.append(season[0])
    return factor, tuple(reasons)
