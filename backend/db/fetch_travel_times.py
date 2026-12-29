"""Refresh data/travel_times.json from OpenStreetMap roads (via OSRM).

Run after adding places:  python -m db.fetch_travel_times
Then load the result with: python -m db.seed

Times assume empty roads; the planner adds an allowance for traffic.
"""
import json

import requests

from db.seed import TRAVEL_FILE, load_seed

URL = "https://router.project-osrm.org/table/v1/driving/"


def fetch(places):
    coordinates = ";".join(f'{p["lon"]},{p["lat"]}' for p in places)
    response = requests.get(
        URL + coordinates,
        params={"annotations": "duration,distance"},
        headers={"User-Agent": "tourism-planner/1.0"},
        timeout=30,
    )
    response.raise_for_status()
    table = response.json()
    return [
        {
            "from": a["slug"],
            "to": b["slug"],
            "minutes": round(table["durations"][i][j] / 60, 1),
            "km": round(table["distances"][i][j] / 1000, 2),
        }
        for i, a in enumerate(places)
        for j, b in enumerate(places)
        if i != j and table["durations"][i][j] is not None
    ]


if __name__ == "__main__":
    rows = [row for region in load_seed() for row in fetch(region["places"])]
    lines = ",\n".join("  " + json.dumps(row) for row in rows)
    TRAVEL_FILE.write_text(f"[\n{lines}\n]\n", encoding="utf-8")
    print(f"Saved {len(rows)} travel times.")
