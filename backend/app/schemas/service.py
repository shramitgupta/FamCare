from __future__ import annotations
import uuid
from decimal import Decimal
from pydantic import BaseModel


class ServiceInfo(BaseModel):
    """Schema representing a service returned by the specialty directory."""

    id: uuid.UUID
    name: str
    description: str | None = None
    duration_minutes: int
    price: Decimal

    model_config = {"from_attributes": True}
