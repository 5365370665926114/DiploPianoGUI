ALTER TABLE diplo_songs
  ADD COLUMN IF NOT EXISTS bpm integer,
  ADD COLUMN IF NOT EXISTS source_url text;

INSERT INTO diplo_songs
  (id, title, artist, category, catalog_type, song_payload, payload_format, bpm, source_url, is_active)
VALUES
  ('talentless-golden-hour', 'Golden Hour', 'JVKE', 'beautiful', 'community', 'GOLDEN_HOUR', 'talentless_remote_v1', 94, 'https://hellohellohell0.com/talentless-raw/SONGS/GOLDEN_HOUR', true),
  ('talentless-young-girl-a', 'Young Girl A', 'Siinamota', 'anime jpop', 'community', 'YOUNG_GIRL_A', 'talentless_remote_v1', 130, 'https://hellohellohell0.com/talentless-raw/SONGS/YOUNG_GIRL_A', true),
  ('talentless-moonlight-sonata-3', 'Moonlight Sonata - Third Movement', 'Ludwig van Beethoven', 'classical', 'community', 'WHAT_THE_FUCKK', 'talentless_remote_v1', 163, 'https://hellohellohell0.com/talentless-raw/SONGS/WHAT_THE_FUCKK', true),
  ('talentless-undertale', 'Undertale', 'Toby Fox', 'video games', 'community', 'UNDERTALE', 'talentless_remote_v1', 100, 'https://hellohellohell0.com/talentless-raw/SONGS/UNDERTALE', true),
  ('talentless-turkish-march', 'Turkish March', 'Wolfgang Amadeus Mozart', 'classical', 'community', 'TURKISH', 'talentless_remote_v1', 92, 'https://hellohellohell0.com/talentless-raw/SONGS/TURKISH', true),
  ('talentless-unravel-animenz', 'Unravel (Animenz Arrangement)', 'TK / Animenz', 'epic', 'community', 'UNRAVEL_EPIC', 'talentless_remote_v1', 132, 'https://hellohellohell0.com/talentless-raw/SONGS/UNRAVEL_EPIC', true),
  ('talentless-snowfall', 'Snowfall', 'oneheart', 'beautiful', 'community', 'SNOWFALL', 'talentless_remote_v1', 96, 'https://hellohellohell0.com/talentless-raw/SONGS/SNOWFALL', true),
  ('talentless-bohemian-rhapsody', 'Bohemian Rhapsody', 'Queen', 'rock', 'community', 'BOHEMIAN_RHAPSODY', 'talentless_remote_v1', 80, 'https://hellohellohell0.com/talentless-raw/SONGS/BOHEMIAN_RHAPSODY', true),
  ('talentless-renai-circulation', 'Renai Circulation', 'Kana Hanazawa', 'anime jpop', 'community', 'RENAI_CIRCULATION', 'talentless_remote_v1', 120, 'https://hellohellohell0.com/talentless-raw/SONGS/RENAI_CIRCULATION', true),
  ('talentless-we-not-like-you', 'We Not Like You', 'Nettspend', 'pop hiphop', 'community', 'WE_NOT_LIKE_U', 'talentless_remote_v1', 155, 'https://hellohellohell0.com/talentless-raw/SONGS/WE_NOT_LIKE_U', true),
  ('talentless-flight-man-of-steel', 'Flight (Man of Steel)', 'Hans Zimmer', 'movies tv', 'community', 'FLIGHT', 'talentless_remote_v1', 80, 'https://hellohellohell0.com/talentless-raw/SONGS/FLIGHT', true)
ON CONFLICT (id) DO UPDATE SET
  title = EXCLUDED.title,
  artist = EXCLUDED.artist,
  category = EXCLUDED.category,
  catalog_type = EXCLUDED.catalog_type,
  song_payload = EXCLUDED.song_payload,
  payload_format = EXCLUDED.payload_format,
  bpm = EXCLUDED.bpm,
  source_url = EXCLUDED.source_url,
  is_active = EXCLUDED.is_active,
  updated_at = now();
