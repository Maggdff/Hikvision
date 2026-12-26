-- Ephemeral one-time grants for trusted web game releases; no raw bearer tokens.
CREATE TABLE arcade_launch_grants (
 digest text PRIMARY KEY CHECK (digest ~ '^[0-9a-f]{64}$'),
 uid text NOT NULL CHECK (length(btrim(uid)) BETWEEN 1 AND 128),
 game_id text NOT NULL,
 release_version text NOT NULL,
 origin text NOT NULL CHECK (origin LIKE 'https://%' AND length(origin) BETWEEN 9 AND 512),
 context_id text CHECK (length(btrim(context_id)) BETWEEN 1 AND 128),
 expires_at timestamptz NOT NULL CHECK (isfinite(expires_at)),
 FOREIGN KEY (game_id, release_version) REFERENCES arcade_releases(game_slug, version)
);

CREATE INDEX arcade_launch_grants_expiry ON arcade_launch_grants(expires_at, digest);
