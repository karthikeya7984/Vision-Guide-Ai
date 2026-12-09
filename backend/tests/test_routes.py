from datetime import datetime, timezone


def _route_payload(route_id: str = "route-1"):
    now = datetime.now(timezone.utc).isoformat()
    return {
        "routes": [
            {
                "id": route_id,
                "route_name": "Kitchen to bedroom",
                "starting_point": "Kitchen door",
                "distance_meters": 12.5,
                "created_at": now,
                "updated_at": now,
                "landmarks": [
                    {
                        "landmark_reference": "door frame",
                        "relative_position": "front",
                        "sequence_number": 0,
                        "fingerprint": "abc123",
                    }
                ],
            }
        ]
    }


def test_sync_list_and_delete_route(client):
    sync = client.post("/api/v1/routes/sync", json=_route_payload())
    assert sync.status_code == 200
    assert sync.json()["synced"] == 1

    listed = client.get("/api/v1/routes")
    assert listed.status_code == 200
    routes = listed.json()["routes"]
    assert len(routes) == 1
    assert routes[0]["landmarks"][0]["fingerprint"] == "abc123"

    deleted = client.delete("/api/v1/routes/route-1")
    assert deleted.status_code == 204
    assert client.get("/api/v1/routes").json()["routes"] == []


def test_delete_missing_route_returns_404(client):
    response = client.delete("/api/v1/routes/does-not-exist")
    assert response.status_code == 404


def test_sync_updates_existing_route(client):
    client.post("/api/v1/routes/sync", json=_route_payload())
    payload = _route_payload()
    payload["routes"][0]["route_name"] = "Renamed route"
    client.post("/api/v1/routes/sync", json=payload)
    routes = client.get("/api/v1/routes").json()["routes"]
    assert len(routes) == 1
    assert routes[0]["route_name"] == "Renamed route"
