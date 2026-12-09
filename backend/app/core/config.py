"""Application configuration, loaded from environment variables or a .env file."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    app_name: str = "VisionGuide AI Backend"
    app_version: str = "1.0.0"
    api_v1_prefix: str = "/api/v1"
    environment: str = "development"

    database_url: str = "sqlite:///./visionguide.db"

    # Authentication. An empty key list means "no accounts configured".
    api_keys: str = ""
    allow_anonymous: bool = True

    request_timeout_seconds: float = 30.0
    max_image_bytes: int = 8_000_000
    cors_origins: str = "*"

    # Multimodal provider selection.
    vlm_provider: str = "none"
    vlm_base_url: str = "https://api.openai.com/v1"
    vlm_model: str = "gpt-4o-mini"
    vlm_api_key: str = ""

    gemini_model: str = "gemini-2.0-flash"
    gemini_api_key: str = ""

    ocr_engine: str = "none"
    tesseract_cmd: str = ""

    model_config = SettingsConfigDict(
        env_file=".env", env_file_encoding="utf-8", extra="ignore"
    )

    def configured_api_keys(self) -> set[str]:
        return {key.strip() for key in self.api_keys.split(",") if key.strip()}

    def cors_origin_list(self) -> list[str]:
        return [item.strip() for item in self.cors_origins.split(",") if item.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
