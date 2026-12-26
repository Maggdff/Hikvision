-- Opt-in web clients. Existing native engines, ledgers and sessions are untouched.
CREATE TABLE arcade_games (
 slug text PRIMARY KEY CHECK (slug ~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$' AND length(slug)<=48),
 engine_kind text NOT NULL CHECK (engine_kind ~ '^[a-z][a-z0-9]*(-[a-z0-9]+)*$' AND length(engine_kind)<=48),
 title text NOT NULL CHECK (length(btrim(title)) BETWEEN 1 AND 120),
 is_enabled boolean NOT NULL DEFAULT false,
 is_visible boolean NOT NULL DEFAULT false,
 sort_order int NOT NULL DEFAULT 0 CHECK (sort_order BETWEEN 0 AND 10000),
 active_release_id uuid,
 active_release_state text GENERATED ALWAYS AS ('verified'::text) STORED,
 settings jsonb NOT NULL DEFAULT '{}'::jsonb CHECK (jsonb_typeof(settings) = 'object' AND octet_length(settings::text)<=16384),
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK (NOT is_enabled OR active_release_id IS NOT NULL)
);

CREATE TABLE arcade_releases (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 game_slug text NOT NULL REFERENCES arcade_games(slug),
 version text NOT NULL CHECK (version ~ '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'),
 sdk_version int NOT NULL CHECK (sdk_version BETWEEN 1 AND 65535),
 -- A relative static HTML entry within an immutable release directory, not a URL.
 entry_path text NOT NULL CHECK (
   length(entry_path) BETWEEN 6 AND 255
   AND entry_path ~ '^([A-Za-z0-9_-][A-Za-z0-9._-]*/)*[A-Za-z0-9_-][A-Za-z0-9._-]*[.]html$'
 ),
 sha256 text NOT NULL CHECK (sha256 ~ '^[0-9a-f]{64}$'),
 state text NOT NULL DEFAULT 'draft' CHECK (state IN ('draft', 'verified')),
 created_by text NOT NULL CHECK (length(created_by) BETWEEN 1 AND 128),
 created_at timestamptz NOT NULL DEFAULT now(),
 verified_by text CHECK (length(verified_by) BETWEEN 1 AND 128),
 verified_at timestamptz,
 UNIQUE (game_slug, version),
 UNIQUE (game_slug, id, state),
 CHECK (
   (state = 'draft' AND verified_by IS NULL AND verified_at IS NULL)
   OR (state = 'verified' AND verified_by IS NOT NULL AND verified_at IS NOT NULL AND verified_at >= created_at)
 )
);

-- A pointer can be cleared while disabled or switched atomically to another verified release.
ALTER TABLE arcade_games ADD CONSTRAINT arcade_games_verified_release
 FOREIGN KEY (slug, active_release_id, active_release_state)
 REFERENCES arcade_releases (game_slug, id, state);

CREATE INDEX arcade_games_discovery ON arcade_games(sort_order, slug)
 WHERE is_enabled AND is_visible;

CREATE FUNCTION arcade_release_history_guard() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF TG_OP = 'INSERT' THEN
   IF NEW.state <> 'draft' THEN
     RAISE EXCEPTION 'arcade releases must start as drafts' USING ERRCODE = '23514';
   END IF;
   RETURN NEW;
 END IF;
 IF TG_OP = 'DELETE' THEN
   RAISE EXCEPTION 'arcade release history is immutable' USING ERRCODE = '23514';
 END IF;
 IF OLD.state = 'draft' AND NEW.state = 'verified'
    AND (to_jsonb(NEW) - 'state' - 'verified_by' - 'verified_at') =
        (to_jsonb(OLD) - 'state' - 'verified_by' - 'verified_at') THEN
   RETURN NEW;
 END IF;
 RAISE EXCEPTION 'arcade release content is immutable' USING ERRCODE = '23514';
END $$;

CREATE TRIGGER arcade_releases_preserve_history
 BEFORE INSERT OR UPDATE OR DELETE ON arcade_releases
 FOR EACH ROW EXECUTE FUNCTION arcade_release_history_guard();
