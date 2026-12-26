-- Scoped web sessions; never store Firebase credentials or clear session secrets.
CREATE TABLE arcade_sessions (
 digest text PRIMARY KEY CHECK (digest ~ '^[0-9a-f]{64}$'),
 game_id text NOT NULL,
 release_version text NOT NULL,
 uid text NOT NULL CHECK (length(uid) BETWEEN 1 AND 128),
 origin text NOT NULL CHECK (origin LIKE 'https://%' AND length(origin) <= 512),
 match_id uuid NOT NULL,
 expires_at timestamptz NOT NULL CHECK (isfinite(expires_at)),
 FOREIGN KEY (game_id, release_version) REFERENCES arcade_releases(game_slug, version)
);
CREATE INDEX arcade_sessions_expiry ON arcade_sessions(expires_at);
