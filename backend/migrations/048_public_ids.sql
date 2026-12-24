-- One namespace across accounts and persistent personal rooms.
CREATE TABLE public_ids (
  public_id integer PRIMARY KEY CHECK (public_id BETWEEN 100000 AND 999999),
  owner_uid text NOT NULL,
  kind text NOT NULL CHECK (kind IN ('user','room')),
  UNIQUE (owner_uid, kind)
);

CREATE FUNCTION reserve_public_id(p_uid text, p_kind text) RETURNS integer
LANGUAGE plpgsql AS $$
DECLARE
  result integer;
  candidate integer;
  attempts integer := 0;
BEGIN
  LOOP
    SELECT public_id INTO result FROM public_ids WHERE owner_uid=p_uid AND kind=p_kind;
    IF FOUND THEN RETURN result; END IF;
    candidate := 100000 + floor(random()*900000)::integer;
    IF attempts >= 12 THEN
      -- Scan from a random offset when the namespace is almost full.
      SELECT 100000 + ((candidate-100000+i) % 900000) INTO candidate
      FROM generate_series(0,899999) AS g(i)
      WHERE NOT EXISTS (SELECT FROM public_ids WHERE public_id=100000+((candidate-100000+i) % 900000))
      LIMIT 1;
      IF NOT FOUND THEN RAISE EXCEPTION 'public_ids_exhausted' USING ERRCODE='P6001'; END IF;
    END IF;
    INSERT INTO public_ids(public_id,owner_uid,kind) VALUES(candidate,p_uid,p_kind)
    ON CONFLICT DO NOTHING RETURNING public_id INTO result;
    IF FOUND THEN RETURN result; END IF;
    attempts := attempts+1;
  END LOOP;
END;
$$;

CREATE FUNCTION room_public_id(p_uid text) RETURNS integer LANGUAGE sql STABLE AS $$
  SELECT public_id FROM public_ids WHERE owner_uid=p_uid AND kind='room'
$$;

DO $$
DECLARE account text;
BEGIN
  FOR account IN SELECT uid FROM console_accounts UNION SELECT owner_uid FROM rooms UNION SELECT owner_uid FROM room_profiles LOOP
    PERFORM reserve_public_id(account,'user');
    PERFORM reserve_public_id(account,'room');
  END LOOP;
END;
$$;
