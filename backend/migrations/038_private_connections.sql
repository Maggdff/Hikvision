CREATE TABLE private_connections (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  sender_uid TEXT NOT NULL,
  receiver_uid TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('call','bond','guardian')),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','active','closed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  accepted_at TIMESTAMPTZ,
  sender_seen TIMESTAMPTZ,
  receiver_seen TIMESTAMPTZ,
  expires_at TIMESTAMPTZ,
  closed_at TIMESTAMPTZ,
  cleanup_pending BOOLEAN NOT NULL DEFAULT false,
  CHECK (sender_uid<>receiver_uid)
);
CREATE UNIQUE INDEX connection_pair ON private_connections(kind,least(sender_uid,receiver_uid),greatest(sender_uid,receiver_uid))
  WHERE status<>'closed';
CREATE INDEX connections_sender ON private_connections(sender_uid,created_at DESC);
CREATE INDEX connections_receiver ON private_connections(receiver_uid,status);
CREATE INDEX connection_expiry ON private_connections(expires_at) WHERE status<>'closed';
CREATE INDEX connection_cleanup ON private_connections(closed_at) WHERE cleanup_pending;
