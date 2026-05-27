from __future__ import annotations
"""
Slot availability endpoint tests.

Tests GET /slots/available — verifies correct slot generation,
filtering against existing bookings, and duration-from-DB behaviour.
"""

import uuid
from datetime import datetime, timedelta, timezone

import pytest
from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Booking, BookingStatus
from app.models.caregiver import caregiver_services
from tests.conftest import future_dt


class TestSlotAvailability:
    async def test_returns_slots_when_no_bookings(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service
    ):
        """With no existing bookings, all business-hours slots are available."""
        caregiver, service = linked_caregiver_service
        query_date = future_dt(hour=9).date()

        resp = await client.get(
            "/slots/available",
            params={
                "service_id": str(service.id),
                "date": query_date.isoformat(),
            },
        )

        assert resp.status_code == 200
        data = resp.json()
        assert data["total_count"] > 0
        assert all(
            s["duration_minutes"] == service.duration_minutes
            for s in data["available_slots"]
        ), "duration_minutes must come from DB, match service record"

    async def test_booked_slot_not_in_available(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service, sample_patient
    ):
        """An already-booked slot does not appear in available slots."""
        caregiver, service = linked_caregiver_service
        booked_start = future_dt(hour=9)
        booked_end = booked_start + timedelta(minutes=service.duration_minutes)

        existing = Booking(
            patient_id=sample_patient.id,
            caregiver_id=caregiver.id,
            service_id=service.id,
            start_time=booked_start,
            end_time=booked_end,
            status=BookingStatus.confirmed,
        )
        db_session.add(existing)
        await db_session.flush()

        resp = await client.get(
            "/slots/available",
            params={
                "service_id": str(service.id),
                "date": booked_start.date().isoformat(),
                "caregiver_id": str(caregiver.id),
            },
        )

        assert resp.status_code == 200
        slots = resp.json()["available_slots"]

        # The booked start time should NOT appear
        booked_times = [s["start_time"] for s in slots]
        assert booked_start.isoformat() not in booked_times

    async def test_invalid_service_id_returns_404(self, client: AsyncClient):
        """Non-existent service_id returns 404."""
        resp = await client.get(
            "/slots/available",
            params={
                "service_id": str(uuid.uuid4()),
                "date": "2024-12-01",
            },
        )
        assert resp.status_code == 404

    async def test_duration_always_from_db(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service
    ):
        """
        Slots' end_time = start_time + DB duration.
        This test verifies duration is never hardcoded.
        """
        caregiver, service = linked_caregiver_service
        query_date = future_dt(hour=9).date()

        resp = await client.get(
            "/slots/available",
            params={
                "service_id": str(service.id),
                "date": query_date.isoformat(),
            },
        )

        assert resp.status_code == 200
        for slot in resp.json()["available_slots"]:
            # Python 3.9 fromisoformat() doesn't accept trailing 'Z' — replace it
            start = datetime.fromisoformat(slot["start_time"].replace("Z", "+00:00"))
            end = datetime.fromisoformat(slot["end_time"].replace("Z", "+00:00"))
            expected_duration = timedelta(minutes=service.duration_minutes)
            assert end - start == expected_duration, (
                f"Slot duration {end - start} does not match "
                f"DB duration {expected_duration}"
            )

    async def test_cancelled_booking_slot_is_available(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service, sample_patient
    ):
        """A cancelled booking does NOT block the slot — only 'confirmed' ones do."""
        caregiver, service = linked_caregiver_service
        start = future_dt(hour=9)
        end = start + timedelta(minutes=service.duration_minutes)

        cancelled = Booking(
            patient_id=sample_patient.id,
            caregiver_id=caregiver.id,
            service_id=service.id,
            start_time=start,
            end_time=end,
            status=BookingStatus.cancelled,  # Cancelled — should not block slot
        )
        db_session.add(cancelled)
        await db_session.flush()

        resp = await client.get(
            "/slots/available",
            params={
                "service_id": str(service.id),
                "date": start.date().isoformat(),
                "caregiver_id": str(caregiver.id),
            },
        )

        assert resp.status_code == 200
        slots = resp.json()["available_slots"]

        # Parse slot times and compare as datetime objects (avoids Z vs +00:00 mismatch)
        parsed_slot_starts = [
            datetime.fromisoformat(s["start_time"].replace("Z", "+00:00"))
            for s in slots
        ]
        # Normalise our reference time to UTC-aware for comparison
        start_utc = start.astimezone(timezone.utc).replace(tzinfo=timezone.utc)
        # Strip sub-second precision for comparison
        start_utc = start_utc.replace(microsecond=0)

        assert any(
            abs((s.replace(microsecond=0) - start_utc).total_seconds()) < 1
            for s in parsed_slot_starts
        ), "Cancelled booking should not block the slot"
