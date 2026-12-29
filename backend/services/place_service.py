"""Reads places and travel times from Postgres, or from data/ if none is set."""
import logging
import time
from functools import wraps

from sqlalchemy import select
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session, aliased, joinedload

from db.models import Place, Region, TravelTime
from db.seed import load_seed, load_travel_times
from db.session import database_url, get_engine

log = logging.getLogger(__name__)

CACHE_SECONDS = 5 * 60  # places rarely change, and the database may be far away


def _cached(load):
    """Remember the result of `load` for a while, separately per database."""
    saved = {}

    @wraps(load)
    def wrapper():
        url = database_url()
        if url not in saved or time.monotonic() - saved[url][0] > CACHE_SECONDS:
            try:
                data = load()
            except OperationalError:
                if url not in saved:
                    raise
                log.warning("Database unreachable, reusing the last known places")
                data = saved[url][1]
            saved[url] = (time.monotonic(), data)
        return saved[url][1]

    return wrapper


PLACE_FIELDS = (
    "slug", "name", "category", "popularity", "lat", "lon", "opens", "closes",
    "hours_verified", "visit_minutes", "note",
)


def _to_dict(place, region, seasons):
    return {
        **{field: place[field] for field in PLACE_FIELDS},
        "region": region["name"],
        "region_slug": region["slug"],
        "region_lat": region["lat"],
        "region_lon": region["lon"],
        "state": region["state"],
        "weather_query": region["weather_query"],
        "timezone": region["timezone"],
        "seasons": tuple(
            (s["name"], s["starts"], s["ends"], s["factor"]) for s in seasons
        ),
    }


@_cached
def list_places():
    if not database_url():
        return [
            _to_dict(p, r, r["seasons"]) for r in load_seed() for p in r["places"]
        ]
    with Session(get_engine()) as session:
        rows = session.scalars(
            select(Place)
            .options(joinedload(Place.region).selectinload(Region.seasons))
            .order_by(Place.id)
        )
        return [
            _to_dict(vars(p), vars(p.region), [vars(s) for s in p.region.seasons])
            for p in rows
        ]


def is_open(place, now):
    """Whether local time `now` is within the listed (often unverified) hours."""
    return place["opens"] <= now.strftime("%H:%M") < place["closes"]


def _normalise(text):
    return " ".join(text.replace("\u2019", "'").casefold().split())


def find_place(name):
    """Match by name or slug, ignoring case. Returns None if unknown."""
    wanted = _normalise(name)
    for place in list_places():
        if wanted in (_normalise(place["name"]), place["slug"]):
            return place
    return None


@_cached
def travel_times():
    """Return {(from_slug, to_slug): minutes} on empty roads."""
    if not database_url():
        return {(t["from"], t["to"]): t["minutes"] for t in load_travel_times()}
    start, end = aliased(Place), aliased(Place)
    query = (
        select(start.slug, end.slug, TravelTime.minutes)
        .join(start, TravelTime.from_place_id == start.id)
        .join(end, TravelTime.to_place_id == end.id)
    )
    with Session(get_engine()) as session:
        return {(a, b): minutes for a, b, minutes in session.execute(query)}
