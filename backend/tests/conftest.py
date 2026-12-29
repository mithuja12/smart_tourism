import pytest

import main  # noqa: F401  (loads .env now, so the fixture below can undo it)


@pytest.fixture(autouse=True)
def no_real_services(monkeypatch):
    """Keep tests away from the real database and paid APIs in backend/.env."""
    for name in ("DATABASE_URL", "GEMINI_API_KEY", "OPENWEATHER_API_KEY", "SUPABASE_URL"):
        monkeypatch.delenv(name, raising=False)
