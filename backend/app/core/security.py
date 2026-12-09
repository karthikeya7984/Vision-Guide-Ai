"""Client authentication. A simple API key is enough for route synchronisation and
protects the paid AI endpoints from anonymous use."""

import secrets

from fastapi import Header

from app.core.config import Settings, get_settings
from app.core.errors import ServiceError
from fastapi import status


class Unauthorized(ServiceError):
    code = "UNAUTHORIZED"

    def __init__(self) -> None:
        super().__init__(
            "A valid API key is required for this endpoint.",
            status_code=status.HTTP_401_UNAUTHORIZED,
        )


def authenticate(x_api_key: str | None, settings: Settings) -> str:
    """Return the client identity ("guest" or the key id) or raise Unauthorized."""
    keys = settings.configured_api_keys()
    if not keys:
        if settings.allow_anonymous:
            return "guest"
        raise Unauthorized()
    if x_api_key is None:
        raise Unauthorized()
    for key in keys:
        if secrets.compare_digest(key, x_api_key):
            return f"key-{keys and list(keys).index(key)}"
    raise Unauthorized()


def require_api_key(
    x_api_key: str | None = Header(default=None, alias="X-API-Key"),
) -> str:
    """FastAPI dependency for protected endpoints."""
    return authenticate(x_api_key, get_settings())
