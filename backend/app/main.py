"""FastAPI entry point.

Run with:  uvicorn app.main:app --host 127.0.0.1 --port 8000
"""

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.routes import ai, auth, health, ocr, routes
from app.core.config import Settings, get_settings
from app.core.logging import configure_logging, get_logger
from app.database.db import init_db
from app.services.vlm import VisionLanguageProvider, build_provider

logger = get_logger(__name__)


def create_app(
    provider: VisionLanguageProvider | None = None,
    settings: Settings | None = None,
) -> FastAPI:
    configure_logging()
    active_settings = settings or get_settings()

    @asynccontextmanager
    async def lifespan(application: FastAPI):
        init_db()
        logger.info(
            "VisionGuide AI backend %s started (provider=%s)",
            active_settings.app_version,
            application.state.provider.name,
        )
        yield

    app = FastAPI(
        title=active_settings.app_name,
        version=active_settings.app_version,
        description=(
            "Cloud services for VisionGuide AI. Offline obstacle detection is done "
            "on the phone and does not use this server."
        ),
        lifespan=lifespan,
    )
    app.state.settings = active_settings
    app.state.provider = provider or build_provider(active_settings)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=active_settings.cors_origin_list(),
        allow_methods=["GET", "POST", "DELETE"],
        allow_headers=["*"],
    )

    prefix = active_settings.api_v1_prefix
    app.include_router(health.router, prefix=prefix)
    app.include_router(auth.router, prefix=prefix)
    app.include_router(ai.router, prefix=prefix)
    app.include_router(ocr.router, prefix=prefix)
    app.include_router(routes.router, prefix=prefix)
    return app


app = create_app()
