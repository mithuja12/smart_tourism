import json
from datetime import date, datetime, time, timedelta
from typing import Annotated, Literal
from zoneinfo import ZoneInfo

from dotenv import load_dotenv
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Query, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field
from sqlalchemy.exc import OperationalError

from db.session import database_url
from services import account_service
from services.advice_service import get_advice
from services.alternative_service import find_alternatives
from services.auth_service import User
from services.crowd_service import estimate_crowd
from services.lookup_service import look_up
from services.outlook_service import better_hour, hourly_outlook
from services.parking_service import parking_info, save_parking_report
from services.place_service import find_place, is_open, list_places, travel_times
from services.planner_service import build_plan
from services.report_service import (
    ReportsUnavailable,
    TooManyReports,
    corrections,
    save_report,
)
from services.search_service import SearchError, search_near
from services.weather_service import WeatherError, get_forecast, get_weather

MAX_PLAN_BYTES = 100_000

load_dotenv()

app = FastAPI(
    title="Smart Tourism AI Backend",
    description="Destination intelligence for tourist places",
    version="2.0.0",
)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # Public API without cookies
    allow_methods=["GET", "POST", "PUT", "DELETE"],
    allow_headers=["*"],
)


@app.exception_handler(SearchError)
@app.exception_handler(WeatherError)
def service_failed(request: Request, exc: Exception):
    return JSONResponse(status_code=503, content={"detail": str(exc)})


@app.exception_handler(OperationalError)
def database_failed(request: Request, exc: OperationalError):
    return JSONResponse(status_code=503, content={"detail": "Database is unavailable"})


@app.exception_handler(ReportsUnavailable)
def reports_failed(request: Request, exc: ReportsUnavailable):
    return JSONResponse(status_code=503, content={"detail": "Reports cannot be saved right now"})


@app.exception_handler(TooManyReports)
def too_many_reports(request: Request, exc: TooManyReports):
    return JSONResponse(
        status_code=429,
        content={"detail": "This place was reported just now. Please try again later."},
    )


def _place_or_404(name):
    place = find_place(name)
    if place is None:
        raise HTTPException(404, f'"{name}" is not covered yet')
    return place


def _local_now(place):
    return datetime.now(ZoneInfo(place["timezone"]))


def _alternatives(place, crowd, now, condition):
    return find_alternatives(
        place, crowd, now, list_places(), travel_times(), condition, corrections()
    )


@app.get("/")
def home():
    return {"message": "Smart Tourism AI Backend is Running!"}


def _public(place):
    keys = (
        "slug", "name", "category", "region", "region_slug", "state", "lat", "lon",
        "opens", "closes", "hours_verified", "visit_minutes", "note",
    )
    return {key: place[key] for key in keys}


def _forecast_or_empty(place):
    try:
        return get_forecast(place["weather_query"])
    except WeatherError:
        return []  # still useful without weather


@app.get("/places")
def places():
    return [_public(place) for place in list_places()]


@app.get("/now")
def now_in(region: str):
    """Every place in a region with its estimate for this moment."""
    found = _region_or_404(region)
    try:
        current = get_weather(found[0]["weather_query"])
    except WeatherError:
        current = None  # the list is still useful without weather
    now, learned = _local_now(found[0]), corrections()
    forecast = _forecast_or_empty(found[0])
    result = []
    for place in found:
        crowd = estimate_crowd(now, place, current["condition"] if current else "", learned)
        open_now = is_open(place, now)
        result.append({
            **_public(place),
            "open_now": open_now,
            "better_hour": (
                better_hour(place, now, crowd, forecast, learned) if open_now else None
            ),
            "crowd_level": crowd["crowd_level"],
            "crowd_percentage": crowd["crowd_percentage"],
            "wait_minutes": crowd["wait_minutes"],
        })
    return {"weather": current, "places": result}


@app.get("/weather")
def weather(city: str):
    return get_weather(city)


@app.get("/crowd")
def crowd(destination: str):
    place = _place_or_404(destination)
    return estimate_crowd(_local_now(place), place, learned=corrections())


@app.get("/tourism")
def tourism(destination: str):
    place = _place_or_404(destination)
    current_weather = get_weather(place["weather_query"])
    now = _local_now(place)
    current_crowd = estimate_crowd(now, place, current_weather["condition"], corrections())
    advice, advice_source = get_advice(place, now, current_crowd, current_weather)
    open_now, forecast = is_open(place, now), _forecast_or_empty(place)
    return {
        "destination": place["name"],
        "slug": place["slug"],
        "note": place["note"],
        "visit_minutes": place["visit_minutes"],
        "outlook": hourly_outlook(place, now, forecast, corrections()),
        "better_hour": (
            better_hour(place, now, current_crowd, forecast, corrections())
            if open_now else None
        ),
        "city": place["region"],
        "weather": current_weather,
        "open_now": open_now,
        "opens": place["opens"],
        "closes": place["closes"],
        "hours_verified": place["hours_verified"],
        "crowd": current_crowd,
        "parking": parking_info(place, now),
        "alternatives": _alternatives(place, current_crowd, now, current_weather["condition"]),
        "ai_recommendation": advice,
        "ai_source": advice_source,
    }


