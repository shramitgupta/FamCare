from __future__ import annotations
"""
Common response schemas reused across the API.
"""

from typing import Any
from pydantic import BaseModel


class ErrorDetail(BaseModel):
    """
    Structured error detail for machine-readable error responses.
    Clients can parse this to show targeted UI messages.
    """

    conflict_type: str  # "caregiver" | "patient" | "validation" | "not_found"
    service_id: str | None = None
    caregiver_id: str | None = None
    date: str | None = None
    start_time: str | None = None
    reason: str  # Human-readable explanation


class SuccessResponse(BaseModel):
    success: bool = True
    message: str
    data: Any = None
