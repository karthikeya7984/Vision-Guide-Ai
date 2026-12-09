"""OCR on the server. Disabled unless an engine is configured."""

import io
import shutil

from PIL import Image

from app.core.config import Settings
from app.core.errors import OcrUnavailable
from app.core.logging import get_logger

logger = get_logger(__name__)


class OcrResult:
    def __init__(self, text: str, line_count: int, confidence: float | None, engine: str):
        self.text = text
        self.line_count = line_count
        self.confidence = confidence
        self.engine = engine


def read_text(image_jpeg: bytes, language: str, settings: Settings) -> OcrResult:
    engine = settings.ocr_engine.strip().lower()
    if engine != "pytesseract":
        raise OcrUnavailable()

    try:
        import pytesseract
    except ImportError as error:
        logger.error("pytesseract is not installed")
        raise OcrUnavailable() from error

    if settings.tesseract_cmd:
        pytesseract.pytesseract.tesseract_cmd = settings.tesseract_cmd
    elif shutil.which("tesseract") is None:
        logger.error("tesseract binary not found on PATH")
        raise OcrUnavailable()

    with Image.open(io.BytesIO(image_jpeg)) as image:
        image = image.convert("RGB")
        data = pytesseract.image_to_data(
            image, lang=language, output_type=pytesseract.Output.DICT
        )

    words: list[str] = []
    confidences: list[float] = []
    previous_line = -1
    for index, word in enumerate(data.get("text", [])):
        if not str(word).strip():
            continue
        line = data["line_num"][index]
        block = data["block_num"][index]
        key = (block, line)
        if previous_line != key and words:
            words.append("\n")
        words.append(str(word).strip())
        previous_line = key
        try:
            value = float(data["conf"][index])
            if value >= 0:
                confidences.append(value)
        except (TypeError, ValueError):
            pass

    text = " ".join(words).replace(" \n ", "\n").replace(" \n", "\n")
    lines = [line for line in text.splitlines() if line.strip()]
    confidence = round(sum(confidences) / len(confidences) / 100, 3) if confidences else None
    return OcrResult("\n".join(lines), len(lines), confidence, "pytesseract")
