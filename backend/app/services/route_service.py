"""Route synchronisation service. Routes stay local in the app; this is opt-in."""

from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.models.entities import CloudLandmark, CloudRoute
from app.models.schemas import RouteIn, RouteOut


def _to_out(route: CloudRoute) -> RouteOut:
    return RouteOut(
        id=route.id,
        route_name=route.route_name,
        starting_point=route.starting_point,
        distance_meters=route.distance_meters,
        created_at=route.created_at,
        updated_at=route.updated_at,
        landmarks=[
            {
                "landmark_reference": landmark.landmark_reference,
                "relative_position": landmark.relative_position,
                "sequence_number": landmark.sequence_number,
                "fingerprint": landmark.fingerprint,
            }
            for landmark in route.landmarks
        ],
    )


def upsert_routes(db: Session, owner_id: str, routes: list[RouteIn]) -> list[RouteOut]:
    saved: list[CloudRoute] = []
    for incoming in routes:
        existing = db.scalar(
            select(CloudRoute).where(
                CloudRoute.id == incoming.id, CloudRoute.owner_id == owner_id
            )
        )
        if existing is None:
            existing = CloudRoute(id=incoming.id, owner_id=owner_id)
            db.add(existing)
        existing.route_name = incoming.route_name
        existing.starting_point = incoming.starting_point
        existing.distance_meters = incoming.distance_meters
        existing.created_at = incoming.created_at
        existing.updated_at = incoming.updated_at
        existing.landmarks.clear()
        for landmark in incoming.landmarks:
            existing.landmarks.append(
                CloudLandmark(
                    landmark_reference=landmark.landmark_reference,
                    relative_position=landmark.relative_position,
                    sequence_number=landmark.sequence_number,
                    fingerprint=landmark.fingerprint,
                )
            )
        saved.append(existing)
    db.commit()
    for route in saved:
        db.refresh(route)
    return [_to_out(route) for route in saved]


def list_routes(db: Session, owner_id: str) -> list[RouteOut]:
    routes = db.scalars(
        select(CloudRoute)
        .where(CloudRoute.owner_id == owner_id)
        .order_by(CloudRoute.updated_at.desc())
    ).all()
    return [_to_out(route) for route in routes]


def delete_route(db: Session, owner_id: str, route_id: str) -> bool:
    route = db.scalar(
        select(CloudRoute).where(
            CloudRoute.id == route_id, CloudRoute.owner_id == owner_id
        )
    )
    if route is None:
        return False
    db.execute(delete(CloudLandmark).where(CloudLandmark.route_id == route_id))
    db.delete(route)
    db.commit()
    return True
