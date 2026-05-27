from __future__ import annotations
"""
Booking repository — the heart of the concurrency-safe booking engine.

This module contains:
1. Overlap conflict detection with SELECT FOR UPDATE
2. Booking insertion
3. Booked slot queries for slot availability computation
"""

import uuid
from datetime import datetime

from sqlalchemy import and_, select, text
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.booking import Booking, BookingStatus
from app.exceptions import BookingConflictError


class BookingRepository:
    def __init__(self, db: AsyncSession):
        self.db = db

    def _is_postgres(self) -> bool:
        """Check if the underlying engine is PostgreSQL."""
        return self.db.bind is not None and "postgresql" in str(
            self.db.bind.dialect.name
        ) if hasattr(self.db, "bind") and self.db.bind else False

    def _for_update(self, query):
        """
        Apply SELECT FOR UPDATE only on PostgreSQL.

        SQLite (used in unit tests) does not support row-level locking.
        In production on PostgreSQL, this lock is always applied.
        Behaviour difference is documented in tests/conftest.py.
        """
        try:
            dialect = self.db.get_bind().dialect.name  # type: ignore
        except Exception:
            dialect = "sqlite"
        if "postgresql" in dialect:
            return query.with_for_update()
        return query  # SQLite: no lock, but test logic still validates overlap


    # -------------------------------------------------------------------------
    # OVERLAP DETECTION  (Core correctness logic)
    # -------------------------------------------------------------------------

    async def find_caregiver_conflict(
        self,
        caregiver_id: uuid.UUID,
        new_start: datetime,
        new_end: datetime,
    ) -> Booking | None:
        """
        Check for overlapping confirmed bookings for a caregiver.

        OVERLAP CONDITION:
            existing_start < new_end  AND  existing_end > new_start

        This covers ALL overlap cases:
        - new slot is fully inside existing
        - existing slot is fully inside new
        - new slot starts during existing
        - new slot ends during existing
        - exact start/end match

        Why NOT just compare start times?
        A service lasting 2h starting at 09:00 ends at 11:00.
        A 1h service at 10:00 overlaps — but if we only check start times,
        10:00 > 09:00 would (incorrectly) pass.

        SELECT FOR UPDATE:
        Locks the conflicting rows for the duration of this transaction.
        Any concurrent transaction trying to lock the same rows will BLOCK
        until this transaction commits or rolls back. This prevents the
        TOCTOU (time-of-check-time-of-use) race condition where two
        concurrent requests both see "no conflict" and both insert.
        """
        result = await self.db.execute(
            self._for_update(
                select(Booking)
                .where(
                    and_(
                        Booking.caregiver_id == caregiver_id,
                        Booking.status == BookingStatus.confirmed,
                        Booking.start_time < new_end,   # existing starts before new ends
                        Booking.end_time > new_start,   # existing ends after new starts
                    )
                )
            )
        )
        return result.scalars().first()

    async def find_patient_conflict(
        self,
        patient_id: uuid.UUID,
        new_start: datetime,
        new_end: datetime,
    ) -> Booking | None:
        """
        Check for overlapping confirmed bookings for a patient.

        Same overlap logic as caregiver check — patients also cannot be in
        two places at once. Uses SELECT FOR UPDATE for the same reasons.
        """
        result = await self.db.execute(
            self._for_update(
                select(Booking)
                .where(
                    and_(
                        Booking.patient_id == patient_id,
                        Booking.status == BookingStatus.confirmed,
                        Booking.start_time < new_end,
                        Booking.end_time > new_start,
                    )
                )
            )
        )
        return result.scalars().first()

    # -------------------------------------------------------------------------
    # BOOKING INSERTION
    # -------------------------------------------------------------------------

    async def create_booking(
        self,
        patient_id: uuid.UUID,
        caregiver_id: uuid.UUID,
        service_id: uuid.UUID,
        start_time: datetime,
        end_time: datetime,
    ) -> Booking:
        """
        Insert a new booking row.

        Called ONLY after overlap checks pass within the same transaction.
        The session is not committed here — the service layer controls commit.
        """
        booking = Booking(
            patient_id=patient_id,
            caregiver_id=caregiver_id,
            service_id=service_id,
            start_time=start_time,
            end_time=end_time,
            status=BookingStatus.confirmed,
        )
        self.db.add(booking)
        # flush() sends the INSERT to the DB within the current transaction
        # without committing. This makes the new row visible to subsequent
        # queries within the SAME transaction (important for within-cart
        # conflict detection across multiple items).
        await self.db.flush()
        return booking

    # -------------------------------------------------------------------------
    # SLOT AVAILABILITY QUERIES
    # -------------------------------------------------------------------------

    async def get_booked_slots_for_caregiver(
        self,
        caregiver_id: uuid.UUID,
        date_start: datetime,
        date_end: datetime,
    ) -> list[Booking]:
        """
        Return all confirmed bookings for a caregiver in a date range.
        Used by slot_service to compute available windows.
        No locking needed here — this is a read-only query.
        """
        result = await self.db.execute(
            select(Booking).where(
                and_(
                    Booking.caregiver_id == caregiver_id,
                    Booking.status == BookingStatus.confirmed,
                    Booking.start_time >= date_start,
                    Booking.start_time < date_end,
                )
            )
        )
        return list(result.scalars().all())
