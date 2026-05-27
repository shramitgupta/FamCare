import uuid
from datetime import datetime

from sqlalchemy import String, Table, Column, ForeignKey, func
from sqlalchemy.dialects.postgresql import ARRAY, UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


# Association table: many-to-many between caregivers and services
caregiver_services = Table(
    "caregiver_services",
    Base.metadata,
    Column("caregiver_id", UUID(as_uuid=True), ForeignKey("caregivers.id", ondelete="CASCADE"), primary_key=True),
    Column("service_id", UUID(as_uuid=True), ForeignKey("services.id", ondelete="CASCADE"), primary_key=True),
)


class Caregiver(Base):
    __tablename__ = "caregivers"

    id: Mapped[uuid.UUID] = mapped_column(
        primary_key=True, default=uuid.uuid4, server_default=func.gen_random_uuid()
    )
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    created_at: Mapped[datetime] = mapped_column(server_default=func.now())

    # Services this caregiver can provide
    services: Mapped[list["Service"]] = relationship(
        "Service",
        secondary=caregiver_services,
        back_populates="caregivers",
        lazy="noload",
    )

    # Bookings assigned to this caregiver
    bookings: Mapped[list["Booking"]] = relationship(
        "Booking", back_populates="caregiver", lazy="noload"
    )
