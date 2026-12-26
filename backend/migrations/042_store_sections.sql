CREATE TABLE store_sections (
  id text PRIMARY KEY CHECK (id ~ '^[a-z0-9_]{2,32}$'),
  name_ar text NOT NULL CHECK (char_length(name_ar) BETWEEN 1 AND 40),
  kind text NOT NULL CHECK (kind IN ('home', 'avatar', 'mic', 'wave', 'entry', 'card', 'ring', 'title')),
  icon_path text,
  sort_order integer NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK ((id = 'home') = (kind = 'home'))
);

INSERT INTO store_sections (id, name_ar, kind, sort_order) VALUES
  ('home', 'الرئيسية', 'home', 0),
  ('frames', 'الإطارات', 'avatar', 10),
  ('microphones', 'إطار المايك', 'mic', 20),
  ('waves', 'موجات الكلام', 'wave', 30),
  ('entries', 'تأثيرات الدخول', 'entry', 40),
  ('cards', 'خلفية بطاقة', 'card', 50),
  ('rings', 'خواتم CP', 'ring', 60),
  ('titles', 'لقب ملوّن', 'title', 70);

ALTER TABLE frames ADD COLUMN section_id text NOT NULL DEFAULT 'frames'
  REFERENCES store_sections(id) CHECK (section_id <> 'home');

CREATE INDEX frames_section_idx ON frames (section_id);

CREATE TABLE user_store_effects (
  uid text NOT NULL,
  kind text NOT NULL CHECK (kind IN ('mic', 'wave', 'entry', 'card', 'ring', 'title')),
  item_id text NOT NULL,
  bond_id uuid REFERENCES private_connections(id) ON DELETE CASCADE,
  PRIMARY KEY (uid, kind),
  FOREIGN KEY (uid, item_id) REFERENCES user_frames(uid, frame_id) ON DELETE CASCADE,
  CHECK ((kind = 'ring') = (bond_id IS NOT NULL))
);
