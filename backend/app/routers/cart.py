"""
POST /cart/checkout

Accepts a list of service bookings and confirms them atomically.
If ANY single booking fails, ALL are rolled back.
"""

from fastapi import APIRouter, Depends, status
from fastapi.responses import JSONResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.schemas.booking import CheckoutRequest, CheckoutSuccess, CheckoutFailure
from app.services.checkout_service import CheckoutService

router = APIRouter(prefix="/cart", tags=["Cart"])


@router.post(
    "/checkout",
    summary="Atomically book multiple services",
    responses={
        200: {"model": CheckoutSuccess, "description": "All bookings confirmed"},
        409: {"model": CheckoutFailure, "description": "Conflict — no bookings created"},
        422: {"description": "Invalid request payload"},
    },
)
async def checkout(
    request: CheckoutRequest,
    db: AsyncSession = Depends(get_db),
):
    """
    Bulk checkout endpoint.

    ATOMICITY GUARANTEE:
    ✓ ALL items booked → 200 OK with booking IDs
    ✗ ANY item fails   → 409 CONFLICT, zero bookings persisted, failed item identified

    The response body is the same schema in both cases (success: bool field).
    Clients should check `success` field rather than relying solely on status code.

    Concurrency safety:
    - Uses SELECT FOR UPDATE within a single DB transaction
    - Deadlock prevention via deterministic lock ordering
    - Intra-cart conflicts (two items in same cart overlapping) are detected
      via flush() making new rows visible within the same transaction
    """
    svc = CheckoutService(db)
    result = await svc.checkout(request)

    if isinstance(result, CheckoutSuccess):
        return result

    # Return 409 Conflict with structured error body
    return JSONResponse(
        status_code=status.HTTP_409_CONFLICT,
        content=result.model_dump(mode="json"),
    )
