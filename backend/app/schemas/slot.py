from __future__ import annotations
"""
Schemas for the slot availability endpoint.

GET /slots/available?service_id=&date=
"""

import uuid
from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, field_validator


class SlotQuery(BaseModel):
    """Query parameters for available slot lookup."""

    service_id: uuid.UUID
    date: date
    caregiver_id: uuid.UUID | None = None  # Optional: filter by specific caregiver


class SlotInfo(BaseModel):
    """A single available time slot for a caregiver."""

    caregiver_id: uuid.UUID
    caregiver_name: str
    start_time: datetime
    end_time: datetime  # start_time + service.duration_minutes
    service_id: uuid.UUID
    service_name: str
    duration_minutes: int  # Always from DB
    price: Decimal

    model_config = {"from_attributes": True}


class SlotAvailabilityResponse(BaseModel):
    """Response for GET /slots/available."""

    service_id: uuid.UUID
    date: date
    available_slots: list[SlotInfo]
    total_count: int
