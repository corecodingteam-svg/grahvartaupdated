-- Pooja bookings can be assigned to an astrologer by the admin; the astrologer then sees the
-- booking in their app next to their advance sessions.
ALTER TABLE pooja_bookings ADD COLUMN IF NOT EXISTS astrologer_id UUID REFERENCES astrologers(id) ON DELETE SET NULL;
ALTER TABLE pooja_bookings ADD COLUMN IF NOT EXISTS assigned_at TIMESTAMPTZ;
CREATE INDEX IF NOT EXISTS idx_pooja_bookings_astrologer ON pooja_bookings (astrologer_id, status);
