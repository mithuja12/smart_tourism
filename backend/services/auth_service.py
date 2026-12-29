"""Checks the sign-in tokens that Supabase Auth gives to users of the app."""
import logging
import os
from functools import lru_cache
from typing import Annotated

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

log = logging.getLogger(__name__)
_bearer = HTTPBearer(auto_error=False)


@lru_cache
def _keys(url):
    """Supabase's public keys. The client downloads and remembers them."""
    return jwt.PyJWKClient(f"{url}/auth/v1/.well-known/jwks.json", timeout=10)


def _signing_key(url, token):
    return _keys(url).get_signing_key_from_jwt(token).key


def current_user(credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)]):
    """The id of the signed-in user. Anything invalid is a 401."""
    url = os.getenv("SUPABASE_URL", "").rstrip("/")
    if not url:
        raise HTTPException(503, "Accounts are not set up on this server")
    if credentials is None:
        raise HTTPException(401, "Please sign in")
    token = credentials.credentials
    try:
        claims = jwt.decode(
            token,
            _signing_key(url, token),
            algorithms=["ES256", "RS256"],
            audience="authenticated",
            issuer=f"{url}/auth/v1",
            options={"require": ["exp", "sub"]},
        )
    except jwt.PyJWKClientConnectionError:
        log.warning("Could not download the Supabase sign-in keys")
        raise HTTPException(503, "Sign-in could not be checked, please try again") from None
    except jwt.PyJWTError:
        raise HTTPException(401, "Please sign in again") from None
    return claims["sub"]


User = Annotated[str, Depends(current_user)]
