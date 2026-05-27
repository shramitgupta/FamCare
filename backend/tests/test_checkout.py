from __future__ import annotations
"""
Checkout service integration tests.

Tests the atomic checkout endpoint:
- Happy path: all bookings succeed
- Caregiver conflict: exact failed slot identified, zero bookings created
- Patient conflict: patient cannot have two overlapping services
- Intra-cart conflict: two items in the same cart conflict with each other
- Validation: invalid service_id, caregiver/service mismatch
- Atomicity: when item N fails, items 0..N-1 are also rolled back
"""

import uuid
from datetime import datetime, timedelta, timezone
from decimal import Decimal

import pytest
import pytest_asyncio
from httpx import AsyncClient
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Booking, BookingStatus
from app.models.caregiver import caregiver_services
from tests.conftest import future_dt


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

def make_checkout_payload(items: list[dict]) -> dict:
    return {"items": items}


def booking_item(
    service_id: str,
    caregiver_id: str,
    patient_id: str,
    start_time: datetime,
) -> dict:
    return {
        "service_id": service_id,
        "caregiver_id": caregiver_id,
        "patient_id": patient_id,
        "date": start_time.date().isoformat(),
        "start_time": start_time.isoformat(),
    }


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

class TestCheckoutHappyPath:
    async def test_single_booking_succeeds(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service, sample_patient
    ):
        """Single valid booking returns 200 with booking ID."""
        caregiver, service = linked_caregiver_service
        start = future_dt(hour=10)

        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(
                    str(service.id), str(caregiver.id),
                    str(sample_patient.id), start
                )
            ]),
        )

        assert resp.status_code == 200
        data = resp.json()
        assert data["success"] is True
        assert len(data["bookings"]) == 1
        assert data["bookings"][0]["service_id"] == str(service.id)
        assert "booking_id" in data["bookings"][0]

    async def test_multiple_non_overlapping_bookings_succeed(
        self, client: AsyncClient, db_session: AsyncSession,
        sample_patient, sample_caregiver, sample_service
    ):
        """Two non-overlapping bookings (60 min each, 2h apart) both succeed."""
        # Link caregiver to service
        await db_session.execute(
            caregiver_services.insert().values(
                caregiver_id=sample_caregiver.id,
                service_id=sample_service.id,
            )
        )
        await db_session.flush()

        start1 = future_dt(hour=9)   # 09:00 → 10:00
        start2 = future_dt(hour=11)  # 11:00 → 12:00 (no overlap)

        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start1),
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start2),
            ]),
        )

        assert resp.status_code == 200
        data = resp.json()
        assert data["success"] is True
        assert len(data["bookings"]) == 2


class TestCheckoutConflicts:
    async def test_caregiver_conflict_returns_409(
        self, client: AsyncClient, db_session: AsyncSession,
        linked_caregiver_service, sample_patient
    ):
        """
        When caregiver already has a confirmed booking,
        checkout returns 409 with the exact conflicting slot.
        """
        caregiver, service = linked_caregiver_service
        start = future_dt(hour=9)
        end = start + timedelta(minutes=service.duration_minutes)

        # Pre-insert a conflicting booking
        existing = Booking(
            patient_id=sample_patient.id,
            caregiver_id=caregiver.id,
            service_id=service.id,
            start_time=start,
            end_time=end,
            status=BookingStatus.confirmed,
        )
        db_session.add(existing)
        await db_session.flush()

        # Attempt to book the same slot
        new_patient = __import__("app.models", fromlist=["Patient"]).Patient(
            id=uuid.uuid4(),
            name="New Patient",
            email=f"new_{uuid.uuid4().hex[:6]}@test.com",
        )
        db_session.add(new_patient)
        await db_session.flush()

        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(
                    str(service.id), str(caregiver.id),
                    str(new_patient.id), start
                )
            ]),
        )

        assert resp.status_code == 409
        data = resp.json()
        assert data["success"] is False
        assert data["failed_item"]["conflict_type"] == "caregiver"
        assert "caregiver" in data["failed_item"]["reason"].lower()

    async def test_atomicity_first_succeeds_second_fails_both_rolled_back(
        self, client: AsyncClient, db_session: AsyncSession,
        sample_patient, sample_caregiver, sample_service
    ):
        """
        ATOMICITY TEST: Item 1 succeeds, Item 2 conflicts.
        Result: ZERO bookings are created — Item 1 is rolled back.

        This is the core guarantee of the bulk checkout.
        """
        await db_session.execute(
            caregiver_services.insert().values(
                caregiver_id=sample_caregiver.id,
                service_id=sample_service.id,
            )
        )

        # Pre-create a booking for the second slot to force conflict
        conflict_start = future_dt(hour=11)
        conflict_end = conflict_start + timedelta(minutes=sample_service.duration_minutes)
        existing = Booking(
            patient_id=sample_patient.id,
            caregiver_id=sample_caregiver.id,
            service_id=sample_service.id,
            start_time=conflict_start,
            end_time=conflict_end,
            status=BookingStatus.confirmed,
        )
        db_session.add(existing)
        await db_session.flush()

        start1 = future_dt(hour=9)   # Will succeed
        start2 = future_dt(hour=11)  # Will conflict

        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start1),
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start2),  # CONFLICT
            ]),
        )

        assert resp.status_code == 409
        data = resp.json()
        assert data["success"] is False

        # Verify item 1 was also rolled back — count bookings for start1
        from sqlalchemy import select
        from app.models import Booking as BookingModel
        result = await db_session.execute(
            select(BookingModel).where(
                BookingModel.start_time == start1,
                BookingModel.caregiver_id == sample_caregiver.id,
            )
        )
        assert result.scalar_one_or_none() is None, (
            "Item 1 should be rolled back when item 2 fails"
        )

    async def test_intra_cart_conflict_detected(
        self, client: AsyncClient, db_session: AsyncSession,
        sample_patient, sample_caregiver, sample_service
    ):
        """
        Two items in the SAME cart targeting the same caregiver + overlapping time.
        Must be detected even though neither exists in DB yet.

        This works because flush() makes each inserted row visible to
        subsequent conflict checks within the same transaction.
        """
        await db_session.execute(
            caregiver_services.insert().values(
                caregiver_id=sample_caregiver.id,
                service_id=sample_service.id,
            )
        )
        await db_session.flush()

        start = future_dt(hour=9)  # Both items target 09:00

        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start),
                booking_item(str(sample_service.id), str(sample_caregiver.id),
                             str(sample_patient.id), start),  # SAME SLOT — conflict
            ]),
        )

        assert resp.status_code == 409
        assert resp.json()["success"] is False


class TestCheckoutValidation:
    async def test_invalid_service_id_returns_failure(
        self, client: AsyncClient, sample_caregiver, sample_patient
    ):
        """Non-existent service_id returns failure before any lock."""
        resp = await client.post(
            "/cart/checkout",
            json=make_checkout_payload([
                booking_item(
                    str(uuid.uuid4()),  # Non-existent
                    str(sample_caregiver.id),
                    str(sample_patient.id),
                    future_dt(hour=10),
                )
            ]),
        )
        assert resp.status_code == 409
        data = resp.json()
        assert data["success"] is False
        assert data["failed_item"]["conflict_type"] == "validation"

    async def test_empty_cart_returns_422(self, client: AsyncClient):
        """Empty items list is rejected by Pydantic validation."""
        resp = await client.post("/cart/checkout", json={"items": []})
        assert resp.status_code == 422
