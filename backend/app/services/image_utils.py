"""Image decoding and validation. Images are never written to disk."""

import base64
import binascii
import io

from PIL import Image, UnidentifiedImageError

from app.core.config import Settings
from app.core.errors import InvalidImage

MAX_SIDE = 1280
JPEG_QUALITY = 85


def decode_base64_image(payload: str, settings: Settings) -> bytes:
    """Decode base64, validate the image and return resized JPEG bytes."""
    if payload.startswith("data:"):
        _, _, payload = payload.partition(",")

    try:
        raw = base64.b64decode(payload, validate=True)
    except (binascii.Error, ValueError) as error:
        raise InvalidImage("The image is not valid base64 data.") from error

    if not raw:
        raise InvalidImage("The image is empty.")
    if len(raw) > settings.max_image_bytes:
        raise InvalidImage("The image is larger than the server limit.")

    try:
        with Image.open(io.BytesIO(raw)) as image:
            image.load()
            image = image.convert("RGB")
            image.thumbnail((MAX_SIDE, MAX_SIDE))
            buffer = io.BytesIO()
            image.save(buffer, format="JPEG", quality=JPEG_QUALITY)
            return buffer.getvalue()
    except (UnidentifiedImageError, OSError) as error:
        raise InvalidImage("The image format is not supported.") from error
