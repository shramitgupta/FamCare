from __future__ import annotations
"""
Schemas for the cart checkout endpoint.

POST /cart/checkout
"""

import uuid
from datetime import date, datetime
from decimal import Decimal

from pydantic import BaseModel, Field, model_validator

from app.schemas.common import ErrorDetail


class BookingItem(BaseModel):
    """
    A single service booking within a bulk checkout request.

    Design note: we accept `date` + `start_time` separately so the client
    can display date pickers and time pickers independently.
    The service layer combines them into a timezone-aware datetime.
    """

    service_id: uuid.UUID
    caregiver_id: uuid.UUID
    patient_id: uuid.UUID
    date: date
    start_time: datetime  # Must be timezone-aware (UTC)

    @model_validator(mode="after")
    def validate_start_time_not_past(self) -> "BookingItem":
        from datetime import timezone

        now = datetime.now(tz=timezone.utc)
        start = self.start_time

        # Ensure timezone awareness
        if start.tzinfo is None:
            raise ValueError("start_time must be timezone-aware (UTC)")

        if start <= now:
            raise ValueError("start_time must be in the future")

        return self


class CheckoutRequest(BaseModel):
    """
    Bulk checkout payload.

    ATOMICITY GUARANTEE:
    Either ALL items are booked, or NONE are.
    If any single item fails (conflict, not found, etc.), the entire
    transaction is rolled back and the exact failing item is returned.
    """

    items: list[BookingItem] = Field(
        ...,
        min_length=1,
        max_length=20,
        description="List of service bookings to confirm atomically",
    )


class BookingResult(BaseModel):
    """Result for a single successfully booked item."""

    booking_id: uuid.UUID
    service_id: uuid.UUID
    service_name: str
    caregiver_id: uuid.UUID
    caregiver_name: str
    start_time: datetime
    end_time: datetime
    price: Decimal

    model_config = {"from_attributes": True}


class CheckoutSuccess(BaseModel):
    """Returned when ALL items are booked successfully."""

    success: bool = True
    message: str = "All bookings confirmed"
    bookings: list[BookingResult]
    total_price: Decimal


class CheckoutFailure(BaseModel):
    """
    Returned when ANY booking fails.

    Contains the exact failed item and reason — enabling clients to highlight
    the specific slot in the cart UI rather than showing a generic error.
    """

    success: bool = False
    message: str = "Checkout failed — no bookings were created"
    failed_item: ErrorDetail
    # All other items that would have succeeded (for UX transparency)
    hint: str = "Fix the conflict and retry the entire cart"
