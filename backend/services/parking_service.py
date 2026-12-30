"""Mapped parking near a place, and what visitors say about finding a space.

Nobody counts the free spaces, so the app never shows a number of them.
"""
import json
import logging
import time
from collections import Counter
from datetime import datetime, timedelta, timezone
from functools import lru_cache

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from db.models import ParkingReport
from db.seed import DATA
from db.session import database_url, get_engine
from services.lookup_service import km_between
from services.report_service import CACHE_SECONDS, MAX_REPORTS, ReportsUnavailable, claim

log = logging.getLogger(__name__)

ANSWERS = ("easy", "hard", "full")
MAX_METRES = 500  # further than this is not parking for the place
RECENT_HOURS = 2
KEEP_DAYS = 90

_cache = {}  # database url -> (loaded_at, reports)


@lru_cache
def _parking_areas():
    """From OpenStreetMap, without areas marked private or closed to the public."""
    return json.loads((DATA / "parking.json").read_text(encoding="utf-8"))


def nearest_parking(place):
    """The closest mapped parking, or None if there is none nearby."""
    area = min(_parking_areas(), key=lambda area: km_between(place, area))
    metres = km_between(place, area) * 1000  # in a straight line
    if metres > MAX_METRES:
        return None
    return {"lat": area["lat"], "lon": area["lon"], "metres": max(10, round(metres / 10) * 10)}


def summarise(reports, now):
    """Count the answers from the last hours or, without any, from this time of day.

    `reports` holds (visited_at, local hour, answer) for one place, and `now` is
    the local time there.
    """
    reports = [r for r in reports if r[0] <= now]
    recent = [r for r in reports if now - r[0] <= timedelta(hours=RECENT_HOURS)]
    chosen = recent or [r for r in reports if abs(r[1] - now.hour) <= 1]
    if not chosen:
        return None
    counts = Counter(answer for _, _, answer in chosen)
    return {
        "when": "recent" if recent else "usual",
        **{answer: counts[answer] for answer in ANSWERS},
    }


def _load_reports():
    """Return {slug: reports}. Empty if there is no usable database."""
    url = database_url()
    if not url:
        return {}
    saved = _cache.get(url)
    if saved and time.monotonic() - saved[0] < CACHE_SECONDS:
        return saved[1]
    query = (
        select(
            ParkingReport.place_slug, ParkingReport.visited_at,
            ParkingReport.hour, ParkingReport.answer,
        )
        .where(ParkingReport.visited_at > datetime.now(timezone.utc) - timedelta(days=KEEP_DAYS))
        .order_by(ParkingReport.visited_at.desc())
        .limit(MAX_REPORTS)
    )
    try:
        found = {}
        with Session(get_engine()) as session:
            for slug, *report in session.execute(query):
                found.setdefault(slug, []).append(tuple(report))
    except SQLAlchemyError as exc:  # the rest of the page works without reports
        log.warning("Could not read parking reports: %s", type(exc).__name__)
        found = saved[1] if saved else {}
    _cache[url] = time.monotonic(), found
    return found


def parking_info(place, now):
    return {
        "nearest": nearest_parking(place),
        "reports": summarise(_load_reports().get(place["slug"], []), now),
    }


def save_parking_report(place, visited_at, answer, visitor):
    """Save one report. `visitor` only limits repeats and is never stored."""
    url = database_url()
    if not url:
        raise ReportsUnavailable
    # Counted apart from waiting times, so a visitor can report both.
    undo = claim(f"parking:{place['slug']}", visitor)
    try:
        with Session(get_engine()) as session, session.begin():
            session.add(ParkingReport(
                place_slug=place["slug"],
                visited_at=visited_at,
                hour=visited_at.hour,
                answer=answer,
            ))
    except SQLAlchemyError as exc:
        undo()
        log.warning("Could not save a parking report: %s", type(exc).__name__)
        raise ReportsUnavailable from None
    _cache.pop(url, None)  # so the visitor sees the effect at once
