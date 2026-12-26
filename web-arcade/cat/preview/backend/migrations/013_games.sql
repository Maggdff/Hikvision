-- ألعاب جماعية داخل الغرفة. الخادم هو الحَكَم الوحيد: الأوراق المخفية تبقى في state ولا تُرسل إلا لصاحبها.
CREATE TABLE games (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id       UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  kind          TEXT NOT NULL CHECK (kind IN ('uno')),
  status        TEXT NOT NULL DEFAULT 'lobby' CHECK (status IN ('lobby','playing','finished','cancelled')),
  host_uid      TEXT NOT NULL,
  state         JSONB,
  version       INT NOT NULL DEFAULT 0,
  turn_deadline TIMESTAMPTZ,
  winner_uid    TEXT,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- لعبة نشطة واحدة فقط لكل غرفة
CREATE UNIQUE INDEX games_one_active_per_room ON games(room_id) WHERE status IN ('lobby','playing');

CREATE TABLE game_players (
  game_id   UUID NOT NULL REFERENCES games(id) ON DELETE CASCADE,
  uid       TEXT NOT NULL,
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (game_id, uid)
);
