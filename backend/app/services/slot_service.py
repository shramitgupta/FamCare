from __future__ import annotations
"""
Slot Availability Service

Computes available time slots for a given service + date by:
1. Fetching all caregivers who provide the service
2. For each caregiver, generating candidate slots at fixed intervals
3. Subtracting any already-booked windows using the overlap formula

IMPORTANT:
- Duration is ALWAYS fetched from the service table in DB.
- No durations are hardcoded anywhere in this file.
- Slot windows are [start, start + duration_minutes).
"""

from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from sqlalchemy.ext.asyncio import AsyncSession

from app.config import settings
from app.models.service import Service
from app.models.booking import Booking
from app.repositories.service_repo import ServiceRepository
from app.repositories.caregiver_repo import CaregiverRepository
from app.repositories.booking_repo import BookingRepository
from app.schemas.slot import SlotInfo, SlotAvailabilityResponse

# Operating hours (can be moved to config or DB for multi-tenant support)
BUSINESS_HOURS_START = 8   # 08:00
BUSINESS_HOURS_END = 20    # 20:00 (last slot must END by this hour)


class SlotService:
    def __init__(self, db: AsyncSession):
        self.db = db
        self.service_repo = ServiceRepository(db)
        self.caregiver_repo = CaregiverRepository(db)
        self.booking_repo = BookingRepository(db)

    async def get_available_slots(
        self,
        service_id,
        query_date: date,
        caregiver_id=None,
    ) -> SlotAvailabilityResponse:
        """
        Returns all available slots for a service on a given date.

        Algorithm:
        1. Fetch service + its duration from DB
        2. Fetch eligible caregivers (optionally filtered)
        3. For each caregiver, generate candidate slots at BOOKING_SLOT_INTERVAL_MINUTES
        4. Filter out slots that overlap with any existing confirmed booking
        5. Filter out slots that end after business hours
        6. Return remaining slots
        """
        # Step 1: Fetch service — duration always from DB
        service = await self.service_repo.get_by_id(service_id)
        duration = timedelta(minutes=service.duration_minutes)

        # Step 2: Fetch eligible caregivers
        if caregiver_id:
            caregiver = await self.caregiver_repo.get_by_id(caregiver_id)
            await self.caregiver_repo.verify_caregiver_offers_service(
                caregiver_id, service_id
            )
            caregivers = [caregiver]
        else:
            caregivers = await self.caregiver_repo.get_caregivers_for_service(
                service_id
            )

        # Build date window for the query day (UTC-aware)
        day_start = datetime(
            query_date.year, query_date.month, query_date.day,
            BUSINESS_HOURS_START, 0, 0, tzinfo=timezone.utc
        )
        day_end = datetime(
            query_date.year, query_date.month, query_date.day,
            BUSINESS_HOURS_END, 0, 0, tzinfo=timezone.utc
        )

        available_slots: list[SlotInfo] = []

        for caregiver in caregivers:
            # Step 3: Fetch all existing bookings for this caregiver on this day
            existing_bookings = (
                await self.booking_repo.get_booked_slots_for_caregiver(
                    caregiver.id, day_start, day_end
                )
            )

            # Step 4: Generate candidate slots and filter
            interval = timedelta(minutes=settings.BOOKING_SLOT_INTERVAL_MINUTES)
            candidate_start = day_start

            while candidate_start + duration <= day_end:
                candidate_end = candidate_start + duration

                # Check overlap with every existing booking
                # Overlap: candidate_start < existing_end AND candidate_end > existing_start
                has_conflict = any(
                    candidate_start < booking.end_time
                    and candidate_end > booking.start_time
                    for booking in existing_bookings
                )

                if not has_conflict:
                    available_slots.append(
                        SlotInfo(
                            caregiver_id=caregiver.id,
                            caregiver_name=caregiver.name,
                            start_time=candidate_start,
                            end_time=candidate_end,
                            service_id=service.id,
                            service_name=service.name,
                            duration_minutes=service.duration_minutes,
                            price=service.price,
                        )
                    )

                candidate_start += interval

        return SlotAvailabilityResponse(
            service_id=service_id,
            date=query_date,
            available_slots=available_slots,
            total_count=len(available_slots),
        )
