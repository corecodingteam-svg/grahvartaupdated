-- Astrologer coupon codes (Dec 2026): every astrologer's code (users.referral_code, e.g. GVQR7GXV)
-- is a coupon users can apply to pooja bookings and store (shops.grahvarta.com) orders.
-- Discount (% with a cap) and the astrologer's commission % are admin settings
-- (app_settings key 'astrologer_coupon'). Each use is recorded here; the commission is
-- added to the astrologer's earnings when the pooja is completed / the order is delivered.

CREATE TABLE IF NOT EXISTS astrologer_coupon_uses (
  id                 SERIAL PRIMARY KEY,
  astrologer_id      UUID REFERENCES astrologers(id) ON DELETE SET NULL,
  user_id            UUID REFERENCES users(id) ON DELETE SET NULL,
  code               VARCHAR(20)   NOT NULL,
  source             VARCHAR(10)   NOT NULL CHECK (source IN ('pooja', 'store')),
  reference_id       VARCHAR(64)   NOT NULL,           -- pooja_bookings.id or shop order id
  reference_no       VARCHAR(64),                      -- booking / order number shown to people
  order_amount       DECIMAL(12,2) NOT NULL DEFAULT 0, -- price before the discount
  discount           DECIMAL(12,2) NOT NULL DEFAULT 0,
  amount_paid        DECIMAL(12,2) NOT NULL DEFAULT 0, -- what the user paid (commission base)
  commission_percent DECIMAL(5,2)  NOT NULL DEFAULT 0,
  commission         DECIMAL(12,2) NOT NULL DEFAULT 0,
  status             VARCHAR(12)   NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'cancelled')),
  ext_status         VARCHAR(30),                      -- booking / order status last seen
  paid_at            TIMESTAMPTZ,
  created_at         TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  updated_at         TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
  UNIQUE (source, reference_id)
);
CREATE INDEX IF NOT EXISTS idx_astro_coupon_uses_astro ON astrologer_coupon_uses (astrologer_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_astro_coupon_uses_pending ON astrologer_coupon_uses (source, status) WHERE status = 'pending';

ALTER TABLE pooja_bookings ADD COLUMN IF NOT EXISTS coupon_code VARCHAR(40);
