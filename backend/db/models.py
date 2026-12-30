from datetime import datetime

from sqlalchemy import DateTime, ForeignKey, func
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, relationship


class Base(DeclarativeBase):
    pass


class Region(Base):
    __tablename__ = "regions"

    id: Mapped[int] = mapped_column(primary_key=True)
    slug: Mapped[str] = mapped_column(unique=True)
    name: Mapped[str]
    state: Mapped[str]
    weather_query: Mapped[str]
    timezone: Mapped[str]
    lat: Mapped[float]
    lon: Mapped[float]
    places: Mapped[list["Place"]] = relationship(back_populates="region")
    seasons: Mapped[list["Season"]] = relationship(cascade="all, delete-orphan")


class Season(Base):
    """A busy period that repeats every year, such as summer."""

    __tablename__ = "seasons"

    id: Mapped[int] = mapped_column(primary_key=True)
    region_id: Mapped[int] = mapped_column(ForeignKey("regions.id"), index=True)
    name: Mapped[str]
    starts: Mapped[str]  # "MM-DD"
    ends: Mapped[str]  # "MM-DD"; earlier than starts if it runs over New Year
    factor: Mapped[float]


class Place(Base):
    __tablename__ = "places"

    id: Mapped[int] = mapped_column(primary_key=True)
    region_id: Mapped[int] = mapped_column(ForeignKey("regions.id"), index=True)
    slug: Mapped[str] = mapped_column(unique=True)
    name: Mapped[str]
    category: Mapped[str]
    popularity: Mapped[float] = mapped_column(default=1.0)
    lat: Mapped[float]
    lon: Mapped[float]
    opens: Mapped[str]  # local time, "HH:MM"
    closes: Mapped[str]
    hours_verified: Mapped[bool] = mapped_column(default=False)
    visit_minutes: Mapped[int]
    note: Mapped[str] = mapped_column(default="")
    region: Mapped[Region] = relationship(back_populates="places")


class TravelTime(Base):
    """Driving time between two places on empty roads."""

    __tablename__ = "travel_times"

    from_place_id: Mapped[int] = mapped_column(ForeignKey("places.id"), primary_key=True)
    to_place_id: Mapped[int] = mapped_column(ForeignKey("places.id"), primary_key=True)
    minutes: Mapped[float]
    km: Mapped[float]


class WaitReport(Base):
    """How long a visitor says they waited. Holds nothing about the visitor."""

    __tablename__ = "wait_reports"

    id: Mapped[int] = mapped_column(primary_key=True)
    place_slug: Mapped[str] = mapped_column(ForeignKey("places.slug"), index=True)
    visited_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    hour: Mapped[int]  # local hour at the place
    wait_minutes: Mapped[int]
    expected_minutes: Mapped[int]  # what the rules alone estimated for that time


class ParkingReport(Base):
    """How hard a visitor says parking was. Holds nothing about the visitor."""

    __tablename__ = "parking_reports"

    id: Mapped[int] = mapped_column(primary_key=True)
    place_slug: Mapped[str] = mapped_column(ForeignKey("places.slug"), index=True)
    visited_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    hour: Mapped[int]  # local hour at the place
    answer: Mapped[str]  # "easy", "hard" or "full"


class SavedTrip(Base):
    """A plan that a signed-in user kept."""

    __tablename__ = "saved_trips"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[str] = mapped_column(index=True)  # from Supabase Auth
    title: Mapped[str]
    plan: Mapped[dict] = mapped_column(JSONB)
    saved_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )


class Favourite(Base):
    __tablename__ = "favourites"

    user_id: Mapped[str] = mapped_column(primary_key=True)
    place_slug: Mapped[str] = mapped_column(ForeignKey("places.slug"), primary_key=True)


class Advice(Base):
    """The latest Gemini advice for a place, and the situation it was for."""

    __tablename__ = "advice"

    place_slug: Mapped[str] = mapped_column(ForeignKey("places.slug"), primary_key=True)
    situation: Mapped[str]
    text: Mapped[str]
