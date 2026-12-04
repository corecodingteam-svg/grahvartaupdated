-- Sample tutorial videos (YouTube) so the home-screen "How to use GrahVarta" sections aren't empty.
-- Only seeds an audience that has no videos yet, so it never duplicates or overrides admin edits.
-- Replace them any time from Admin → Tutorial Videos.

INSERT INTO tutorial_videos (audience, title, description, video_url, sort_order, is_active)
SELECT v.audience, v.title, v.description, v.video_url, v.sort_order, TRUE
FROM (VALUES
  ('user', 'Before your first consultation', '10 things to know before you talk to an astrologer.', 'https://www.youtube.com/watch?v=xlP68GFGwUw', 1),
  ('user', 'How to read your birth chart', 'Your kundli explained step by step for beginners.', 'https://www.youtube.com/watch?v=xrqi6pfNFpE', 2),
  ('user', 'अपनी कुंडली स्वयं देखना सीखें', 'Understand your birth chart in minutes (Hindi).', 'https://www.youtube.com/watch?v=s89f_QmhtEg', 3),
  ('user', 'The 12 houses of your kundli', 'What each house in your chart means.', 'https://www.youtube.com/watch?v=CSQjTFBbU4o', 4),
  ('user', 'Planets and zodiac signs explained', 'The pillars of Vedic astrology: planets, signs, houses and nakshatras.', 'https://www.youtube.com/watch?v=tZUGILWEZWI', 5),
  ('astrologer', 'Practising astrology professionally', 'Moving from studying astrology to consulting clients.', 'https://www.youtube.com/watch?v=jJv_5z87_5U', 1),
  ('astrologer', 'Tips for becoming a better astrologer', 'Practical advice for stronger readings.', 'https://www.youtube.com/watch?v=ev5NC3F3TJ8', 2),
  ('astrologer', 'What clients expect from a reading', 'Consultations from the client''s side.', 'https://www.youtube.com/watch?v=xdkmzS5QrDo', 3),
  ('astrologer', 'Reading a chart: houses and house lords', 'A quick refresher on the 12 houses and their lords.', 'https://www.youtube.com/watch?v=kkKnJ4cejPM', 4)
) AS v(audience, title, description, video_url, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM tutorial_videos t WHERE t.audience = v.audience);
