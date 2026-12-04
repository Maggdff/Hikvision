-- إعدادات الغرفة تُحفظ لكل مالك عند إغلاق غرفته وتُستعاد عند إنشاء غرفة جديدة
CREATE TABLE room_profiles (
  owner_uid     TEXT PRIMARY KEY,
  title         TEXT NOT NULL,
  topic         TEXT,
  country       TEXT,
  max_seats     INT  NOT NULL,
  theme_id      TEXT,
  image_path    TEXT,
  seat_approval BOOLEAN NOT NULL DEFAULT false,
  chat_locked   BOOLEAN NOT NULL DEFAULT false,
  entry_locked  BOOLEAN NOT NULL DEFAULT false,
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION save_room_profile() RETURNS trigger AS $$
BEGIN
  INSERT INTO room_profiles(owner_uid, title, topic, country, max_seats, theme_id, image_path, seat_approval, chat_locked, entry_locked, updated_at)
  VALUES (NEW.owner_uid, NEW.title, NEW.topic, NEW.country, NEW.max_seats, NEW.theme_id, NEW.image_path, NEW.seat_approval, NEW.chat_locked, NEW.entry_locked, now())
  ON CONFLICT (owner_uid) DO UPDATE SET
    title = EXCLUDED.title, topic = EXCLUDED.topic, country = EXCLUDED.country, max_seats = EXCLUDED.max_seats,
    theme_id = EXCLUDED.theme_id, image_path = EXCLUDED.image_path, seat_approval = EXCLUDED.seat_approval,
    chat_locked = EXCLUDED.chat_locked, entry_locked = EXCLUDED.entry_locked, updated_at = now();
  RETURN NEW;
END $$ LANGUAGE plpgsql;

CREATE TRIGGER rooms_save_profile
  AFTER UPDATE OF status ON rooms
  FOR EACH ROW WHEN (NEW.status = 'closed' AND OLD.status <> 'closed')
  EXECUTE FUNCTION save_room_profile();
