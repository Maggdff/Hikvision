CREATE TABLE console_audit (
 id bigserial PRIMARY KEY, actor text NOT NULL, role text, action text NOT NULL, target text,
 status int, created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TRIGGER console_immutable BEFORE UPDATE OR DELETE ON console_audit
 FOR EACH ROW EXECUTE FUNCTION ledger_block_mutation();
CREATE TABLE console_accounts (
 uid text PRIMARY KEY, display_name text, email text, phone text,
 first_seen timestamptz NOT NULL DEFAULT now(), last_seen timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE console_sanctions (
 id bigserial PRIMARY KEY, uid text NOT NULL, actor text NOT NULL,
 kind text NOT NULL CHECK(kind IN ('ban','mute')), reason text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(), expires_at timestamptz, revoked_by text, revoked_at timestamptz
);
CREATE INDEX active_sanctions ON console_sanctions(uid) WHERE revoked_at IS NULL;
CREATE TABLE console_grants (
 id uuid PRIMARY KEY, requester text NOT NULL, recipient text NOT NULL,
 amount int NOT NULL CHECK(amount BETWEEN 1 AND 1000000), reason text NOT NULL,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','approved','rejected')),
 reviewer text, created_at timestamptz NOT NULL DEFAULT now(), reviewed_at timestamptz,
 CHECK(requester<>recipient AND reviewer IS DISTINCT FROM requester AND reviewer IS DISTINCT FROM recipient)
);
CREATE TABLE console_games (kind text PRIMARY KEY, enabled boolean NOT NULL);
CREATE TABLE agencies(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), name text UNIQUE NOT NULL, manager text NOT NULL);
CREATE TABLE agency_contracts(id uuid PRIMARY KEY DEFAULT gen_random_uuid(), agency uuid NOT NULL REFERENCES agencies,
 host text NOT NULL, starts date NOT NULL, ends date NOT NULL, target_hours int NOT NULL CHECK(target_hours>0),
 commission_pct numeric(5,2) NOT NULL CHECK(commission_pct BETWEEN 0 AND 100), CHECK(ends>=starts));
CREATE TABLE support_tickets(id bigserial PRIMARY KEY, uid text NOT NULL, subject text NOT NULL, details text NOT NULL,
 assignee text, resolution text, created_at timestamptz NOT NULL DEFAULT now(), resolved_at timestamptz);
ALTER TABLE rooms ADD COLUMN featured_rank int NOT NULL DEFAULT 0;
CREATE TABLE console_words(word text PRIMARY KEY, created_by text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE account_deletion_requests(uid text PRIMARY KEY, requested_at timestamptz NOT NULL DEFAULT now(),
 reviewer text, decision text CHECK(decision IN ('reviewed','rejected')), reason text, decided_at timestamptz);
CREATE TABLE console_daily(uid text NOT NULL, day date NOT NULL DEFAULT CURRENT_DATE, PRIMARY KEY(uid,day));
CREATE TABLE console_sessions(uid text NOT NULL, signed_at bigint NOT NULL,
 last_seen timestamptz NOT NULL DEFAULT now(), revoked_at timestamptz, PRIMARY KEY(uid,signed_at));
CREATE TABLE host_attendance(uid text NOT NULL,room_id uuid NOT NULL,day date NOT NULL DEFAULT CURRENT_DATE,
 last_ping timestamptz NOT NULL DEFAULT now(),seconds numeric NOT NULL DEFAULT 0,PRIMARY KEY(uid,room_id,day));
CREATE FUNCTION measure_host_presence() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM rooms r JOIN room_seats s ON s.room_id=r.id AND s.uid=r.owner_uid
    WHERE r.id=NEW.room_id AND r.owner_uid=NEW.uid AND r.status='open') THEN
   INSERT INTO host_attendance(uid,room_id,last_ping) VALUES(NEW.uid,NEW.room_id,NEW.last_seen)
   ON CONFLICT(uid,room_id,day) DO UPDATE SET
     seconds=host_attendance.seconds+CASE WHEN TG_OP='UPDATE' AND NEW.last_seen-host_attendance.last_ping BETWEEN interval '0' AND interval '45 seconds'
       THEN extract(epoch FROM NEW.last_seen-host_attendance.last_ping) ELSE 0 END,
     last_ping=greatest(host_attendance.last_ping,NEW.last_seen);
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER host_presence AFTER INSERT OR UPDATE ON room_presence FOR EACH ROW EXECUTE FUNCTION measure_host_presence();
