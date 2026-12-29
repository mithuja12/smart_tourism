"""Create the tables and load the files in data/. Safe to run repeatedly.

Usage, from the backend folder:  python -m db.seed
"""
import json
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import select, text
from sqlalchemy.orm import Session

from db.models import Base, Place, Region, Season, TravelTime
from db.session import database_url, get_engine

DATA = Path(__file__).resolve().parent.parent / "data"
SEED_FILE = DATA / "places.json"
TRAVEL_FILE = DATA / "travel_times.json"


def load_seed():
    return json.loads(SEED_FILE.read_text(encoding="utf-8"))


def load_travel_times():
    return json.loads(TRAVEL_FILE.read_text(encoding="utf-8"))


def _upsert(session, model, values):
    row = session.scalar(select(model).where(model.slug == values["slug"]))
    if row is None:
        row = model(**values)
        session.add(row)
    else:
        for key, value in values.items():
            setattr(row, key, value)
    session.flush()
    return row


def seed(engine):
    Base.metadata.create_all(engine)
    ids = {}
    with Session(engine) as session, session.begin():
        for item in load_seed():
            region_values = {k: v for k, v in item.items() if k not in ("places", "seasons")}
            region = _upsert(session, Region, region_values)
            region.seasons = [Season(**season) for season in item["seasons"]]
            for place in item["places"]:
                row = _upsert(session, Place, {**place, "region_id": region.id})
                ids[row.slug] = row.id
        for item in load_travel_times():
            session.merge(
                TravelTime(
                    from_place_id=ids[item["from"]],
                    to_place_id=ids[item["to"]],
                    minutes=item["minutes"],
                    km=item["km"],
                )
            )
        # Supabase can expose tables through a public web API. Row level security
        # with no policies blocks that; the owner (this app) is not affected.
        for table in Base.metadata.tables:
            session.execute(text(f"ALTER TABLE {table} ENABLE ROW LEVEL SECURITY"))
    return len(ids)


if __name__ == "__main__":
    load_dotenv()
    if not database_url():
        raise SystemExit("Set DATABASE_URL in backend/.env first.")
    print(f"Loaded {seed(get_engine())} places.")
