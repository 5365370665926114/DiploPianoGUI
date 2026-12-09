ALTER TABLE diplo_songs
  ADD COLUMN IF NOT EXISTS bpm integer,
  ADD COLUMN IF NOT EXISTS source_url text;

INSERT INTO diplo_songs
  (id, title, artist, category, catalog_type, song_payload, payload_format, bpm, source_url, is_active)
VALUES
  ('talentless-golden-hour', 'Golden Hour', 'JVKE', 'beautiful', 'official', 'GOLDEN_HOUR', 'talentless_remote_v1', 94, 'https://hellohellohell0.com/talentless-raw/SONGS/GOLDEN_HOUR', true),
  ('talentless-young-girl-a', 'Young Girl A', 'Siinamota', 'anime jpop', 'official', 'YOUNG_GIRL_A', 'talentless_remote_v1', 130, 'https://hellohellohell0.com/talentless-raw/SONGS/YOUNG_GIRL_A', true),
  ('talentless-moonlight-sonata-3', 'Moonlight Sonata - Third Movement', 'Ludwig van Beethoven', 'classical', 'official', 'WHAT_THE_FUCKK', 'talentless_remote_v1', 163, 'https://hellohellohell0.com/talentless-raw/SONGS/WHAT_THE_FUCKK', true),
  ('talentless-undertale', 'Undertale', 'Toby Fox', 'video games', 'official', 'UNDERTALE', 'talentless_remote_v1', 100, 'https://hellohellohell0.com/talentless-raw/SONGS/UNDERTALE', true),
  ('talentless-turkish-march', 'Turkish March', 'Wolfgang Amadeus Mozart', 'classical', 'official', 'TURKISH', 'talentless_remote_v1', 92, 'https://hellohellohell0.com/talentless-raw/SONGS/TURKISH', true),
  ('talentless-unravel-animenz', 'Unravel (Animenz Arrangement)', 'TK / Animenz', 'epic', 'official', 'UNRAVEL_EPIC', 'talentless_remote_v1', 132, 'https://hellohellohell0.com/talentless-raw/SONGS/UNRAVEL_EPIC', true),
  ('talentless-snowfall', 'Snowfall', 'oneheart', 'beautiful', 'official', 'SNOWFALL', 'talentless_remote_v1', 96, 'https://hellohellohell0.com/talentless-raw/SONGS/SNOWFALL', true),
  ('talentless-bohemian-rhapsody', 'Bohemian Rhapsody', 'Queen', 'rock', 'official', 'BOHEMIAN_RHAPSODY', 'talentless_remote_v1', 80, 'https://hellohellohell0.com/talentless-raw/SONGS/BOHEMIAN_RHAPSODY', true),
  ('talentless-renai-circulation', 'Renai Circulation', 'Kana Hanazawa', 'anime jpop', 'official', 'RENAI_CIRCULATION', 'talentless_remote_v1', 120, 'https://hellohellohell0.com/talentless-raw/SONGS/RENAI_CIRCULATION', true),
  ('talentless-we-not-like-you', 'We Not Like You', 'Nettspend', 'pop hiphop', 'official', 'WE_NOT_LIKE_U', 'talentless_remote_v1', 155, 'https://hellohellohell0.com/talentless-raw/SONGS/WE_NOT_LIKE_U', true),
  ('talentless-flight-man-of-steel', 'Flight (Man of Steel)', 'Hans Zimmer', 'movies tv', 'official', 'FLIGHT', 'talentless_remote_v1', 80, 'https://hellohellohell0.com/talentless-raw/SONGS/FLIGHT', true)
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
