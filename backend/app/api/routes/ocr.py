from fastapi import APIRouter, Depends

from app.core.config import Settings, get_settings
from app.core.security import require_api_key
from app.models.schemas import OcrRequest, OcrResponse
from app.services.image_utils import decode_base64_image
from app.services.ocr import read_text

router = APIRouter(prefix="/ocr", tags=["ocr"])


@router.post("/read-text", response_model=OcrResponse)
def read_text_endpoint(
    body: OcrRequest,
    settings: Settings = Depends(get_settings),
    _client: str = Depends(require_api_key),
) -> OcrResponse:
    image = decode_base64_image(body.image_base64, settings)
    result = read_text(image, body.language, settings)
    return OcrResponse(
        text=result.text,
        line_count=result.line_count,
        confidence=result.confidence,
        engine=result.engine,
    )
