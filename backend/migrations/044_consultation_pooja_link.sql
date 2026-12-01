-- A pooja's video call (the user joins at the pooja time; the assigned astrologer accepts) is a
-- free consultation linked to its pooja booking.
ALTER TABLE consultations ADD COLUMN IF NOT EXISTS pooja_booking_id UUID REFERENCES pooja_bookings(id) ON DELETE SET NULL;
CREATE INDEX IF NOT EXISTS idx_consultations_pooja_booking ON consultations (pooja_booking_id) WHERE pooja_booking_id IS NOT NULL;
