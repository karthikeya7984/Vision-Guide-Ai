import base64
import io
import os
import tempfile

# The database engine is created at import time, so point it at a throwaway file
# before importing the application.
_TMP = tempfile.mkdtemp(prefix="visionguide-tests-")
os.environ.setdefault("DATABASE_URL", f"sqlite:///{_TMP}/test.db")
os.environ.setdefault("VLM_PROVIDER", "none")
os.environ.setdefault("API_KEYS", "")

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.core.config import Settings
from app.main import create_app
from app.services.vlm import ProviderResult, VisionLanguageProvider


class FakeProvider(VisionLanguageProvider):
    name = "fake"
    model = "fake-vision-1"

    @property
    def configured(self) -> bool:
        return True

    async def describe_scene(self, image_jpeg, language, detail, question=None):
        return ProviderResult(
            text=f"Test description in {language}.",
            provider=self.name,
            model=self.model,
            latency_ms=12,
        )


@pytest.fixture()
def client():
    app = create_app(provider=FakeProvider())
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture()
def unconfigured_client():
    from app.services.vlm import UnavailableProvider

    app = create_app(provider=UnavailableProvider())
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture()
def image_b64() -> str:
    buffer = io.BytesIO()
    Image.new("RGB", (64, 48), (30, 60, 90)).save(buffer, format="JPEG")
    return base64.b64encode(buffer.getvalue()).decode("ascii")


@pytest.fixture()
def settings() -> Settings:
    return Settings(
        database_url="sqlite:///:memory:",
        api_keys="alpha,beta",
        allow_anonymous=False,
        vlm_provider="none",
    )
