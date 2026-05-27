from app.schemas.common import ErrorDetail, SuccessResponse
from app.schemas.slot import SlotQuery, SlotInfo, SlotAvailabilityResponse
from app.schemas.booking import (
    BookingItem,
    CheckoutRequest,
    BookingResult,
    CheckoutSuccess,
    CheckoutFailure,
)

__all__ = [
    "ErrorDetail",
    "SuccessResponse",
    "SlotQuery",
    "SlotInfo",
    "SlotAvailabilityResponse",
    "BookingItem",
    "CheckoutRequest",
    "BookingResult",
    "CheckoutSuccess",
    "CheckoutFailure",
]
