from fastapi import APIRouter, Depends

from app.api.deps import get_provider
from app.core.config import Settings, get_settings
from app.core.security import require_api_key
from app.models.schemas import (
    AiResponse,
    AskQuestionRequest,
    DescribeSceneRequest,
)
from app.services.image_utils import decode_base64_image
from app.services.vlm import VisionLanguageProvider

router = APIRouter(prefix="/ai", tags=["ai"])


@router.post("/describe-scene", response_model=AiResponse)
async def describe_scene(
    body: DescribeSceneRequest,
    settings: Settings = Depends(get_settings),
    provider: VisionLanguageProvider = Depends(get_provider),
    _client: str = Depends(require_api_key),
) -> AiResponse:
    image = decode_base64_image(body.image_base64, settings)
    result = await provider.describe_scene(
        image, body.language, body.detail, question=body.question
    )
    return AiResponse(
        text=result.text,
        provider=result.provider,
        model=result.model,
        latency_ms=result.latency_ms,
    )


@router.post("/ask-question", response_model=AiResponse)
async def ask_question(
    body: AskQuestionRequest,
    settings: Settings = Depends(get_settings),
    provider: VisionLanguageProvider = Depends(get_provider),
    _client: str = Depends(require_api_key),
) -> AiResponse:
    image = decode_base64_image(body.image_base64, settings)
    result = await provider.describe_scene(
        image, body.language, body.detail, question=body.question
    )
    return AiResponse(
        text=result.text,
        provider=result.provider,
        model=result.model,
        latency_ms=result.latency_ms,
    )
