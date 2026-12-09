"""Request and response models. Validation happens before any service is called."""

from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator


class ImagePayload(BaseModel):
    image_base64: str = Field(min_length=16, max_length=16_000_000,
                              description="Base64 encoded JPEG or PNG.")
    question: str | None = Field(default=None, max_length=500)
    language: str = Field(default="en", max_length=12, pattern=r"^[a-zA-Z-]{2,12}$")
    detail: Literal["brief", "normal", "detailed"] = "normal"

    @field_validator("question")
    @classmethod
    def clean_question(cls, value: str | None) -> str | None:
        if value is None:
            return None
        value = value.strip()
        return value or None


class DescribeSceneRequest(ImagePayload):
    pass


class AskQuestionRequest(ImagePayload):
    question: str = Field(min_length=1, max_length=500)


class AiResponse(BaseModel):
    text: str
    provider: str
    model: str
    latency_ms: int


class OcrRequest(BaseModel):
    image_base64: str = Field(min_length=16, max_length=16_000_000)
    language: str = Field(default="en", max_length=12)


class OcrResponse(BaseModel):
    text: str
    line_count: int
    confidence: float | None = None
    engine: str


class LandmarkIn(BaseModel):
    landmark_reference: str = Field(max_length=200)
    relative_position: str = ""
    sequence_number: int = 0
    fingerprint: str = ""


class RouteIn(BaseModel):
    id: str = Field(min_length=1, max_length=64)
    route_name: str = Field(min_length=1, max_length=200)
    starting_point: str = ""
    distance_meters: float = 0.0
    created_at: datetime
    updated_at: datetime
    landmarks: list[LandmarkIn] = Field(default_factory=list, max_length=500)


class RouteSyncRequest(BaseModel):
    routes: list[RouteIn] = Field(default_factory=list, max_length=100)


class LandmarkOut(BaseModel):
    landmark_reference: str
    relative_position: str
    sequence_number: int
    fingerprint: str


class RouteOut(BaseModel):
    id: str
    route_name: str
    starting_point: str
    distance_meters: float
    created_at: datetime
    updated_at: datetime
    landmarks: list[LandmarkOut] = Field(default_factory=list)


class RouteListResponse(BaseModel):
    routes: list[RouteOut]


class SyncResponse(BaseModel):
    synced: int
    routes: list[RouteOut]


class HealthResponse(BaseModel):
    status: str
    version: str
    database: bool
    ai_provider: str
    ai_configured: bool
    ocr_engine: str
