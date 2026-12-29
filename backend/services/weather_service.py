import logging
import os
import time
from datetime import timedelta
from zoneinfo import ZoneInfo

import requests

log = logging.getLogger(__name__)

BASE_URL = "https://api.openweathermap.org/data/2.5/"
CACHE_SECONDS = {"weather": 10 * 60, "forecast": 30 * 60}
WET = ("rain", "thunderstorm")  # quieter, but not a good time to go
_cache = {}  # (path, city) -> (fetched_at, data)


class WeatherError(Exception):
    """Weather could not be fetched."""


def _fetch(path, city):
    cached = _cache.get((path, city))
    if cached and time.monotonic() - cached[0] < CACHE_SECONDS[path]:
        return cached[1]
    data = _request(path, city)
    _cache[path, city] = (time.monotonic(), data)
    return data


def _request(path, city):
    try:
        response = requests.get(
            BASE_URL + path,
            params={
                "q": city,
                "appid": os.getenv("OPENWEATHER_API_KEY"),
                "units": "metric",
            },
            timeout=8,
        )
    except requests.RequestException as exc:
        # The exception text contains the URL, and so the API key: log only its type.
        log.warning("OpenWeather request failed: %s", type(exc).__name__)
        raise WeatherError("Weather service is unreachable") from None

    if response.status_code == 404:
        raise WeatherError(f"No weather found for {city}")
    if response.status_code != 200:
        log.warning("OpenWeather returned HTTP %s", response.status_code)
        raise WeatherError("Weather service is unavailable")
    return response.json()


def _summary(entry):
    return {
        "temperature": entry["main"]["temp"],
        "humidity": entry["main"]["humidity"],
        "condition": entry["weather"][0]["main"],
        "description": entry["weather"][0]["description"],
    }


def get_weather(city):
    return _summary(_fetch("weather", city))


def get_forecast(city):
    """Return [(unix_time, weather)] every 3 hours for about 5 days."""
    return [(e["dt"], _summary(e)) for e in _fetch("forecast", city)["list"]]


def weather_at(forecast, when, timezone):
    """Forecast nearest to local time `when`, or None if out of range."""
    if not forecast:
        return None
    wanted = when.replace(tzinfo=ZoneInfo(timezone)).timestamp()
    moment, weather = min(forecast, key=lambda entry: abs(entry[0] - wanted))
    in_range = abs(moment - wanted) <= timedelta(hours=3).total_seconds()
    return weather if in_range else None
