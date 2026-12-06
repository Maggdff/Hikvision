-- حدود المتابعة والأصدقاء (قابلة للضبط من الإدارة) وسيارة VIP لكل مستوى
CREATE TABLE app_settings (
  key   TEXT PRIMARY KEY,
  value INT NOT NULL CHECK (value BETWEEN 1 AND 100000)
);
INSERT INTO app_settings(key, value) VALUES ('follow_limit', 200), ('friend_limit', 100);

ALTER TABLE vip_levels ADD COLUMN car_path TEXT;
UPDATE vip_perks SET title_ar = 'مزيد من الأصدقاء {v}' WHERE key = 'more_friends';

-- وضع الدخول يختاره العضو: NULL (عادي/مؤثرات) أو 'mystery' (رجل غامض) أو 'invisible' (مخفي)
ALTER TABLE user_vip ADD COLUMN entry_mode TEXT CHECK (entry_mode IS NULL OR entry_mode IN ('mystery','invisible'));
