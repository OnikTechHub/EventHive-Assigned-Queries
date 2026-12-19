# EventHive-Assigned-Queries

**B8A3 EventHive PostgreSQL Assignment** — database design and SQL reporting for **EventHive**, an event management and ticket booking system built on PostgreSQL.

The schema covers three core tables: `users`, `events`, and `bookings`. It supports multi-ticket bookings, stores a price snapshot on each booking so past totals stay accurate if an event's price changes later, and keeps cancelled bookings in the table for history while excluding them from sales and revenue reports.

## Design Considerations

- **Primary Keys & Timestamps**: Every table uses an `id` primary key (`BIGSERIAL` / integer identity) along with `created_at` and `updated_at` (`TIMESTAMPTZ`, defaulting to `NOW()`). A PostgreSQL trigger updates `updated_at` automatically on row updates.
- **User Roles**: `users.role` is restricted to `'attendee'` or `'organizer'`. Users are modeled in one table rather than splitting attendees and organizers into separate tables.
- **Self-Booking Rule**: An organizer cannot book their own event (`bookings.attendee_id != events.organizer_id`, enforced via a trigger or application-level transaction check).
- **Booking Status**: `bookings.status` is restricted to `'confirmed'` or `'cancelled'`. Cancelled rows remain in `bookings` for audit/booking history, but are filtered out when calculating confirmed bookings, tickets sold, and revenue.
- **Seat Capacity & Availability**:
  - `events.total_seats > 0`
  - `0 <= events.available_seats <= events.total_seats`
  - `bookings.tickets_booked > 0`
- **Pricing & Snapshots**: All monetary columns (`events.price`, `bookings.total_price`) use `NUMERIC(10, 2)` with non-negative `CHECK` constraints (`>= 0`). `bookings.total_price` captures the booking total at purchase time so later changes to `events.price` do not alter historical records.
- **Time Zone Handling**: Event timestamps (`events.date`) use `TIMESTAMPTZ` so queries can filter accurately across offsets (e.g. `TIMESTAMPTZ '2027-02-01 09:00:00+06'`).

## Database Tables

