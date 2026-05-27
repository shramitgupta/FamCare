# FamCARE Multi-Service Bulk Scheduler

A production-quality booking engine where patients book multiple care services across multiple dates in a single atomic checkout.

**Stack**: FastAPI · PostgreSQL · SQLAlchemy (async) · Flutter · Riverpod

---

## Architecture Overview

```
┌─────────────────┐      HTTP/JSON       ┌─────────────────────────────────┐
│  Flutter Client │ ◄──────────────────► │  FastAPI Backend                │
│  (Riverpod)     │                      │                                 │
│                 │                      │  Router → Service → Repository  │
│  Screens        │                      │              │                  │
│  Providers      │                      │         PostgreSQL               │
│  Repository     │                      │    (SELECT FOR UPDATE)           │
└─────────────────┘                      └─────────────────────────────────┘
```

### Backend Layer Responsibilities

| Layer | Responsibility |
|-------|---------------|
| **Router** | HTTP validation, status code mapping, exception translation |
| **Service** | Business logic, transaction coordination, domain rules |
| **Repository** | All SQL — SELECT FOR UPDATE, conflict detection, inserts |
| **Model** | ORM schema, relationships, constraints |
| **Schema** | Pydantic request/response validation and serialization |

---

## Key Engineering Decisions

### 1. Atomic Checkout — All or Nothing

The `POST /cart/checkout` endpoint either books **all** services or **none**. A single SQLAlchemy transaction wraps every INSERT. If any item fails:

```python
await self.db.rollback()  # undoes ALL previous flush()ed inserts
```

No partial state is ever persisted to the DB.

### 2. Correct Overlap Detection

The canonical overlap formula for intervals `[A, B)` and `[C, D)`:

```
OVERLAP exists when:  A < D  AND  B > C
```

In the booking context:

```sql
-- Caregiver conflict check
SELECT * FROM bookings
WHERE caregiver_id = :caregiver_id
  AND status = 'confirmed'
  AND start_time < :new_end      -- existing starts before new ends
  AND end_time   > :new_start    -- existing ends after new starts
FOR UPDATE;
```

**Why not just compare start times?**
A 2-hour service starting at 09:00 ends at 11:00. A new booking at 10:00 overlaps — but `10:00 > 09:00` would pass a naive start-time check. The full interval formula is required.

### 3. SELECT FOR UPDATE — Concurrency Safety

**Problem**: Without locking, two concurrent checkout requests can both read "no conflict" and both proceed to insert — creating a double-booking.

**Solution**: `SELECT ... FOR UPDATE` acquires a row-level lock at *read time*. Concurrent transactions block until the first commits or rolls back.

```
Timeline without SELECT FOR UPDATE:
  T1: reads bookings → no conflict → [gap] → inserts booking ✓
  T2: reads bookings → no conflict → [gap] → inserts booking ✓  ← DOUBLE BOOKING

Timeline with SELECT FOR UPDATE:
  T1: SELECT FOR UPDATE → locks rows → inserts → COMMIT
  T2: SELECT FOR UPDATE → BLOCKS → sees T1's insert → detects conflict → ROLLBACK
```

**Why not optimistic locking?**
Optimistic locking (version columns) detects conflicts *at write time*. Both transactions pass the read phase. Under high contention, one silently fails. For medical scheduling, silent failures are unacceptable.

### 4. Deadlock Prevention — Deterministic Lock Order

When two transactions lock multiple rows, if they acquire locks in different orders they can deadlock (A waits for B, B waits for A).

**Fix**: Sort all cart items by `(caregiver_id, start_time)` before processing. All concurrent transactions acquire locks in the same global order → circular waits are impossible.

```python
sorted_items = sorted(
    request.items,
    key=lambda i: (str(i.caregiver_id), i.start_time),
)
```

### 5. Duration Always from DB

Service durations are **never hardcoded** in application code. Every booking computes `end_time` as:

```python
service = await self.service_repo.get_by_id(item.service_id)
end_time = start_time + timedelta(minutes=service.duration_minutes)
```

**Why this matters**: If a service duration changes (e.g., physiotherapy goes from 60 to 90 minutes), only a DB update is needed — no deployment required. Historical bookings retain their original end_times because `end_time` is stored (not computed at read time).

### 6. Stored end_time for Index Performance

`bookings.end_time` is stored rather than computed. This enables:

```sql
-- Partial index — only confirmed bookings, smaller and faster
CREATE INDEX idx_bookings_caregiver_overlap
    ON bookings (caregiver_id, start_time, end_time)
    WHERE status = 'confirmed';
```

The overlap query hits this index directly — no JOIN to the services table needed during conflict detection. Under load, this is the critical hot path.

### 7. Intra-Cart Conflict Detection

Two items in the same cart targeting the same caregiver + overlapping time must conflict — even though neither exists in the DB yet.

**Mechanism**: `flush()` sends each INSERT to PostgreSQL *within the open transaction* without committing. Subsequent conflict checks in the same transaction see the flushed rows via the lock. This makes intra-cart conflict detection transparent.

---

## API Reference

### `GET /slots/available`

Returns available time slots for a service on a given date.

```
GET /slots/available?service_id=<uuid>&date=2024-01-15&caregiver_id=<uuid>
```

