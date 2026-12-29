CREATE TABLE hunter_arenas(id bigserial PRIMARY KEY, touched bigint NOT NULL, state jsonb);
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='dragon-hunters') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('dragon-hunters','dragon-hunters','صائد التنانين');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('dragon-hunters','1.0.0',1,'coin.html','f5a412c8eeaa3225fa5a18f66e4382cd3401bbecfe6c269d8ac75de0815aef2e','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='dragon-hunters' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='dragon-hunters' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='dragon-hunters';
END IF; END $$;