### `users`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `name` | `VARCHAR(100)` | `NOT NULL` | Full name of the user |
| `email` | `VARCHAR(150)` | `UNIQUE`, `NOT NULL` | Must be unique per account |
| `role` | `VARCHAR(20)` | `NOT NULL` | `CHECK (role IN ('attendee', 'organizer'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

### `events`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `organizer_id` | `BIGINT` | FK → `users(id)`, `NOT NULL` | Event owner (must be an organizer) |
| `title` | `VARCHAR(200)` | `NOT NULL` | Event title |
| `category` | `VARCHAR(50)` | `NOT NULL` | e.g., `'tech'`, `'music'`, `'workshop'` |
| `date` | `TIMESTAMPTZ` | `NOT NULL` | Scheduled event start date/time |
| `total_seats` | `INTEGER` | `NOT NULL` | `CHECK (total_seats > 0)` |
| `available_seats` | `INTEGER` | `NOT NULL` | `CHECK (available_seats >= 0 AND available_seats <= total_seats)` |
| `price` | `NUMERIC(10, 2)` | `NOT NULL` | `CHECK (price >= 0)` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

### `bookings`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `attendee_id` | `BIGINT` | FK → `users(id)`, `NOT NULL` | User making the booking |
| `event_id` | `BIGINT` | FK → `events(id)`, `NOT NULL` | Event being booked |
| `tickets_booked` | `INTEGER` | `NOT NULL` | `CHECK (tickets_booked > 0)` |
| `total_price` | `NUMERIC(10, 2)` | `NOT NULL` | `CHECK (total_price >= 0)`; price snapshot at booking time |
| `status` | `VARCHAR(20)` | `NOT NULL` | `DEFAULT 'confirmed'`, `CHECK (status IN ('confirmed', 'cancelled'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

## Table Relationships

| Relationship | Cardinality | Description |
| --- | --- | --- |
| `users` → `events` | `1:N` / `N:1` | One organizer (`users.id`) can create many events (`events.organizer_id`); each event belongs to one organizer. |
| `users` → `bookings` | `1:N` / `N:1` | One attendee (`users.id`) can make many bookings (`bookings.attendee_id`); each booking belongs to one attendee. |
| `events` → `bookings` | `1:N` / `N:1` | One event (`events.id`) can have many bookings (`bookings.event_id`); each booking references one event. |
| `users` ↔ `events` (attendance) | `M:N` via `bookings` | Attendees and events have a many-to-many relationship modeled through `bookings`. This is separate from the organizer `1:N` ownership link. |

## ERD

- **Public ERD Link**: [TBD — add public ERD link](https://example.com/eventhive-erd)

## `queries.sql` Summary

All reporting queries live in [`queries.sql`](./queries.sql) and target PostgreSQL:

1. **Query 1 — Booking History (`INNER JOIN`)**: Joins `bookings`, `users` (`attendee_id`), and `events` (`event_id`) to return `booking_id`, `attendee_name`, `event_id`, `event_title`, `tickets_booked`, `total_price`, and `status`, ordered by `b.id ASC`.
2. **Query 2 — Never-Booked Events (`NOT EXISTS`)**: Returns `event_id`, `title`, and `category` for events with no matching rows in `bookings` at all (cancelled bookings still count as booking history), ordered by `e.id ASC`.
3. **Query 3 — Available Upcoming Tech Events (`WHERE` + `AND` + `ORDER BY`)**: Filters `events` where `category = 'tech'`, `available_seats > 0`, and `date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'` (Dhaka). Returns `event_id`, `title`, `available_seats`, and `price`, ordered by `e.date ASC, e.id ASC`.
4. **Query 4 — Confirmed Bookings Revenue Report (`WHERE` + `GROUP BY` + `HAVING` + `COUNT`/`SUM`)**: Joins `events` and `bookings` restricted to `b.status = 'confirmed'`, groups by `e.id, e.title`, and filters with `HAVING COUNT(b.id) > 2`. Outputs `confirmed_bookings`, `tickets_sold`, and `revenue`, ordered by `revenue DESC, e.id ASC`.

## Viva Video

- **Public Video Link (Unlisted YouTube / Google Drive)**: [TBD — add viva video link](https://example.com/eventhive-viva)

**B8A3 EventHive PostgreSQL Assignment** — database design and SQL reporting for **EventHive**, an event management and ticket booking system built on PostgreSQL.

The schema covers three core tables: `users`, `events`, and `bookings`. It supports multi-ticket bookings, stores a price snapshot on each booking so past totals stay accurate if an event's price changes later, and keeps cancelled bookings in the table for history while excluding them from sales and revenue reports.

## Design Considerations

- **Primary Keys & Timestamps**: Every table uses an `id` primary key (`BIGSERIAL` / integer identity) along with `created_at` and `updated_at` (`TIMESTAMPTZ`, defaulting to `NOW()`). A PostgreSQL trigger updates `updated_at` automatically on row updates.
- **User Roles**: `users.role` is restricted to `'attendee'` or `'organizer'`. Users are modeled in one table rather than splitting attendees and organizers into separate tables.
- **Self-Booking Rule**: An organizer cannot book their own event (`bookings.attendee_id != events.organizer_id`, enforced via a trigger or application-level transaction check).
- **Booking Status**: `bookings.status` is restricted to `'confirmed'` or `'cancelled'`. Cancelled rows remain in `bookings` for audit/booking history, but are filtered out when calculating confirmed bookings, tickets sold, and revenue.
- **Seat Capacity & Availability**:
  - `events.total_seats > 0`
  - `0 <= events.available_seats <= events.total_seats`
  - `bookings.tickets_booked > 0`
- **Pricing & Snapshots**: All monetary columns (`events.price`, `bookings.total_price`) use `NUMERIC(10, 2)` with non-negative `CHECK` constraints (`>= 0`). `bookings.total_price` captures the booking total at purchase time so later changes to `events.price` do not alter historical records.
- **Time Zone Handling**: Event timestamps (`events.date`) use `TIMESTAMPTZ` so queries can filter accurately across offsets (e.g. `TIMESTAMPTZ '2027-02-01 09:00:00+06'`).

## Database Tables

### `users`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `name` | `VARCHAR(100)` | `NOT NULL` | Full name of the user |
| `email` | `VARCHAR(150)` | `UNIQUE`, `NOT NULL` | Must be unique per account |
| `role` | `VARCHAR(20)` | `NOT NULL` | `CHECK (role IN ('attendee', 'organizer'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

### `events`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `organizer_id` | `BIGINT` | FK → `users(id)`, `NOT NULL` | Event owner (must be an organizer) |
| `title` | `VARCHAR(200)` | `NOT NULL` | Event title |
| `category` | `VARCHAR(50)` | `NOT NULL` | e.g., `'tech'`, `'music'`, `'workshop'` |
| `date` | `TIMESTAMPTZ` | `NOT NULL` | Scheduled event start date/time |
| `total_seats` | `INTEGER` | `NOT NULL` | `CHECK (total_seats > 0)` |
| `available_seats` | `INTEGER` | `NOT NULL` | `CHECK (available_seats >= 0 AND available_seats <= total_seats)` |
| `price` | `NUMERIC(10, 2)` | `NOT NULL` | `CHECK (price >= 0)` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

### `bookings`

| Column | Type | Keys / Nullability | Default & Constraints |
| --- | --- | --- | --- |
| `id` | `BIGSERIAL` | PK, `NOT NULL` | Primary key |
| `attendee_id` | `BIGINT` | FK → `users(id)`, `NOT NULL` | User making the booking |
| `event_id` | `BIGINT` | FK → `events(id)`, `NOT NULL` | Event being booked |
| `tickets_booked` | `INTEGER` | `NOT NULL` | `CHECK (tickets_booked > 0)` |
| `total_price` | `NUMERIC(10, 2)` | `NOT NULL` | `CHECK (total_price >= 0)`; price snapshot at booking time |
| `status` | `VARCHAR(20)` | `NOT NULL` | `DEFAULT 'confirmed'`, `CHECK (status IN ('confirmed', 'cancelled'))` |
| `created_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()` |
| `updated_at` | `TIMESTAMPTZ` | `NOT NULL` | `DEFAULT NOW()`, auto-updated by trigger |

## Table Relationships

| Relationship | Cardinality | Description |
| --- | --- | --- |
| `users` → `events` | `1:N` / `N:1` | One organizer (`users.id`) can create many events (`events.organizer_id`); each event belongs to one organizer. |
| `users` → `bookings` | `1:N` / `N:1` | One attendee (`users.id`) can make many bookings (`bookings.attendee_id`); each booking belongs to one attendee. |
| `events` → `bookings` | `1:N` / `N:1` | One event (`events.id`) can have many bookings (`bookings.event_id`); each booking references one event. |
| `users` ↔ `events` (attendance) | `M:N` via `bookings` | Attendees and events have a many-to-many relationship modeled through `bookings`. This is separate from the organizer `1:N` ownership link. |

## ERD

- **Public ERD Link**: [TBD — add public ERD link](https://example.com/eventhive-erd)

## `queries.sql` Summary

All reporting queries live in [`queries.sql`](./queries.sql) and target PostgreSQL:

1. **Query 1 — Booking History (`INNER JOIN`)**: Joins `bookings`, `users` (`attendee_id`), and `events` (`event_id`) to return `booking_id`, `attendee_name`, `event_id`, `event_title`, `tickets_booked`, `total_price`, and `status`, ordered by `b.id ASC`.
2. **Query 2 — Never-Booked Events (`NOT EXISTS`)**: Returns `event_id`, `title`, and `category` for events with no matching rows in `bookings` at all (cancelled bookings still count as booking history), ordered by `e.id ASC`.
3. **Query 3 — Available Upcoming Tech Events (`WHERE` + `AND` + `ORDER BY`)**: Filters `events` where `category = 'tech'`, `available_seats > 0`, and `date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'` (Dhaka). Returns `event_id`, `title`, `available_seats`, and `price`, ordered by `e.date ASC, e.id ASC`.
4. **Query 4 — Confirmed Bookings Revenue Report (`WHERE` + `GROUP BY` + `HAVING` + `COUNT`/`SUM`)**: Joins `events` and `bookings` restricted to `b.status = 'confirmed'`, groups by `e.id, e.title`, and filters with `HAVING COUNT(b.id) > 2`. Outputs `confirmed_bookings`, `tickets_sold`, and `revenue`, ordered by `revenue DESC, e.id ASC`.

## Viva Video

- **Public Video Link (Unlisted YouTube / Google Drive)**: [TBD — add viva video link](https://example.com/eventhive-viva)
