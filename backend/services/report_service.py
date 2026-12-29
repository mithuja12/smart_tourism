"""Visitor waiting time reports, and what they teach the crowd estimate.

Each report is compared with what the rules expected at that moment, so a report
from a busy holiday also says something useful about an ordinary weekday. A few
reports only nudge the estimate; many consistent ones move it most of the way.
"""
import logging
import threading
import time
from collections import defaultdict
from datetime import datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from db.models import WaitReport
from db.session import database_url, get_engine

log = logging.getLogger(__name__)

CACHE_SECONDS = 5 * 60
KEEP_DAYS = 365
MAX_REPORTS = 20_000
HALF_LIFE_DAYS = 90  # a report this old counts half as much as a new one
PRIOR_REPORTS = 3  # the rules count as much as this many visitors
MAX_RATIO = 4  # limits what one extreme or fake report can do
HOUR_WEIGHT = {0: 1.0, 1: 0.5, 2: 0.25}  # by distance from the reported hour

# The API is public, so limit how fast one visitor, or everyone, can report.
VISITOR_SECONDS = 30 * 60
PLACE_LIMIT, PLACE_SECONDS = 30, 60 * 60

_cache = {}  # database url -> (loaded_at, corrections)
_recent = defaultdict(list)  # limited key -> times of recent reports
_lock = threading.Lock()


class TooManyReports(Exception):
    pass


class ReportsUnavailable(Exception):
    pass


def learn(reports, now):
    """Return {slug: {hour: (factor, reports used)}}.

    `reports` holds (slug, visited_at, hour, wait_minutes, expected_minutes).
    """
    weights = defaultdict(float)
    ratios = defaultdict(float)
    counts = defaultdict(int)
    for slug, visited_at, hour, waited, expected in reports:
        age = max(0, (now - visited_at).total_seconds() / 86400)
        recency = 0.5 ** (age / HALF_LIFE_DAYS)
        ratio = min(MAX_RATIO, waited / expected)
        for distance, closeness in HOUR_WEIGHT.items():
            for other in {hour - distance, hour + distance}:
                key = slug, other
                weights[key] += recency * closeness
                ratios[key] += recency * closeness * ratio
                counts[key] += 1

    result = defaultdict(dict)
    for (slug, hour), weight in weights.items():
        factor = (PRIOR_REPORTS + ratios[slug, hour]) / (PRIOR_REPORTS + weight)
        result[slug][hour] = factor, counts[slug, hour]
    return dict(result)


def corrections():
    """What visitors taught us so far. Empty if there is no usable database."""
    url = database_url()
    if not url:
        return {}
    saved = _cache.get(url)
    if saved and time.monotonic() - saved[0] < CACHE_SECONDS:
        return saved[1]
    now = datetime.now(timezone.utc)
    query = (
        select(
            WaitReport.place_slug, WaitReport.visited_at, WaitReport.hour,
            WaitReport.wait_minutes, WaitReport.expected_minutes,
        )
        .where(WaitReport.visited_at > now - timedelta(days=KEEP_DAYS))
        .order_by(WaitReport.visited_at.desc())
        .limit(MAX_REPORTS)
    )
    try:
        with Session(get_engine()) as session:
            learned = learn(session.execute(query).all(), now)
    except SQLAlchemyError as exc:  # estimates still work without reports
        log.warning("Could not read visitor reports: %s", type(exc).__name__)
        learned = saved[1] if saved else {}
    _cache[url] = time.monotonic(), learned
    return learned


def _claim(slug, visitor):
    """Count this report against the limits. Returns a function to undo that."""
    now = time.monotonic()
    limits = {(slug, visitor): (1, VISITOR_SECONDS), (slug, None): (PLACE_LIMIT, PLACE_SECONDS)}
    with _lock:
        for key in list(_recent):
            _recent[key] = [t for t in _recent[key] if now - t < PLACE_SECONDS]
            if not _recent[key]:
                del _recent[key]
        for key, (limit, seconds) in limits.items():
            if sum(now - t < seconds for t in _recent.get(key, ())) >= limit:
                raise TooManyReports
        for key in limits:
            _recent[key].append(now)

    def undo():
        with _lock:
            for key in limits:
                if now in _recent.get(key, ()):
                    _recent[key].remove(now)

    return undo


def save_report(place, visited_at, wait_minutes, expected_minutes, visitor):
    """Save one report. `visitor` only limits repeats and is never stored."""
    url = database_url()
    if not url:
        raise ReportsUnavailable
    undo = _claim(place["slug"], visitor)
    try:
        with Session(get_engine()) as session, session.begin():
            session.add(WaitReport(
                place_slug=place["slug"],
                visited_at=visited_at,
                hour=visited_at.hour,
                wait_minutes=wait_minutes,
                expected_minutes=expected_minutes,
            ))
    except SQLAlchemyError as exc:
        undo()
        log.warning("Could not save a visitor report: %s", type(exc).__name__)
        raise ReportsUnavailable from None
    _cache.pop(url, None)  # so the visitor sees the effect at once
