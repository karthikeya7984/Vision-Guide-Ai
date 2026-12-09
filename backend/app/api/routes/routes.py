from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.security import require_api_key
from app.database.db import get_db
from app.models.schemas import (
    RouteListResponse,
    RouteSyncRequest,
    SyncResponse,
)
from app.services import route_service

router = APIRouter(prefix="/routes", tags=["routes"])


@router.post("/sync", response_model=SyncResponse)
def sync_routes(
    body: RouteSyncRequest,
    db: Session = Depends(get_db),
    client: str = Depends(require_api_key),
) -> SyncResponse:
    saved = route_service.upsert_routes(db, client, body.routes)
    return SyncResponse(synced=len(saved), routes=saved)


@router.get("", response_model=RouteListResponse)
def list_routes(
    db: Session = Depends(get_db),
    client: str = Depends(require_api_key),
) -> RouteListResponse:
    return RouteListResponse(routes=route_service.list_routes(db, client))


@router.delete("/{route_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_route(
    route_id: str,
    db: Session = Depends(get_db),
    client: str = Depends(require_api_key),
) -> None:
    if not route_service.delete_route(db, client, route_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Route not found")
    return None
