"""Helps when a search does not match a place that we cover."""
from difflib import SequenceMatcher
from math import asin, cos, radians, sin, sqrt

from services.search_service import search_near

SIMILAR = 0.72  # high enough that unrelated names are not suggested


def km_between(a, b):
    lat1, lon1, lat2, lon2 = map(radians, (a["lat"], a["lon"], b["lat"], b["lon"]))
    h = sin((lat2 - lat1) / 2) ** 2 + cos(lat1) * cos(lat2) * sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371 * asin(sqrt(h))


def _similarity(query, name):
    """Compare with the full name, and with its parts so "piller" finds "Pillar Rocks"."""
    query, name = query.casefold(), name.casefold()
    return max(SequenceMatcher(None, query, part).ratio() for part in (name, *name.split()))


def look_up(query, places):
    """Return similar names that we cover, or else real places on the map nearby."""
    ranked = sorted(((_similarity(query, p["name"]), p["name"]) for p in places), reverse=True)
    similar = [name for score, name in ranked if score >= SIMILAR][:3]
    if similar:
        return {"did_you_mean": similar, "on_map": []}
    town = places[0]
    found = search_near(town["region_slug"], town["region_lat"], town["region_lon"], query)
    on_map = []
    for item in found[:3]:
        nearest = min(places, key=lambda p: km_between(item, p))
        on_map.append({**item, "nearest": nearest["name"], "nearest_km": round(km_between(item, nearest), 1)})
    return {"did_you_mean": [], "on_map": on_map}
