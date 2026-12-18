-- A private game is independent from public matchmaking, scoring and the room lobby.
ALTER TABLE games ADD COLUMN private_peer TEXT;
ALTER TABLE games ADD CONSTRAINT private_games_pair CHECK (
  private_peer IS NULL OR (room_id IS NULL AND private_peer <> host_uid AND kind IN ('orbit','chess','domino'))
);
CREATE INDEX games_challenge_receiver ON games (private_peer, updated_at DESC) WHERE private_peer IS NOT NULL;
CREATE INDEX games_challenge_host ON games (host_uid,created_at DESC) WHERE private_peer IS NOT NULL;
