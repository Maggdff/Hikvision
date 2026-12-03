-- حضور المستخدمين في الغرف: العميل يرسل نبضة كل ~15ث، والخادم ينظّف من انقطعت نبضته (غرف/مقاعد شبحية).
CREATE TABLE room_presence (
  room_id   UUID NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
  uid       TEXT NOT NULL,
  last_seen TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (room_id, uid)
);
CREATE INDEX room_presence_seen ON room_presence(last_seen);
