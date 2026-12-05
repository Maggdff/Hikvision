-- المشرفون يُحفظون مع إعدادات غرفة المالك ويُستعادون في غرفته التالية
CREATE TABLE room_profile_mods (
  owner_uid TEXT NOT NULL,
  uid       TEXT NOT NULL,
  PRIMARY KEY (owner_uid, uid)
);

CREATE OR REPLACE FUNCTION save_room_profile() RETURNS trigger AS $$
BEGIN
  INSERT INTO room_profiles(owner_uid, title, topic, country, max_seats, theme_id, image_path, seat_approval, chat_locked, entry_locked, updated_at)
  VALUES (NEW.owner_uid, NEW.title, NEW.topic, NEW.country, NEW.max_seats, NEW.theme_id, NEW.image_path, NEW.seat_approval, NEW.chat_locked, NEW.entry_locked, now())
  ON CONFLICT (owner_uid) DO UPDATE SET
    title = EXCLUDED.title, topic = EXCLUDED.topic, country = EXCLUDED.country, max_seats = EXCLUDED.max_seats,
    theme_id = EXCLUDED.theme_id, image_path = EXCLUDED.image_path, seat_approval = EXCLUDED.seat_approval,
    chat_locked = EXCLUDED.chat_locked, entry_locked = EXCLUDED.entry_locked, updated_at = now();
  DELETE FROM room_profile_mods WHERE owner_uid = NEW.owner_uid;
  INSERT INTO room_profile_mods(owner_uid, uid)
    SELECT NEW.owner_uid, uid FROM room_roles WHERE room_id = NEW.id AND role = 'moderator' AND uid <> NEW.owner_uid;
  RETURN NEW;
END $$ LANGUAGE plpgsql;
