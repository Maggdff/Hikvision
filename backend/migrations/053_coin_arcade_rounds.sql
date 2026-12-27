CREATE TABLE coin_arcade_rounds (
  game text NOT NULL CHECK (game IN ('wheel','golden-dragon','lucky-fruit','royal-gem-wheel')),
  round_id bigint NOT NULL,
  result text NOT NULL,
  PRIMARY KEY (game, round_id)
);
CREATE TABLE coin_arcade_bets (
  game text NOT NULL CHECK (game IN ('wheel','golden-dragon','lucky-fruit','royal-gem-wheel')),
  round_id bigint NOT NULL,
  uid text NOT NULL,
  selection text NOT NULL,
  multiplier integer NOT NULL CHECK (multiplier BETWEEN 1 AND 50),
  amount bigint NOT NULL CHECK (amount > 0),
  request_id text NOT NULL,
  PRIMARY KEY (game, uid, request_id)
);
CREATE INDEX coin_arcade_bets_round_idx ON coin_arcade_bets (game, round_id, uid);
CREATE INDEX coin_arcade_bets_player_idx ON coin_arcade_bets (game, uid, round_id DESC);
CREATE TABLE cat_clear_requests (
  uid text NOT NULL,
  request_id text NOT NULL,
  round_id bigint NOT NULL,
  PRIMARY KEY (uid, request_id)
);
