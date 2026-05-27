from __future__ import annotations
"""
Checkout Service — Atomic Bulk Booking Orchestrator

This is the most critical module in the system. It implements:
- Pre-transaction validation (fail fast, before any lock)
- Deterministic lock ordering (deadlock prevention)
- SELECT FOR UPDATE (concurrency-safe overlap detection)
- Atomic all-or-nothing booking (full rollback on any failure)
- Intra-cart conflict detection (items within the same request conflict with each other)

Engineering explanation (for interviews):
=========================================

Q: Why not use optimistic locking?
A: Optimistic locking reads the current state, does work, then checks at
   write time if the state changed (via a version column). Under concurrent
   load, TWO transactions can both read "no conflict", both pass their
   version checks, and BOTH insert. One succeeds, one silently corrupts
   state. SELECT FOR UPDATE prevents this by serializing access — the second
   transaction blocks until the first commits.

Q: Why does lock order matter?
A: If Transaction A locks caregiver_1 then caregiver_2, and Transaction B
   locks caregiver_2 then caregiver_1, they deadlock waiting for each other.
   By sorting all items by (caregiver_id, start_time) before processing,
   all concurrent transactions acquire locks in the same global order,
   making circular waits impossible.

Q: Why flush() instead of commit() after each insert?
A: flush() sends the SQL INSERT to the DB within the current open transaction
   without committing. This means:
   1. The new booking row is visible to subsequent queries IN THE SAME
      TRANSACTION — so the next cart item's conflict check sees it.
   2. If any later item fails, a single rollback() undoes ALL inserts.
   This is what makes the checkout truly atomic.
"""

from datetime import timedelta
from decimal import Decimal

from sqlalchemy.ext.asyncio import AsyncSession

from app.models.booking import Booking
from app.repositories.service_repo import ServiceRepository
from app.repositories.caregiver_repo import CaregiverRepository
from app.repositories.booking_repo import BookingRepository
from app.schemas.booking import (
    BookingItem,
    CheckoutRequest,
    BookingResult,
    CheckoutSuccess,
    CheckoutFailure,
)
from app.schemas.common import ErrorDetail
from app.exceptions import (
    BookingConflictError,
    ServiceNotFoundError,
    CaregiverNotFoundError,
    CaregiverServiceMismatchError,
)


