-- مقاطع صوتية يرفعها المضيف أو المشرف من جهازه لغرفته. الملفات في Supabase Storage (music/<room>/...).
CREATE TABLE room_tracks (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id      UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  uploader_uid TEXT NOT NULL,
  title        TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 60),
  path         TEXT NOT NULL,
  bytes        INT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX room_tracks_room_idx ON room_tracks(room_id, created_at);

-- التشغيل المتزامن يقبل مصدرين: مكتبة المشرف العامة أو مقطع مرفوع للغرفة (واحد بالضبط)
ALTER TABLE room_music ALTER COLUMN track_id DROP NOT NULL;
ALTER TABLE room_music ADD COLUMN room_track_id UUID REFERENCES room_tracks(id) ON DELETE CASCADE;
ALTER TABLE room_music ADD CONSTRAINT room_music_one_source CHECK ((track_id IS NOT NULL) <> (room_track_id IS NOT NULL));
