-- Activate only over the known original releases. Keep administrative visibility and enablement.
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='cat' AND r.version='1.0.0' AND r.entry_path='coin.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('cat','1.0.1',1,'coin.html','269fc941f41ecb51a8538b1616f76b1ab99ec15123803b5d4fc7d3b10617f7eb','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='cat' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='cat' AND version='1.0.1') WHERE slug='cat';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='chess' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('chess','1.0.1',1,'index.html','006d30dde56b2c800eb17a65db9e5480f1003d659a41b02ba2602013b216f407','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='chess' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='chess' AND version='1.0.1') WHERE slug='chess';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='orbit' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('orbit','1.0.1',1,'index.html','a29f3a8fe96c8e52bc9446a50b657f1d773a7f7598ace230d276282a4123bd70','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='orbit' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='orbit' AND version='1.0.1') WHERE slug='orbit';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='ludo' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('ludo','1.0.1',1,'index.html','0a28c1cf26b939bd69282b0e81420c33bebac73503e05bce7d084cbba4487657','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='ludo' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='ludo' AND version='1.0.1') WHERE slug='ludo';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='domino' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('domino','1.0.1',1,'index.html','77647da1dc52227d84552e252f33b08c3b4b6e408691f10054c80a37148f44c1','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='domino' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='domino' AND version='1.0.1') WHERE slug='domino';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='carrom' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('carrom','1.0.1',1,'index.html','d89c6e0b215a76dc359fc89534314dd68c42f5e59f6a1eeb3cf9a85d29b486ab','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='carrom' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='carrom' AND version='1.0.1') WHERE slug='carrom';
END IF; END $$;
DO $$ BEGIN IF EXISTS (SELECT 1 FROM arcade_games g JOIN arcade_releases r ON g.active_release_id=r.id WHERE g.slug='uno' AND r.version='1.0.0' AND r.entry_path='index.html' AND r.created_by='voiceup-build') THEN
INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES('uno','1.0.1',1,'index.html','ad412542dae391f2079a71c4d4534ffa35084c8f718a8d819395c82e44edeaf8','voiceup-build');
UPDATE arcade_releases SET state='verified',verified_by='voiceup-release-check',verified_at=now() WHERE game_slug='uno' AND version='1.0.1';
UPDATE arcade_games SET active_release_id=(SELECT id FROM arcade_releases WHERE game_slug='uno' AND version='1.0.1') WHERE slug='uno';
END IF; END $$;
