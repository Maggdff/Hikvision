-- سمات الغرف (صورة خلفية) ومكتبة الموسيقى المتزامنة. تُدار الأصول من مستودع الأصول كالهدايا (مسارات نسبية).
CREATE TABLE room_themes (
  id         TEXT PRIMARY KEY CHECK (id ~ '^[a-z0-9_]{2,32}$'),
  name_ar    TEXT NOT NULL,
  name_en    TEXT NOT NULL,
  image_path TEXT,
  active     BOOLEAN NOT NULL DEFAULT true,
  sort_order INT NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE music_tracks (
  id         TEXT PRIMARY KEY CHECK (id ~ '^[a-z0-9_]{2,32}$'),
  title      TEXT NOT NULL CHECK (char_length(title) BETWEEN 1 AND 60),
  artist     TEXT CHECK (artist IS NULL OR char_length(artist) <= 60),
  path       TEXT NOT NULL,
  active     BOOLEAN NOT NULL DEFAULT true,
  sort_order INT NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE rooms ADD COLUMN theme_id TEXT REFERENCES room_themes(id) ON DELETE SET NULL;

-- حالة التشغيل المتزامن: إما يعمل (started_at = لحظة الموضع 0) أو متوقف مؤقتاً (paused_ms = الموضع)
CREATE TABLE room_music (
  room_id    UUID PRIMARY KEY REFERENCES rooms(id) ON DELETE CASCADE,
  track_id   TEXT NOT NULL REFERENCES music_tracks(id),
  started_at TIMESTAMPTZ,
  paused_ms  INT,
  updated_by TEXT NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK ((started_at IS NULL) <> (paused_ms IS NULL))
);
