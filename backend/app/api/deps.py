"""Shared FastAPI dependencies."""

from fastapi import Request

from app.services.vlm import VisionLanguageProvider


def get_provider(request: Request) -> VisionLanguageProvider:
    return request.app.state.provider
