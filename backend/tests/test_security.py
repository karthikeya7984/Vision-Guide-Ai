import pytest

from app.core.security import Unauthorized, authenticate
from app.services.image_utils import decode_base64_image
from app.core.errors import InvalidImage


def test_missing_key_rejected_when_anonymous_disabled(settings):
    with pytest.raises(Unauthorized):
        authenticate(None, settings)


def test_wrong_key_rejected(settings):
    with pytest.raises(Unauthorized):
        authenticate("gamma", settings)


def test_valid_key_accepted(settings):
    assert authenticate("beta", settings).startswith("key-")


def test_anonymous_allowed_when_no_keys(settings):
    settings.api_keys = ""
    settings.allow_anonymous = True
    assert authenticate(None, settings) == "guest"


def test_oversized_image_rejected(settings, image_b64):
    settings.max_image_bytes = 10
    with pytest.raises(InvalidImage):
        decode_base64_image(image_b64, settings)


def test_valid_image_is_resized_jpeg(settings, image_b64):
    result = decode_base64_image(image_b64, settings)
    assert result[:2] == b"\xff\xd8"
