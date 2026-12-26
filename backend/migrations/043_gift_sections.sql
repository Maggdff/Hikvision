CREATE TABLE gift_sections (
  id text PRIMARY KEY CHECK (id ~ '^[a-z0-9_]{2,32}$'),
  name_ar text NOT NULL CHECK (char_length(name_ar) BETWEEN 1 AND 40),
  icon_path text,
  sort_order integer NOT NULL DEFAULT 0,
  active boolean NOT NULL DEFAULT true,
  updated_at timestamptz NOT NULL DEFAULT now()
);

INSERT INTO gift_sections (id, name_ar, sort_order) VALUES
  ('small', 'خفيفة', 10),
  ('medium', 'متوسطة', 20),
  ('large', 'كبيرة', 30);

ALTER TABLE gifts ADD COLUMN section_id text REFERENCES gift_sections(id);
UPDATE gifts SET section_id = CASE WHEN tier IN ('small', 'medium', 'large') THEN tier ELSE 'small' END;
ALTER TABLE gifts ALTER COLUMN section_id SET NOT NULL, ALTER COLUMN section_id SET DEFAULT 'small';
CREATE INDEX gifts_section_idx ON gifts (section_id);
