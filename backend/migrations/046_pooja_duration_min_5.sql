-- Pooja durations may be as short as 5 minutes (was 15).
ALTER TABLE pooja_bookings DROP CONSTRAINT IF EXISTS pooja_bookings_duration_minutes_check;
ALTER TABLE pooja_bookings ADD CONSTRAINT pooja_bookings_duration_minutes_check
  CHECK (duration_minutes IS NULL OR duration_minutes BETWEEN 5 AND 600);
