-- EventHive Database · queries.sql
-- Database: PostgreSQL
-- Tables: users, events, bookings

-- Query 1
-- Booking history with attendee name, event title, ticket count, total price, and status.
SELECT
    b.id AS booking_id,
    u.name AS attendee_name,
    e.id AS event_id,
    e.title AS event_title,
    b.tickets_booked AS tickets_booked,
    b.total_price AS total_price,
    b.status AS status
FROM bookings b
JOIN users u ON u.id = b.attendee_id
JOIN events e ON e.id = b.event_id
ORDER BY b.id ASC;



-- Query 2
-- Events with no booking history at all (even cancelled bookings count as history).
SELECT
    e.id AS event_id,
    e.title AS title,
    e.category AS category
FROM events e
WHERE NOT EXISTS (
    SELECT 1
    FROM bookings b
    WHERE b.event_id = e.id
)
ORDER BY e.id ASC;





-- Query 3
-- Available tech events starting on or after 2027-02-01 09:00:00+06 (Dhaka).
SELECT
    e.id AS event_id,
    e.title AS title,
    e.available_seats AS available_seats,
    e.price AS price
FROM events e
WHERE e.category = 'tech'
  AND e.available_seats > 0
  AND e.date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'
ORDER BY e.date ASC, e.id ASC;