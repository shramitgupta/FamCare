import uuid
from datetime import datetime
from decimal import Decimal
from typing import Optional, List

from sqlalchemy import Integer, Numeric, String, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


class Service(Base):
    """
    Represents a bookable care service.

    IMPORTANT: duration_minutes is ALWAYS fetched from this table.
    It is NEVER hardcoded anywhere in the application logic.
    This ensures:
    1. Duration changes require only a DB update, not a deployment.
    2. Overlap computation always reflects current service configuration.
    """

    __tablename__ = "services"

    id: Mapped[uuid.UUID] = mapped_column(
        primary_key=True, default=uuid.uuid4, server_default=func.gen_random_uuid()
    )
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    description: Mapped[Optional[str]] = mapped_column(String(1000), nullable=True)

    # Duration comes from DB — never hardcoded
    duration_minutes: Mapped[int] = mapped_column(Integer, nullable=False)

    price: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    created_at: Mapped[datetime] = mapped_column(server_default=func.now())

    # Caregivers who can provide this service
    caregivers: Mapped[list["Caregiver"]] = relationship(
        "Caregiver",
        secondary="caregiver_services",
        back_populates="services",
        lazy="noload",
    )

    # Bookings of this service
    bookings: Mapped[list["Booking"]] = relationship(
        "Booking", back_populates="service", lazy="noload"
    )