**Response `200 OK`**:
```json
{
  "service_id": "...",
  "date": "2024-01-15",
  "total_count": 12,
  "available_slots": [
    {
      "caregiver_id": "...",
      "caregiver_name": "Dr. Sarah Lee",
      "start_time": "2024-01-15T08:00:00Z",
      "end_time": "2024-01-15T09:00:00Z",
      "duration_minutes": 60,
      "price": "800.00"
    }
  ]
}
```

---

### `POST /cart/checkout`

Atomically books all services in the cart.

**Request**:
```json
{
  "items": [
    {
      "service_id": "...",
      "caregiver_id": "...",
      "patient_id": "...",
      "date": "2024-01-15",
      "start_time": "2024-01-15T09:00:00Z"
    }
  ]
}
```

**Success `200 OK`**:
```json
{
  "success": true,
  "message": "All bookings confirmed",
  "bookings": [...],
  "total_price": "1300.00"
}
```

**Conflict `409 Conflict`**:
```json
{
  "success": false,
  "message": "Checkout failed — no bookings were created",
  "failed_item": {
    "conflict_type": "caregiver",
    "service_id": "...",
    "start_time": "2024-01-15T09:00:00Z",
    "reason": "Caregiver is already booked from 09:00 to 10:00"
  }
}
```

> ✅ Zero bookings are created when any item fails.

---

## Database Schema

```sql
patients       -- id, name, email
caregivers     -- id, name
services       -- id, name, duration_minutes (source of truth), price
caregiver_services  -- (caregiver_id, service_id) many-to-many
bookings       -- id, patient_id, caregiver_id, service_id,
               --   start_time (TIMESTAMPTZ), end_time (stored), status
```

**Critical indexes** (partial — only confirmed bookings):
```sql
CREATE INDEX idx_bookings_caregiver_overlap
    ON bookings (caregiver_id, start_time, end_time)
    WHERE status = 'confirmed';

CREATE INDEX idx_bookings_patient_overlap
    ON bookings (patient_id, start_time, end_time)
    WHERE status = 'confirmed';
```

---

## Running Locally

### Backend

```bash
cd backend

# 1. Create and activate venv
python -m venv venv && source venv/bin/activate

# 2. Install dependencies
pip install -r requirements.txt

# 3. Copy env and set DB URL
cp .env.example .env

# 4. Start PostgreSQL and run migrations
psql -U postgres -c "CREATE DATABASE famcare;"
psql -U postgres -d famcare -f migrations/init.sql

# 5. Start server
uvicorn app.main:app --reload

# API docs: http://localhost:8000/docs
```

### Run Tests

```bash
cd backend
pytest tests/ -v --cov=app --cov-report=term-missing
```

### Frontend

```bash
cd frontend
flutter pub get
flutter run
```

---

## Test Coverage

| Test | What is proven |
|------|----------------|
| `test_overlap.py::test_no_overlap_new_before_existing` | Adjacent slots don't conflict |
| `test_overlap.py::test_overlap_new_starts_during_existing` | Partial overlap detected |
| `test_overlap.py::test_why_start_time_only_comparison_fails` | Start-time-only check is wrong |
| `test_checkout.py::test_atomicity_*` | Item 1 rolled back when item 2 fails |
| `test_checkout.py::test_intra_cart_conflict_detected` | Within-cart conflicts caught via flush() |
| `test_slots.py::test_duration_always_from_db` | end_time = start + DB duration |
| `test_slots.py::test_cancelled_booking_slot_is_available` | Only 'confirmed' blocks slots |

---

## Scalability Discussion

| Concern | Current Approach | At Scale |
|---------|-----------------|----------|
| Lock contention | SELECT FOR UPDATE per caregiver | Shard locks by caregiver_id; use advisory locks for caregiver-level granularity |
| Slot computation | In-memory per request | Cache slot availability in Redis with TTL; invalidate on booking |
| Concurrent checkouts | Serialized via row locks | Acceptable; bookings are infrequent vs. reads |
| DB pool exhaustion | pool_size=10, max_overflow=20 | Scale with PgBouncer in transaction mode |
| Partial index size | Only confirmed rows | Periodically vacuum; consider archiving old bookings |

---

## What Breaks Under Load

1. **Lock queue buildup**: Many concurrent requests for the same caregiver create a queue. The last request may timeout waiting for a lock. Mitigation: `SET lock_timeout = '5s'` to fail fast.

2. **N+1 on slot computation**: Currently fetches bookings per caregiver in a loop. For many caregivers, use a single query with `caregiver_id IN (...)`.

3. **No rate limiting**: A patient could spam the checkout endpoint. Add rate limiting at the API gateway or with a Redis-backed middleware.

---

## Flutter Architecture

```
lib/
├── core/
│   ├── constants.dart      # API base URL
│   └── api_client.dart     # Dio singleton with interceptors
├── models/
│   └── models.dart         # SlotModel, CartItem, BookingResult, CheckoutResult
├── repositories/
│   └── scheduler_repository.dart   # API calls + error mapping
├── providers/
│   └── providers.dart      # Riverpod: cart, slots (FutureProvider.family), checkout
└── screens/
    ├── slot_selection_screen.dart   # Pick service + date → view slots
    └── cart_screen.dart            # Review cart → atomic checkout
```

**State management decisions**:
- `CartNotifier` (sync state): simple list operations, no async needed
- `availableSlotsProvider` (FutureProvider.family): declarative async with caching per query; auto-invalidated when params change
- `CheckoutNotifier` (async operation): sealed state machine — Idle → Loading → Done(success/failure)