class CheckoutService:
    def __init__(self, db: AsyncSession):
        self.db = db
        self.service_repo = ServiceRepository(db)
        self.caregiver_repo = CaregiverRepository(db)
        self.booking_repo = BookingRepository(db)

    async def checkout(
        self, request: CheckoutRequest
    ) -> CheckoutSuccess | CheckoutFailure:
        """
        Atomically book all services in the cart.

        Returns CheckoutSuccess if ALL items succeed.
        Returns CheckoutFailure (with exact failed item) if ANY item fails.
        In failure case, ZERO bookings are persisted.
        """
        # ---------------------------------------------------------------
        # PHASE 1: Pre-transaction validation
        # Fail fast BEFORE acquiring any locks.
        # This reduces lock contention for obviously invalid requests.
        # ---------------------------------------------------------------
        for item in request.items:
            try:
                service = await self.service_repo.get_by_id(item.service_id)
                await self.caregiver_repo.get_by_id(item.caregiver_id)
                await self.caregiver_repo.verify_caregiver_offers_service(
                    item.caregiver_id, item.service_id
                )
            except (
                ServiceNotFoundError,
                CaregiverNotFoundError,
                CaregiverServiceMismatchError,
            ) as exc:
                return CheckoutFailure(
                    failed_item=ErrorDetail(
                        conflict_type="validation",
                        service_id=str(item.service_id),
                        caregiver_id=str(item.caregiver_id),
                        date=str(item.date),
                        start_time=str(item.start_time),
                        reason=str(exc),
                    )
                )

        # ---------------------------------------------------------------
        # PHASE 2: Sort items for deterministic lock order
        # Deadlock prevention: all transactions must acquire locks in the
        # same order. Sort by (caregiver_id, start_time).
        # ---------------------------------------------------------------
        sorted_items = sorted(
            request.items,
            key=lambda i: (str(i.caregiver_id), i.start_time),
        )

        # ---------------------------------------------------------------
        # PHASE 3: Atomic transaction — acquire locks, validate, insert
        # ---------------------------------------------------------------
        # (Booking ORM row, BookingItem input, Service ORM row)
        created_bookings: list[tuple[Booking, BookingItem, object]] = []

        try:
            for item in sorted_items:
                # Fetch duration from DB (never hardcoded)
                service = await self.service_repo.get_by_id(item.service_id)
                duration = timedelta(minutes=service.duration_minutes)

                new_start = item.start_time
                new_end = new_start + duration

                # ---- Caregiver conflict check (with row lock) ----------
                conflict = await self.booking_repo.find_caregiver_conflict(
                    caregiver_id=item.caregiver_id,
                    new_start=new_start,
                    new_end=new_end,
                )
                if conflict:
                    # Rollback is handled by the except block below
                    raise BookingConflictError(
                        conflict_type="caregiver",
                        entity_id=str(item.caregiver_id),
                        service_id=str(item.service_id),
                        date=str(item.date),
                        start_time=str(item.start_time),
                        reason=(
                            f"Caregiver is already booked from "
                            f"{conflict.start_time.strftime('%H:%M')} to "
                            f"{conflict.end_time.strftime('%H:%M')}"
                        ),
                    )

                # ---- Patient conflict check (with row lock) ------------
                conflict = await self.booking_repo.find_patient_conflict(
                    patient_id=item.patient_id,
                    new_start=new_start,
                    new_end=new_end,
                )
                if conflict:
                    raise BookingConflictError(
                        conflict_type="patient",
                        entity_id=str(item.patient_id),
                        service_id=str(item.service_id),
                        date=str(item.date),
                        start_time=str(item.start_time),
                        reason=(
                            f"Patient already has a booking from "
                            f"{conflict.start_time.strftime('%H:%M')} to "
                            f"{conflict.end_time.strftime('%H:%M')}"
                        ),
                    )

                # ---- Insert booking row (within open transaction) ------
                # flush() makes this row visible to subsequent conflict
                # checks WITHIN this same transaction, enabling intra-cart
                # conflict detection.
                booking = await self.booking_repo.create_booking(
                    patient_id=item.patient_id,
                    caregiver_id=item.caregiver_id,
                    service_id=item.service_id,
                    start_time=new_start,
                    end_time=new_end,
                )
                created_bookings.append((booking, item, service))

            # All items passed — commit the entire transaction atomically
            await self.db.commit()

        except BookingConflictError as exc:
            # ROLLBACK: undo ALL flush()ed inserts from this transaction
            await self.db.rollback()
            return CheckoutFailure(
                failed_item=ErrorDetail(
                    conflict_type=exc.conflict_type,
                    service_id=exc.service_id,
                    caregiver_id=str(exc.entity_id)
                    if exc.conflict_type == "caregiver"
                    else None,
                    date=exc.date,
                    start_time=exc.start_time,
                    reason=exc.reason,
                )
            )
        except Exception as exc:
            await self.db.rollback()
            raise  # Re-raise unexpected errors — don't swallow them

        # ---------------------------------------------------------------
        # PHASE 4: Build success response
        # ---------------------------------------------------------------
        booking_results = []
        total_price = Decimal("0")

        # Build a caregiver_id → name cache to avoid N+1 queries.
        # All unique caregiver IDs from the cart are fetched in one pass.
        caregiver_cache: dict[str, str] = {}
        for _, item, _ in created_bookings:
            cid = str(item.caregiver_id)
            if cid not in caregiver_cache:
                caregiver = await self.caregiver_repo.get_by_id(item.caregiver_id)
                caregiver_cache[cid] = caregiver.name

        for booking, item, service in created_bookings:
            booking_results.append(
                BookingResult(
                    booking_id=booking.id,
                    service_id=service.id,
                    service_name=service.name,
                    caregiver_id=item.caregiver_id,
                    caregiver_name=caregiver_cache[str(item.caregiver_id)],
                    start_time=booking.start_time,
                    end_time=booking.end_time,
                    price=service.price,
                )
            )
            total_price += service.price

        return CheckoutSuccess(
            bookings=booking_results,
            total_price=total_price,
        )
