-- صور الملف الشخصي (حتى 4). الملفات نفسها في Supabase Storage؛ هنا المسار فقط. الخانة 0 هي الصورة الرمزية.
CREATE TABLE user_photos (
  uid        TEXT NOT NULL,
  slot       SMALLINT NOT NULL CHECK (slot BETWEEN 0 AND 3),
  path       TEXT NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (uid, slot)
);
