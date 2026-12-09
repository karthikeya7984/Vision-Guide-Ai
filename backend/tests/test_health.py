from app.api.routes.health import health  # noqa: F401  (import check)


def test_health_reports_state(client):
    response = client.get("/api/v1/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["database"] is True
    assert body["ai_provider"] == "none"
    assert body["ai_configured"] is False


def test_auth_me_allows_guest_when_no_keys_configured(client):
    response = client.get("/api/v1/auth/me")
    assert response.status_code == 200
    assert response.json()["is_guest"] is True
