-- الرسائل الخاصة بين مستخدمين. المحادثة = زوج مرتّب (user_a < user_b) لتكون واحدة لكل اثنين.
CREATE TABLE dm_messages (
  id         BIGSERIAL PRIMARY KEY,
  user_a     TEXT NOT NULL,
  user_b     TEXT NOT NULL,
  sender_uid TEXT NOT NULL,
  body       TEXT NOT NULL CHECK (char_length(body) BETWEEN 1 AND 500),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (user_a < user_b),
  CHECK (sender_uid = user_a OR sender_uid = user_b)
);
CREATE INDEX dm_pair_idx ON dm_messages(user_a, user_b, id);
CREATE INDEX dm_sender_idx ON dm_messages(sender_uid, created_at);

-- آخر رسالة قرأها كل طرف في كل محادثة (للعدّاد غير المقروء)
CREATE TABLE dm_reads (
  uid          TEXT NOT NULL,
  peer_uid     TEXT NOT NULL,
  last_read_id BIGINT NOT NULL DEFAULT 0,
  PRIMARY KEY (uid, peer_uid)
);

-- حظر: من حظرته لا يستطيع مراسلتك
CREATE TABLE dm_blocks (
  blocker_uid TEXT NOT NULL,
  blocked_uid TEXT NOT NULL,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_uid, blocked_uid),
  CHECK (blocker_uid <> blocked_uid)
);
