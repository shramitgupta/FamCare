from __future__ import annotations
"""
Custom exception hierarchy for the FamCARE scheduler.

Design principle: domain exceptions carry structured data so routers can
produce consistent, machine-readable error responses — not plain strings.
"""


class FamCARERootException(Exception):
    """Base class for all application exceptions."""

    pass


class ServiceNotFoundError(FamCARERootException):
    """Raised when a requested service_id does not exist in the DB."""

    def __init__(self, service_id: str):
        self.service_id = service_id
        super().__init__(f"Service '{service_id}' not found")


class CaregiverNotFoundError(FamCARERootException):
    """Raised when a requested caregiver_id does not exist in the DB."""

    def __init__(self, caregiver_id: str):
        self.caregiver_id = caregiver_id
        super().__init__(f"Caregiver '{caregiver_id}' not found")


class CaregiverServiceMismatchError(FamCARERootException):
    """Raised when a caregiver does not offer the requested service."""

    def __init__(self, caregiver_id: str, service_id: str):
        self.caregiver_id = caregiver_id
        self.service_id = service_id
        super().__init__(
            f"Caregiver '{caregiver_id}' does not offer service '{service_id}'"
        )


class BookingConflictError(FamCARERootException):
    """
    Raised when a booking attempt conflicts with an existing confirmed booking.

    Carries structured data so the API can return the exact conflicting slot
    and the reason — enabling the client to show a precise error message.
    """

    def __init__(
        self,
        conflict_type: str,  # "caregiver" | "patient"
        entity_id: str,
        service_id: str,
        date: str,
        start_time: str,
        reason: str,
    ):
        self.conflict_type = conflict_type
        self.entity_id = entity_id
        self.service_id = service_id
        self.date = date
        self.start_time = start_time
        self.reason = reason
        super().__init__(reason)


class CheckoutValidationError(FamCARERootException):
    """Raised for input validation failures before the transaction begins."""

    def __init__(self, message: str):
        super().__init__(message)
