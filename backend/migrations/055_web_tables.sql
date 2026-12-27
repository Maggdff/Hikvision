DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='chess') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('chess','chess','الشطرنج');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('chess','1.0.0',1,'index.html','b8a0ce1ce4e035e96cd2bbefd6d0db8ebbd4df381d1801e7945f7994912cb70a','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='chess' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='chess' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='chess';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='orbit') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('orbit','orbit','مدار ٤');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('orbit','1.0.0',1,'index.html','ddfde24dd221f04851dbc17f83f3c36e3d6ef2d982466f1474599daf543a39da','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='orbit' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='orbit' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='orbit';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='ludo') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('ludo','ludo','لودو');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('ludo','1.0.0',1,'index.html','0ddef981f451d03a2efa642a6735ee919fdd4cfae8dec7c34362b34bba4110fe','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='ludo' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='ludo' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='ludo';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='carrom') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('carrom','carrom','الكاروم');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('carrom','1.0.0',1,'index.html','6df7d5ce9aaa3390fc91ccc5a113f3b4acb8e2da1f517d24821ed939bf50250e','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='carrom' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='carrom' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='carrom';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='uno') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('uno','uno','UNO');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('uno','1.0.0',1,'index.html','189e2a701b888bf42bcf21a44b25dbb3b93f26ca535cc0371ac1979353f49598','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='uno' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='uno' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='uno';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='domino') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('domino','domino','الدومينو');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('domino','1.0.0',1,'index.html','76b59bbafee545146fca9e74fdb93d388842552ac3850771a3d932fcce621df1','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='domino' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='domino' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='domino';
END IF; END $$;