def _region_or_404(slug):
    """All places in a region."""
    found = [p for p in list_places() if p["region_slug"] == slug.casefold()]
    if not found:
        raise HTTPException(404, f'"{slug}" is not covered yet')
    return found


@app.get("/search")
def search(region: str, q: Annotated[str, Query(max_length=100)]):
    """Hotels, roads and landmarks near a town, to start a plan from."""
    town = _region_or_404(region)[0]
    if len(q.strip()) < 3:
        raise HTTPException(422, "Type at least 3 letters")
    return search_near(town["region_slug"], town["region_lat"], town["region_lon"], q.strip())


@app.get("/lookup")
def lookup(region: str, q: Annotated[str, Query(max_length=100)]):
    """What a search that matched nothing may have meant."""
    places = _region_or_404(region)
    if len(q.strip()) < 3:
        raise HTTPException(422, "Type at least 3 letters")
    return look_up(q.strip(), places)


@app.get("/plan")
def plan(
    region: str,
    start_date: date,
    days: Annotated[int, Query(ge=1, le=5)] = 2,
    place: Annotated[list[str] | None, Query(max_length=30)] = None,
    day_start: time = time(8, 0),
    day_end: time = time(18, 30),
    start_lat: Annotated[float | None, Query(ge=-90, le=90)] = None,
    start_lon: Annotated[float | None, Query(ge=-180, le=180)] = None,
):
    """Timed plan for a region. Repeat `place` (slug) to choose places."""
    chosen = _region_or_404(region)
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
    forecast = _forecast_or_empty(first)
    return {
        "region": first["region"],
        **build_plan(chosen, travel_times(), forecast, start, mornings, day_end, corrections()),
    }


class WaitReportIn(BaseModel):
    place: str = Field(max_length=100)
    wait_minutes: int = Field(ge=0, le=240)
    hours_ago: int = Field(default=0, ge=0, le=12)


def _visitor(request):
    """The caller's address. Hosts such as Render put it in X-Forwarded-For."""
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    return forwarded[:64] or (request.client.host if request.client else "")


@app.post("/reports", status_code=201)
def report_wait(report: WaitReportIn, request: Request):
    """Save how long a visitor waited, and return the updated crowd estimate."""
    place = _place_or_404(report.place)
    now = _local_now(place)
    try:
        condition = get_weather(place["weather_query"])["condition"]
    except WeatherError:
        condition = ""
    visited_at = now - timedelta(hours=report.hours_ago)
    # Current weather says little about a visit from hours ago.
    expected = estimate_crowd(visited_at, place, "" if report.hours_ago else condition)
    save_report(
        place, visited_at, report.wait_minutes, expected["wait_minutes"], _visitor(request)
    )
    crowd = estimate_crowd(now, place, condition, corrections())
    return {
        "crowd": crowd,
        "alternatives": _alternatives(place, crowd, now, condition),
        "better_hour": (
            better_hour(place, now, crowd, _forecast_or_empty(place), corrections())
            if is_open(place, now) else None
        ),
    }


class ParkingReportIn(BaseModel):
    place: str = Field(max_length=100)
    answer: Literal["easy", "hard", "full"]
    hours_ago: int = Field(default=0, ge=0, le=12)


@app.post("/parking-reports", status_code=201)
def report_parking(report: ParkingReportIn, request: Request):
    """Save how hard it was to park, and return what visitors say now."""
    place = _place_or_404(report.place)
    now = _local_now(place)
    visited_at = now - timedelta(hours=report.hours_ago)
    save_parking_report(place, visited_at, report.answer, _visitor(request))
    return {"parking": parking_info(place, now)}


def _needs_database():
    if not database_url():
        raise HTTPException(503, "Accounts need a database")


account = APIRouter(prefix="/me", dependencies=[Depends(_needs_database)])


class TripIn(BaseModel):
    title: str = Field(min_length=1, max_length=100)
    plan: dict


@account.get("/trips")
def my_trips(user: User):
    return account_service.list_trips(user)


@account.post("/trips", status_code=201)
def save_my_trip(trip: TripIn, user: User):
    if len(json.dumps(trip.plan)) > MAX_PLAN_BYTES:
        raise HTTPException(413, "This trip is too large to save")
    try:
        return {"id": account_service.save_trip(user, trip.title, trip.plan)}
    except account_service.TooManyTrips:
        raise HTTPException(409, "You have too many saved trips. Delete one first.") from None


@account.delete("/trips/{trip_id}", status_code=204)
def delete_my_trip(trip_id: int, user: User):
    if not account_service.delete_trip(user, trip_id):
        raise HTTPException(404, "Trip not found")


@account.get("/favourites")
def my_favourites(user: User):
    return account_service.list_favourites(user)


@account.put("/favourites/{slug}", status_code=204)
def add_my_favourite(slug: str, user: User):
    account_service.set_favourite(user, _place_or_404(slug)["slug"], True)


@account.delete("/favourites/{slug}", status_code=204)
def remove_my_favourite(slug: str, user: User):
    account_service.set_favourite(user, slug, False)


app.include_router(account)
