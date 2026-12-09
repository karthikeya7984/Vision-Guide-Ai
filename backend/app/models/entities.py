"""Database tables for optional cloud route storage."""

from datetime import datetime, timezone

from sqlalchemy import DateTime, Float, ForeignKey, Integer, String, Text
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column, relationship


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Base(DeclarativeBase):
    pass


class CloudRoute(Base):
    __tablename__ = "cloud_routes"

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    owner_id: Mapped[str] = mapped_column(String(128), index=True)
    route_name: Mapped[str] = mapped_column(String(200))
    starting_point: Mapped[str] = mapped_column(Text, default="")
    distance_meters: Mapped[float] = mapped_column(Float, default=0.0)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), default=utcnow, onupdate=utcnow
    )

    landmarks: Mapped[list["CloudLandmark"]] = relationship(
        back_populates="route", cascade="all, delete-orphan", order_by="CloudLandmark.sequence_number"
    )


class CloudLandmark(Base):
    __tablename__ = "cloud_landmarks"

    id: Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    route_id: Mapped[str] = mapped_column(
        ForeignKey("cloud_routes.id", ondelete="CASCADE"), index=True
    )
    landmark_reference: Mapped[str] = mapped_column(String(200))
    relative_position: Mapped[str] = mapped_column(Text, default="")
    sequence_number: Mapped[int] = mapped_column(Integer, default=0)
    fingerprint: Mapped[str] = mapped_column(String(128), default="")

    route: Mapped[CloudRoute] = relationship(back_populates="landmarks")
