-- لحظات المستخدم، مهام يومية، ورسائل خاصة بالصور
CREATE TABLE moments (
  id         BIGSERIAL PRIMARY KEY,
  uid        TEXT NOT NULL,
  body       TEXT NOT NULL DEFAULT '' CHECK (char_length(body) <= 500),
  image_path TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (char_length(body) > 0 OR image_path IS NOT NULL)
);
CREATE INDEX moments_uid_idx ON moments(uid, id DESC);

CREATE TABLE daily_task_claims (
  uid     TEXT NOT NULL,
  task_id TEXT NOT NULL,
  day     DATE NOT NULL,
  PRIMARY KEY (uid, task_id, day)
);

ALTER TABLE dm_messages ADD COLUMN kind TEXT NOT NULL DEFAULT 'text' CHECK (kind IN ('text','image'));
ALTER TABLE dm_messages ADD COLUMN media_path TEXT;
