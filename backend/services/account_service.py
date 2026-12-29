"""Trips and favourite places saved by signed-in users.

Every query is limited to one user's id, so nobody can reach another's data.
"""
from sqlalchemy import delete, func, select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.orm import Session

from db.models import Favourite, SavedTrip
from db.session import get_engine

MAX_TRIPS = 50


class TooManyTrips(Exception):
    pass


def list_trips(user):
    query = select(SavedTrip).where(SavedTrip.user_id == user).order_by(SavedTrip.id.desc())
    with Session(get_engine()) as session:
        return [
            {"id": t.id, "title": t.title, "saved_at": t.saved_at.isoformat(), "plan": t.plan}
            for t in session.scalars(query)
        ]


def save_trip(user, title, plan):
    with Session(get_engine()) as session, session.begin():
        count = select(func.count()).select_from(SavedTrip).where(SavedTrip.user_id == user)
        if session.scalar(count) >= MAX_TRIPS:
            raise TooManyTrips
        trip = SavedTrip(user_id=user, title=title, plan=plan)
        session.add(trip)
        session.flush()
        return trip.id


def delete_trip(user, trip_id):
    """Return whether the user had such a trip."""
    query = delete(SavedTrip).where(SavedTrip.user_id == user, SavedTrip.id == trip_id)
    with Session(get_engine()) as session, session.begin():
        return session.execute(query).rowcount > 0


def list_favourites(user):
    query = select(Favourite.place_slug).where(Favourite.user_id == user)
    with Session(get_engine()) as session:
        return sorted(session.scalars(query))


def set_favourite(user, slug, on):
    values = {"user_id": user, "place_slug": slug}
    query = (
        insert(Favourite).values(**values).on_conflict_do_nothing()
        if on
        else delete(Favourite).filter_by(**values)
    )
    with Session(get_engine()) as session, session.begin():
        session.execute(query)
