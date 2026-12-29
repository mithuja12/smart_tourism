"""Reuses Gemini advice until the situation at a place changes.

Only the latest advice per place is kept: in memory, and in Postgres so that it
survives a restart. The database copy is optional and never fails a request.
"""
import logging

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from db.models import Advice
from db.session import database_url, get_engine
from services.ai_service import get_ai_recommendation
from services.place_service import is_open

log = logging.getLogger(__name__)

_memory = {}  # place slug -> (situation, text)


def _situation(place, now, crowd, weather):
    """Advice stays valid while this is unchanged."""
    part = ("night", "morning", "afternoon", "evening")[now.hour // 6]
    state = "open" if is_open(place, now) else "closed"
    return f'{now.date()}|{part}|{state}|{crowd["crowd_level"]}|{weather["condition"]}'


def _load(slug, situation):
    if not database_url():
        return None
    try:
        with Session(get_engine()) as session:
            return session.scalar(
                select(Advice.text).where(
                    Advice.place_slug == slug, Advice.situation == situation
                )
            )
    except SQLAlchemyError as exc:
        log.warning("Could not read saved advice: %s", type(exc).__name__)
        return None


def _save(slug, situation, text):
    if not database_url():
        return
    values = {"situation": situation, "text": text}
    query = insert(Advice).values(place_slug=slug, **values)
    query = query.on_conflict_do_update(index_elements=["place_slug"], set_=values)
    try:
        with Session(get_engine()) as session, session.begin():
            session.execute(query)
    except SQLAlchemyError as exc:
        log.warning("Could not save advice: %s", type(exc).__name__)


def get_advice(place, now, crowd, weather):
    """Return (text, source), where source is "gemini" or "rules"."""
    slug, situation = place["slug"], _situation(place, now, crowd, weather)
    remembered = _memory.get(slug)
    if remembered and remembered[0] == situation:
        return remembered[1], "gemini"

    text = _load(slug, situation)
    if text is None:
        text, source = get_ai_recommendation(
            place, now, crowd, weather
        )
        if source != "gemini":
            return text, source  # not saved, so Gemini is tried again next time
        _save(slug, situation, text)
    _memory[slug] = (situation, text)
    return text, "gemini"
