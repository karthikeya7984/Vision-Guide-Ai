def test_describe_scene_uses_provider(client, image_b64):
    response = client.post(
        "/api/v1/ai/describe-scene",
        json={"image_base64": image_b64, "language": "en", "detail": "brief"},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["text"] == "Test description in en."
    assert body["provider"] == "fake"
    assert body["latency_ms"] >= 0


def test_ask_question_requires_a_question(client, image_b64):
    response = client.post(
        "/api/v1/ai/ask-question",
        json={"image_base64": image_b64, "question": ""},
    )
    assert response.status_code == 422


def test_ask_question_uses_provider(client, image_b64):
    response = client.post(
        "/api/v1/ai/ask-question",
        json={"image_base64": image_b64, "question": "Where is the door?"},
    )
    assert response.status_code == 200
    assert "en" in response.json()["text"]


def test_invalid_image_is_rejected(client):
    response = client.post(
        "/api/v1/ai/describe-scene", json={"image_base64": "!!!not-base64!!!"}
    )
    assert response.status_code == 400
    assert response.json()["detail"]["code"] == "INVALID_IMAGE"


def test_unconfigured_provider_returns_503(unconfigured_client, image_b64):
    response = unconfigured_client.post(
        "/api/v1/ai/describe-scene", json={"image_base64": image_b64}
    )
    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "AI_PROVIDER_NOT_CONFIGURED"


def test_ocr_disabled_returns_503(client, image_b64):
    response = client.post("/api/v1/ocr/read-text", json={"image_base64": image_b64})
    assert response.status_code == 503
    assert response.json()["detail"]["code"] == "OCR_UNAVAILABLE"
