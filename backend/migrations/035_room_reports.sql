CREATE TABLE room_reports (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  room_id UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  reporter_uid TEXT NOT NULL,
  reason TEXT NOT NULL CHECK (reason IN ('harassment','spam','unsafe_content','other')),
  note TEXT NOT NULL DEFAULT '' CHECK (char_length(note) <= 400),
  status TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open','reviewed','dismissed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_by TEXT,
  decided_at TIMESTAMPTZ,
  CHECK ((status = 'open' AND decided_by IS NULL AND decided_at IS NULL)
      OR (status <> 'open' AND decided_by IS NOT NULL AND decided_at IS NOT NULL))
);
CREATE UNIQUE INDEX room_reports_open_reporter_idx ON room_reports (reporter_uid, room_id) WHERE status = 'open';
CREATE INDEX room_reports_queue_idx ON room_reports (created_at, id) WHERE status = 'open';
CREATE INDEX room_reports_rate_idx ON room_reports (reporter_uid, created_at DESC);
