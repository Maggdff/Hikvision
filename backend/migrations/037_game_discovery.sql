-- No copy of cards, hands or room history is needed to calculate the standings.
CREATE INDEX games_public_match ON games (kind, updated_at DESC)
 WHERE room_id IS NULL AND status = 'lobby';
CREATE INDEX games_public_results ON games (updated_at DESC, winner_uid)
 WHERE room_id IS NULL AND status = 'finished';
CREATE INDEX game_players_recent ON game_players (uid, game_id);
