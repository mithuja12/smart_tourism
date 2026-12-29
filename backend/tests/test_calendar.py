from datetime import date

import pytest

from db.seed import load_seed
from services.calendar_service import day_effect

SEASONS = tuple(
    (s["name"], s["starts"], s["ends"], s["factor"]) for s in load_seed()[0]["seasons"]
)


@pytest.mark.parametrize("day, factor, reasons", [
    (date(2027, 2, 10), 1.0, ()),  # ordinary Wednesday
    (date(2027, 2, 13), 1.35, ("Weekend",)),
    (date(2027, 1, 26), 1.35, ("Republic Day",)),  # a Tuesday on its own
    (date(2027, 1, 15), 1.6, ("Pongal", "Long weekend")),  # Friday to Sunday
    (date(2027, 1, 14), 1.0, ()),  # the day before it
    (date(2026, 12, 30), 1.4, ("Christmas and New Year season",)),
    (date(2027, 1, 1), 1.6 * 1.4,
     ("New Year's Day", "Long weekend", "Christmas and New Year season")),
    (date(2027, 1, 4), 1.0, ()),  # season is over
    (date(2027, 5, 12), 1.3, ("Summer season",)),
])
def test_day_effect(day, factor, reasons):
    assert day_effect(day, "Tamil Nadu", SEASONS) == (pytest.approx(factor), reasons)


def test_holidays_depend_on_the_state():
    pongal = date(2027, 1, 15)
    assert day_effect(pongal, "Tamil Nadu")[0] > day_effect(pongal, "Kerala")[0]
