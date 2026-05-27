import uuid
from datetime import datetime

from sqlalchemy import Enum as SAEnum, ForeignKey, func, text, DateTime
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base

import enum


class BookingStatus(str, enum.Enum):
    """
    Using a Python enum mapped to a PostgreSQL ENUM type.
    String enum ensures JSON serialization works out of the box.
    """
    confirmed = "confirmed"
    cancelled = "cancelled"


class Booking(Base):
    """
    Core booking record.

    Key design decisions:
    - end_time is stored (not computed at read time) to enable efficient
      indexed range queries for overlap detection.
    - Storing end_time also means the overlap query does not need a JOIN
      to the services table — critical for lock performance.
    - status filter (WHERE status = 'confirmed') is part of the overlap
      index, so cancelled bookings are invisible to conflict checks.
    """

    __tablename__ = "bookings"

    id: Mapped[uuid.UUID] = mapped_column(
        primary_key=True, default=uuid.uuid4, server_default=func.gen_random_uuid()
    )

    patient_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("patients.id", ondelete="CASCADE"),
        nullable=False,
        index=True,
    )

    caregiver_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("caregivers.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )

    service_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("services.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )

    # Stored as TIMESTAMPTZ — always UTC, timezone-aware
    start_time: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)

    # Stored end_time enables O(log n) overlap detection via index
    # end_time = start_time + INTERVAL '<duration_minutes> minutes'
    end_time: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)

    status: Mapped[BookingStatus] = mapped_column(
        SAEnum(BookingStatus, name="booking_status"),
        nullable=False,
        default=BookingStatus.confirmed,
        server_default=text("'confirmed'"),
    )

    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    # Relationships
    patient: Mapped["Patient"] = relationship("Patient", back_populates="bookings", lazy="noload")
    caregiver: Mapped["Caregiver"] = relationship("Caregiver", back_populates="bookings", lazy="noload")
    service: Mapped["Service"] = relationship("Service", back_populates="bookings", lazy="noload")
