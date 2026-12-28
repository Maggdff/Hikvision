-- Switch only built-in 1.0.0 COIN clients. Keep previous releases and operator settings.
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='wheel' AND r.version='1.0.0' AND r.entry_path='coin.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('wheel','1.0.2',1,'coin.html','4f2aaf25e9679a3ed4e075a37165cd530eaab2abb796b2221be8a0ec46e399dc','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='wheel' AND version='1.0.2';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='wheel' AND version='1.0.2') WHERE slug='wheel';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='golden-dragon' AND r.version='1.0.0' AND r.entry_path='coin.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('golden-dragon','1.0.2',1,'coin.html','f7409e019b47d0e762784f19b3e6e3224f5b1d79493a504e76b636104d0b8368','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='golden-dragon' AND version='1.0.2';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='golden-dragon' AND version='1.0.2') WHERE slug='golden-dragon';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='lucky-fruit' AND r.version='1.0.0' AND r.entry_path='coin.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('lucky-fruit','1.0.2',1,'coin.html','0d7684b7d425f54f9aa5aedb093c3faf8ce5116672b8cc75897da68185fe08e4','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='lucky-fruit' AND version='1.0.2';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='lucky-fruit' AND version='1.0.2') WHERE slug='lucky-fruit';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='royal-gem-wheel' AND r.version='1.0.0' AND r.entry_path='coin.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('royal-gem-wheel','1.0.2',1,'coin.html','44cf1a2741d6b9fa7cc57d129415c94915cb3142b2af5b819c78e53de15242ba','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='royal-gem-wheel' AND version='1.0.2';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='royal-gem-wheel' AND version='1.0.2') WHERE slug='royal-gem-wheel';
END IF; END $$;
