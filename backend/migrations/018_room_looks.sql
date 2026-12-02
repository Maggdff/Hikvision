-- خلفيات مدمجة للغرف (تُرسم في التطبيق بالمعرّف، بلا صور خارجية) + قفل المقاعد + زيارات الملف + تصنيفات الغرف
INSERT INTO room_themes(id, name_ar, name_en, image_path, active, sort_order) VALUES
  ('bg_aurora',  'الشفق',     'Aurora',   NULL, true, 101),
  ('bg_sunset',  'الغروب',    'Sunset',   NULL, true, 102),
  ('bg_ocean',   'المحيط',    'Ocean',    NULL, true, 103),
  ('bg_forest',  'الغابة',    'Forest',   NULL, true, 104),
  ('bg_candy',   'الحلوى',    'Candy',    NULL, true, 105),
  ('bg_galaxy',  'المجرّة',   'Galaxy',   NULL, true, 106),
  ('bg_desert',  'الصحراء',   'Desert',   NULL, true, 107),
  ('bg_rose',    'الوردي',    'Rose',     NULL, true, 108),
  ('bg_mint',    'النعناع',   'Mint',     NULL, true, 109),
  ('bg_night',   'الليل',     'Night',    NULL, true, 110),
  ('bg_royal',   'الملكي',    'Royal',    NULL, true, 111),
  ('bg_peach',   'الخوخ',     'Peach',    NULL, true, 112)
ON CONFLICT (id) DO NOTHING;

CREATE TABLE room_seat_locks (
  room_id   UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  seat_no   INT  NOT NULL CHECK (seat_no >= 0),
  locked_by TEXT NOT NULL,
  locked_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, seat_no)
);

CREATE TABLE profile_visits (
  visitor_uid TEXT NOT NULL,
  target_uid  TEXT NOT NULL,
  last_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (visitor_uid, target_uid)
);
CREATE INDEX profile_visits_target ON profile_visits(target_uid);
