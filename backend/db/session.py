import os
from functools import lru_cache

from sqlalchemy import create_engine


def database_url():
    """DATABASE_URL adjusted to use the psycopg 3 driver, or None if unset."""
    url = os.getenv("DATABASE_URL")
    if not url:
        return None
    for prefix in ("postgresql://", "postgres://"):
        if url.startswith(prefix):
            return "postgresql+psycopg://" + url[len(prefix):]
    return url


@lru_cache
def get_engine():
    # pre_ping replaces connections that a hosted database closed while idle.
    # Prepared statements are off because Supabase's transaction pooler (port 6543)
    # gives each transaction a different server connection.
    return create_engine(
        database_url(),
        pool_pre_ping=True,
        connect_args={"connect_timeout": 10, "prepare_threshold": None},
    )
