"""Finds hotels and addresses near a town, using OpenStreetMap's Nominatim.

Its usage policy allows one request per second and no search-as-you-type, so
requests are spaced out, results are remembered, and the app searches only when
the user asks. https://operations.osmfoundation.org/policies/nominatim/
"""
import logging
import threading
import time

import requests

log = logging.getLogger(__name__)

URL = "https://nominatim.openstreetmap.org/search"
AREA_DEGREES = 0.12  # about 13 km in each direction from the town centre
GAP_SECONDS = 1.1
MAX_WAITING = 5
MAX_REMEMBERED = 500

_cache = {}  # (region, query) -> results
_lock = threading.Lock()
_slots = threading.BoundedSemaphore(MAX_WAITING)
_last_request = 0.0


class SearchError(Exception):
    """The search could not be done."""


def _request(query, lat, lon):
    global _last_request
    with _lock:
        time.sleep(max(0, _last_request + GAP_SECONDS - time.monotonic()))
        _last_request = time.monotonic()
        try:
            response = requests.get(
                URL,
                params={
                    "q": query,
                    "format": "jsonv2",
                    "limit": 6,
                    "bounded": 1,
                    "viewbox": f"{lon - AREA_DEGREES},{lat + AREA_DEGREES},"
                    f"{lon + AREA_DEGREES},{lat - AREA_DEGREES}",
                },
                headers={"User-Agent": "tourism-planner/1.0", "Accept-Language": "en"},
                timeout=8,
            )
            response.raise_for_status()
            return response.json()
        except (requests.RequestException, ValueError) as exc:
            log.warning("Hotel search failed: %s", type(exc).__name__)
            raise SearchError("Search is unavailable right now") from None


def _result(item):
    name, _, address = item["display_name"].partition(", ")
    return {
        "name": name,
        "address": address,
        "lat": float(item["lat"]),
        "lon": float(item["lon"]),
    }


def search_near(region_slug, lat, lon, query):
    """Return up to 6 matches near the town, best first."""
    key = region_slug, " ".join(query.casefold().split())
    if key in _cache:
        return _cache[key]
    if not _slots.acquire(blocking=False):
        raise SearchError("Search is busy, please try again")
    try:
        results = [_result(item) for item in _request(query, lat, lon)]
    finally:
        _slots.release()
    if len(_cache) >= MAX_REMEMBERED:
        _cache.clear()
    _cache[key] = results
    return results
