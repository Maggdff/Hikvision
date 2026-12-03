-- PK: تحدٍّ مباشر بين غرفتين يُحسب بقيمة الهدايا المستلمة داخل كل غرفة خلال المدة
CREATE TABLE room_pk (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_a      UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  room_b      UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  status      TEXT NOT NULL CHECK (status IN ('pending','active','ended','declined','cancelled')),
  duration_s  INT  NOT NULL CHECK (duration_s BETWEEN 60 AND 900),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  started_at  TIMESTAMPTZ,
  ends_at     TIMESTAMPTZ,
  CHECK (room_a <> room_b)
);
CREATE INDEX room_pk_a_idx ON room_pk(room_a, created_at DESC);
CREATE INDEX room_pk_b_idx ON room_pk(room_b, created_at DESC);
