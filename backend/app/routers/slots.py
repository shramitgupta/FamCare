from __future__ import annotations
"""
GET /slots/available

Query params:
  - service_id: UUID (required)
  - date: YYYY-MM-DD (required)
  - caregiver_id: UUID (optional — filter to a specific caregiver)

Returns all available time slots for the service on that date.
"""

import uuid
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.exceptions import (
    ServiceNotFoundError,
    CaregiverNotFoundError,
    CaregiverServiceMismatchError,
)
from app.schemas.slot import SlotAvailabilityResponse
from app.services.slot_service import SlotService

router = APIRouter(prefix="/slots", tags=["Slots"])


@router.get(
    "/available",
    response_model=SlotAvailabilityResponse,
    summary="Get available slots for a service on a date",
    responses={
        200: {"description": "Available slots returned"},
        404: {"description": "Service or caregiver not found"},
        422: {"description": "Invalid query parameters"},
    },
)
async def get_available_slots(
    service_id: uuid.UUID = Query(..., description="ID of the service to book"),
    date: date = Query(..., description="Date to check availability (YYYY-MM-DD)"),
    caregiver_id: uuid.UUID | None = Query(
        None, description="Filter by specific caregiver (optional)"
    ),
    db: AsyncSession = Depends(get_db),
):
    """
    Return all available time slots for a service on a given date.

    Slots are computed by:
    1. Finding all caregivers for the service
    2. Generating candidate windows at BOOKING_SLOT_INTERVAL_MINUTES intervals
    3. Removing windows that overlap with existing confirmed bookings
    4. Removing windows that would run past business hours
    """
    service = SlotService(db)
    try:
        return await service.get_available_slots(
            service_id=service_id,
            query_date=date,
            caregiver_id=caregiver_id,
        )
    except ServiceNotFoundError as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc))
    except CaregiverNotFoundError as exc:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=str(exc))
    except CaregiverServiceMismatchError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
