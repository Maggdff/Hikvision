-- تفعيل أثر امتيازات VIP
ALTER TABLE room_messages DROP CONSTRAINT IF EXISTS room_messages_kind_check;
ALTER TABLE room_messages ADD CONSTRAINT room_messages_kind_check CHECK (kind IN ('text','gift','entry'));
ALTER TABLE user_vip ADD COLUMN name_color TEXT CHECK (name_color IS NULL OR name_color ~ '^#[0-9A-Fa-f]{6}$');
ALTER TABLE gifts  ADD COLUMN min_vip INT CHECK (min_vip IS NULL OR min_vip BETWEEN 1 AND 12);
ALTER TABLE frames ADD COLUMN min_vip INT CHECK (min_vip IS NULL OR min_vip BETWEEN 1 AND 12);
