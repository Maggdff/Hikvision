CREATE TABLE room_notice_rules (
  id bigserial PRIMARY KEY,
  name text NOT NULL CHECK (char_length(name) BETWEEN 1 AND 80),
  kind text NOT NULL CHECK (kind IN ('gift', 'win')),
  gift_id text REFERENCES gifts(id) ON DELETE CASCADE,
  min_win integer CHECK (min_win BETWEEN 1 AND 100000000),
  asset_path text NOT NULL,
  active boolean NOT NULL DEFAULT true,
  priority integer NOT NULL DEFAULT 0 CHECK (priority BETWEEN -1000 AND 1000),
  legacy_key text UNIQUE,
  creation_key text UNIQUE,
  CHECK (
    (kind = 'gift' AND gift_id IS NOT NULL AND min_win IS NULL) OR
    (kind = 'win' AND min_win IS NOT NULL AND gift_id IS NULL)
  )
);

CREATE INDEX room_notice_rules_gift ON room_notice_rules(gift_id, priority, id)
  WHERE active AND kind='gift';
CREATE INDEX room_notice_rules_win ON room_notice_rules(min_win DESC, priority, id)
  WHERE active AND kind='win';

INSERT INTO room_notice_rules(name,kind,min_win,asset_path,active,legacy_key)
SELECT 'إشعار ربح الكوينزات','win',min_win,win_asset,win_active,'win'
FROM room_notice_settings WHERE singleton AND win_asset IS NOT NULL;

INSERT INTO room_notice_rules(name,kind,gift_id,asset_path,active,legacy_key)
SELECT LEFT(g.name_ar,80),'gift',r.gift_id,r.asset_path,true,'gift:' || r.gift_id
FROM room_notice_gifts r JOIN gifts g ON g.id=r.gift_id;
