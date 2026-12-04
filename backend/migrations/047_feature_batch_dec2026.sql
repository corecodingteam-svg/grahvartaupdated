-- Dec 2026 feature batch: tutorial videos, pooja feedback & support, user referrals,
-- astrologer coupon codes, astrologer "approach user" messages, pinned chat card.

-- ── App settings (admin-editable key/value) ────────────────────────────────────
CREATE TABLE IF NOT EXISTS app_settings (
  key        VARCHAR(80) PRIMARY KEY,
  value      JSONB NOT NULL,
  updated_by VARCHAR(100),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Referral reward: inviter gets percent% of the friend's first qualifying recharge,
-- capped at max_reward; the recharge must be at least min_recharge.
INSERT INTO app_settings (key, value) VALUES
  ('referral', '{"enabled": true, "percent": 10, "min_recharge": 100, "max_reward": 100}')
ON CONFLICT (key) DO NOTHING;

-- ── Tutorial videos (managed in the admin panel, shown on app home pages) ──────
CREATE TABLE IF NOT EXISTS tutorial_videos (
  id            SERIAL PRIMARY KEY,
  audience      VARCHAR(20) NOT NULL CHECK (audience IN ('user', 'astrologer')),
  title         VARCHAR(150) NOT NULL,
  description   TEXT,
  video_url     TEXT NOT NULL,          -- YouTube link or direct video URL
  thumbnail_url TEXT,                   -- optional; YouTube thumbnails are derived when empty
  sort_order    INTEGER NOT NULL DEFAULT 0,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_tutorial_videos_audience ON tutorial_videos(audience, is_active, sort_order);

-- ── Pooja feedback (after completion) and support requests (any time) ─────────
CREATE TABLE IF NOT EXISTS pooja_feedback (
  id         SERIAL PRIMARY KEY,
  booking_id UUID NOT NULL UNIQUE REFERENCES pooja_bookings(id) ON DELETE CASCADE,
  user_id    UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  rating     SMALLINT NOT NULL CHECK (rating BETWEEN 1 AND 5),
  comment    TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS pooja_support_requests (
  id          SERIAL PRIMARY KEY,
  booking_id  UUID NOT NULL REFERENCES pooja_bookings(id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  message     TEXT NOT NULL,
  status      VARCHAR(20) NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'resolved')),
  admin_reply TEXT,
  resolved_by VARCHAR(100),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  resolved_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_pooja_support_booking ON pooja_support_requests(booking_id, created_at);
CREATE INDEX IF NOT EXISTS idx_pooja_support_open ON pooja_support_requests(status, created_at);

-- ── User referrals ────────────────────────────────────────────────────────────
ALTER TABLE users ADD COLUMN IF NOT EXISTS referral_code VARCHAR(16);
ALTER TABLE users ADD COLUMN IF NOT EXISTS referred_by UUID REFERENCES users(id) ON DELETE SET NULL;
CREATE UNIQUE INDEX IF NOT EXISTS idx_users_referral_code ON users(UPPER(referral_code)) WHERE referral_code IS NOT NULL;

CREATE TABLE IF NOT EXISTS referral_rewards (
  id              SERIAL PRIMARY KEY,
  referrer_id     UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  referee_id      UUID NOT NULL UNIQUE REFERENCES users(id) ON DELETE CASCADE, -- one reward per friend
  order_id        VARCHAR(100),
  recharge_amount DECIMAL(10,2) NOT NULL,
  percent         DECIMAL(5,2) NOT NULL,
  reward_amount   DECIMAL(10,2) NOT NULL,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_referral_rewards_referrer ON referral_rewards(referrer_id, created_at DESC);

-- ── Astrologer coupon codes ───────────────────────────────────────────────────
-- A coupon with astrologer_id is that astrologer's own code: shown on their profile and in
-- their chats, and valid only for consultations with that astrologer.
ALTER TABLE coupons ADD COLUMN IF NOT EXISTS astrologer_id UUID REFERENCES astrologers(id) ON DELETE CASCADE;
CREATE INDEX IF NOT EXISTS idx_coupons_astrologer ON coupons(astrologer_id) WHERE astrologer_id IS NOT NULL;

-- ── Astrologer "approach user" messages (from chat history) ──────────────────
CREATE TABLE IF NOT EXISTS astrologer_approaches (
  id            SERIAL PRIMARY KEY,
  astrologer_id UUID NOT NULL REFERENCES astrologers(id) ON DELETE CASCADE,
  user_id       UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  message       TEXT NOT NULL,
  remedy_title  VARCHAR(80),
  remedy_body   TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_astrologer_approaches_pair ON astrologer_approaches(astrologer_id, user_id, created_at DESC);

-- ── Pinned card on top of a chat (astrologer-chosen pooja + shop product) ────
ALTER TABLE chat_threads ADD COLUMN IF NOT EXISTS pinned_pooja_id INTEGER REFERENCES poojas(id) ON DELETE SET NULL;
ALTER TABLE chat_threads ADD COLUMN IF NOT EXISTS pinned_product JSONB;  -- {slug, name, image, price}
ALTER TABLE chat_threads ADD COLUMN IF NOT EXISTS pinned_at TIMESTAMPTZ;
