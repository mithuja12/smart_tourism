from datetime import date, datetime, time, timedelta
from typing import Annotated
from zoneinfo import ZoneInfo

from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import OperationalError

from services.advice_service import get_advice
from services.crowd_service import estimate_crowd
from services.place_service import find_place, list_places, travel_times
from services.planner_service import build_plan
from services.weather_service import WeatherError, get_forecast, get_weather

load_dotenv()

app = FastAPI(
    title="Smart Tourism AI Backend",
    description="Destination intelligence for tourist places",
    version="2.0.0",
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Public, read-only API without cookies
    allow_methods=["GET"],
    allow_headers=["*"],
)


@app.exception_handler(WeatherError)
def weather_failed(request: Request, exc: WeatherError):
    return JSONResponse(status_code=503, content={"detail": str(exc)})


@app.exception_handler(OperationalError)
def database_failed(request: Request, exc: OperationalError):
    return JSONResponse(status_code=503, content={"detail": "Database is unavailable"})


def _place_or_404(name):
    place = find_place(name)
    if place is None:
        raise HTTPException(404, f'"{name}" is not covered yet')
    return place


def _local_now(place):
    return datetime.now(ZoneInfo(place["timezone"]))


@app.get("/")
def home():
    return {"message": "Smart Tourism AI Backend is Running!"}


@app.get("/places")
def places():
    public = (
        "slug", "name", "category", "region", "region_slug", "state", "lat", "lon",
        "opens", "closes", "hours_verified", "visit_minutes", "note",
    )
    return [{key: place[key] for key in public} for place in list_places()]


@app.get("/weather")
def weather(city: str):
    return get_weather(city)


@app.get("/crowd")
def crowd(destination: str):
    place = _place_or_404(destination)
    return estimate_crowd(_local_now(place), place)


@app.get("/tourism")
def tourism(destination: str):
    place = _place_or_404(destination)
    current_weather = get_weather(place["weather_query"])
    now = _local_now(place)
    current_crowd = estimate_crowd(now, place, current_weather["condition"])
    advice, advice_source = get_advice(place, now, current_crowd, current_weather)
    return {
        "destination": place["name"],
        "city": place["region"],
        "weather": current_weather,
        "crowd": current_crowd,
        "ai_recommendation": advice,
        "ai_source": advice_source,
    }


@app.get("/plan")
def plan(
    region: str,
    start_date: date,
    days: Annotated[int, Query(ge=1, le=5)] = 2,
    place: Annotated[list[str] | None, Query(max_length=15)] = None,
    day_start: time = time(8, 0),
    day_end: time = time(18, 30),
    start_lat: Annotated[float | None, Query(ge=-90, le=90)] = None,
    start_lon: Annotated[float | None, Query(ge=-180, le=180)] = None,
):
    """Timed plan for a region. Repeat `place` (slug) to choose places."""
    chosen = [p for p in list_places() if p["region_slug"] == region.casefold()]
    if not chosen:
        raise HTTPException(404, f'"{region}" is not covered yet')
    if place:
        unknown = set(place) - {p["slug"] for p in chosen}
        if unknown:
            raise HTTPException(404, f"Unknown places: {', '.join(sorted(unknown))}")
        chosen = [p for p in chosen if p["slug"] in place]
    if day_start >= day_end:
        raise HTTPException(422, "day_start must be before day_end")
    if (start_lat is None) != (start_lon is None):
        raise HTTPException(422, "Send both start_lat and start_lon, or neither")

    first = chosen[0]
    now = datetime.now(ZoneInfo(first["timezone"])).replace(tzinfo=None, second=0, microsecond=0)
    if start_date < now.date():
        raise HTTPException(422, "start_date is in the past")
    mornings = [
        max(datetime.combine(start_date + timedelta(days=n), day_start), now)
        for n in range(days)
    ]
    start = (
        (first["region_lat"], first["region_lon"])
        if start_lat is None
        else (start_lat, start_lon)
    )
    try:
        forecast = get_forecast(first["weather_query"])
    except WeatherError:
        forecast = []  # still useful without weather
    return {
        "region": first["region"],
        **build_plan(chosen, travel_times(), forecast, start, mornings, day_end),
    }
