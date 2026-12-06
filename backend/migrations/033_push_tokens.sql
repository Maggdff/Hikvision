-- رموز إشعارات الأجهزة (FCM). الإرسال الفعلي غير مفعّل بعد؛ نحفظ الرمز فقط.
CREATE TABLE push_tokens (
  token      TEXT PRIMARY KEY CHECK (char_length(token) BETWEEN 20 AND 4096),
  uid        TEXT NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX push_tokens_uid_idx ON push_tokens (uid);
