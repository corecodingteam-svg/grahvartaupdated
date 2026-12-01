-- The admin sets each pooja booking's duration; the video-call join window and the call itself
-- end with it (plus a short grace period).
ALTER TABLE pooja_bookings ADD COLUMN IF NOT EXISTS duration_minutes INTEGER
  CHECK (duration_minutes IS NULL OR duration_minutes BETWEEN 15 AND 600);
