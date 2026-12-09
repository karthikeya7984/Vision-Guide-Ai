from fastapi import APIRouter, Depends
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.database.db import get_db
from app.models.schemas import HealthResponse

router = APIRouter(tags=["health"])


@router.get("/health", response_model=HealthResponse)
def health(db: Session = Depends(get_db), settings: Settings = Depends(get_settings)) -> HealthResponse:
    database_ok = True
    try:
        db.execute(text("SELECT 1"))
    except Exception:  # pragma: no cover - only when the database is broken
        database_ok = False

    provider = settings.vlm_provider if settings.vlm_provider in {"openai", "gemini"} else "none"
    configured = False
    if provider == "openai":
        configured = bool(settings.vlm_api_key)
    elif provider == "gemini":
        configured = bool(settings.gemini_api_key)

    return HealthResponse(
        status="ok" if database_ok else "degraded",
        version=settings.app_version,
        database=database_ok,
        ai_provider=provider,
        ai_configured=configured,
        ocr_engine=settings.ocr_engine,
    )
