-- ألعاب عامة خارج الغرف + طاولة القط الجشع العالمية (جولات بالوقت، الجميع يراهن على النتيجة نفسها).
ALTER TABLE games ALTER COLUMN room_id DROP NOT NULL;

CREATE TABLE cat_rounds (
  round_id  BIGINT PRIMARY KEY,
  item      SMALLINT NOT NULL CHECK (item BETWEEN 0 AND 7),
  drawn_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  settled   BOOLEAN NOT NULL DEFAULT false
);
CREATE TABLE cat_bets (
  round_id  BIGINT NOT NULL,
  uid       TEXT NOT NULL,
  item      SMALLINT NOT NULL CHECK (item BETWEEN 0 AND 7),
  amount    BIGINT NOT NULL CHECK (amount > 0),
  PRIMARY KEY (round_id, uid, item)
);
CREATE INDEX cat_bets_uid_idx ON cat_bets(uid, round_id DESC);
