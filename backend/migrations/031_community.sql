-- العائلة، مركز الدعوات، رسائل صوتية
CREATE TABLE families (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name        TEXT NOT NULL CHECK (char_length(name) BETWEEN 2 AND 24),
  emblem      TEXT NOT NULL DEFAULT '★' CHECK (char_length(emblem) BETWEEN 1 AND 4),
  description TEXT NOT NULL DEFAULT '' CHECK (char_length(description) <= 200),
  owner_uid   TEXT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX families_name_idx ON families (lower(name));

CREATE TABLE family_members (
  uid       TEXT PRIMARY KEY,                -- عضو في عائلة واحدة فقط
  family_id UUID NOT NULL REFERENCES families(id) ON DELETE CASCADE,
  role      TEXT NOT NULL DEFAULT 'member' CHECK (role IN ('owner','admin','member')),
  joined_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX family_members_family_idx ON family_members (family_id);

CREATE TABLE invite_codes (
  uid  TEXT PRIMARY KEY,
  code TEXT NOT NULL UNIQUE
);
CREATE TABLE invites (
  invitee_uid TEXT PRIMARY KEY,
  inviter_uid TEXT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX invites_inviter_idx ON invites (inviter_uid);

INSERT INTO app_settings(key, value) VALUES ('invite_reward_inviter', 500), ('invite_reward_invitee', 200), ('family_max_members', 100);

ALTER TABLE dm_messages DROP CONSTRAINT IF EXISTS dm_messages_kind_check;
ALTER TABLE dm_messages ADD CONSTRAINT dm_messages_kind_check CHECK (kind IN ('text','image','voice'));
ALTER TABLE dm_messages ADD COLUMN duration_ms INT CHECK (duration_ms IS NULL OR duration_ms BETWEEN 300 AND 120000);
