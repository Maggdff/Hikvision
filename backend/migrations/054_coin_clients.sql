-- Register only new games. Preserve existing operator settings.
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='cat') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('cat','cat','القط الجشع');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('cat','1.0.0',1,'coin.html','1581bc1791fbe84bdf08165559720ab7760c7c080d523263a5a5fb29632ea18a','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='cat' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='cat' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='cat';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='wheel') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('wheel','wheel','عجلة الحظ');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('wheel','1.0.0',1,'coin.html','bdda77c09bf9b1e20d5aca41127989a41cbc35434755555ddccceff90fc8355b','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='wheel' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='wheel' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='wheel';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='golden-dragon') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('golden-dragon','golden-dragon','التنين الذهبي');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('golden-dragon','1.0.0',1,'coin.html','5c40348a8bd0c8e88026bdb1a190b0e2aa203918ddf0878b9e8ec62ce02be67d','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='golden-dragon' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='golden-dragon' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='golden-dragon';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='lucky-fruit') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('lucky-fruit','lucky-fruit','الفواكه المحظوظة');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('lucky-fruit','1.0.0',1,'coin.html','c1675134c5555d65dd5111f4c28b77ebf0bba968a0c135f05110aef19082340e','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='lucky-fruit' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='lucky-fruit' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='lucky-fruit';
END IF; END $$;
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM arcade_games WHERE slug='royal-gem-wheel') THEN
INSERT INTO arcade_games(slug,engine_kind,title) VALUES('royal-gem-wheel','royal-gem-wheel','عجلة الجواهر');
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,state,created_by,verified_by,verified_at) VALUES('royal-gem-wheel','1.0.0',1,'coin.html','58dfce61682ffeb88315392df5e6a6250a7d46d46361d9d70343f003fe652ef5','draft','voiceup-build',NULL,NULL);
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='royal-gem-wheel' AND version='1.0.0';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='royal-gem-wheel' AND version='1.0.0'), is_enabled=true,is_visible=true WHERE slug='royal-gem-wheel';
END IF; END $$;
