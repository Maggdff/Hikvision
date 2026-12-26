CREATE TABLE room_notice_settings (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  win_active boolean NOT NULL DEFAULT false,
  min_win integer NOT NULL DEFAULT 10000 CHECK (min_win BETWEEN 1 AND 100000000),
  win_asset text,
  CHECK (NOT win_active OR win_asset IS NOT NULL)
);
INSERT INTO room_notice_settings DEFAULT VALUES;

CREATE TABLE room_notice_gifts (
  gift_id text PRIMARY KEY REFERENCES gifts(id) ON DELETE CASCADE,
  asset_path text NOT NULL
);

CREATE TABLE room_notices (
  id bigserial PRIMARY KEY,
  source_key text NOT NULL UNIQUE,
  room_id uuid NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('win','gift')),
  actor_uid text NOT NULL,
  recipient_uid text,
  gift_name text,
  amount integer NOT NULL CHECK (amount > 0),
  asset_path text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX room_notices_recent ON room_notices (created_at DESC, id DESC);
CREATE INDEX room_presence_by_user ON room_presence (uid, last_seen DESC);
