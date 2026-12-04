-- Welcome (onboarding) slides shown on first launch of the user and astrologer apps,
-- managed from Admin → App Onboarding. Seeded with the slides the apps shipped with,
-- and only when an app has no slides yet (re-running never duplicates or overrides edits).

CREATE TABLE IF NOT EXISTS onboarding_slides (
  id          SERIAL PRIMARY KEY,
  app         VARCHAR(20)  NOT NULL CHECK (app IN ('user', 'astrologer')),
  icon        VARCHAR(16)  NOT NULL DEFAULT '✨',
  title       VARCHAR(80)  NOT NULL,
  subtitle    VARCHAR(300) NOT NULL DEFAULT '',
  pills       TEXT[]       NOT NULL DEFAULT '{}',
  sort_order  INTEGER      NOT NULL DEFAULT 0,
  is_active   BOOLEAN      NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_onboarding_slides_app ON onboarding_slides(app, sort_order);

INSERT INTO onboarding_slides (app, icon, title, subtitle, pills, sort_order)
SELECT v.app, v.icon, v.title, v.subtitle, v.pills, v.sort_order
FROM (VALUES
  ('user', '🔮', E'Discover Your\nCosmic Path', 'Get personalized horoscopes, birth chart readings, and daily predictions tailored to your unique celestial blueprint.', ARRAY['Daily Horoscope', 'Birth Chart', 'Compatibility'], 1),
  ('user', '🌟', E'Talk to Expert\nAstrologers', 'Connect instantly with 500+ verified astrologers via live chat, voice, or video call. First 3 minutes free!', ARRAY['500+ Astrologers', 'Live Chat', 'Voice & Video'], 2),
  ('user', '💫', E'Live, Learn &\nGrow Together', 'Join live astrology sessions, explore cosmic events, and become part of a thriving spiritual community.', ARRAY['Live Sessions', 'Community', 'Cosmic Events'], 3),
  ('astrologer', '🔮', E'Share Your\nCosmic Wisdom', 'Turn your astrology expertise into a thriving practice. Help seekers navigate life with your guidance on Grahvarta.', ARRAY['Vedic', 'Tarot', 'Numerology', 'KP'], 1),
  ('astrologer', '💬', E'Connect &\nConsult Instantly', 'Receive consultation requests via live chat, voice, or video call. Set your own availability and earn on your schedule.', ARRAY['Live Chat', 'Voice Call', 'Video Call'], 2),
  ('astrologer', '💰', E'Grow Your\nAstrology Career', 'Build your reputation, go live to reach thousands, earn per minute, and track your earnings in one place.', ARRAY['Earn Per Minute', 'Go Live', 'Track Earnings'], 3)
) AS v(app, icon, title, subtitle, pills, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM onboarding_slides s WHERE s.app = v.app);
