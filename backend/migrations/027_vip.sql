-- عضوية VIP: المستويات والأسعار والامتيازات تُدار من قاعدة البيانات (لوحة الإدارة)، لا من الكود.
CREATE TABLE vip_levels (
  level         INT PRIMARY KEY CHECK (level BETWEEN 1 AND 12),
  price_coins   INT CHECK (price_coins IS NULL OR price_coins > 0),   -- NULL = غير مضبوط بعد
  duration_days INT NOT NULL DEFAULT 30 CHECK (duration_days BETWEEN 1 AND 365),
  active        BOOLEAN NOT NULL DEFAULT false
);

CREATE TABLE vip_perks (
  key        TEXT PRIMARY KEY CHECK (key ~ '^[a-z0-9_]{2,40}$'),
  title_ar   TEXT NOT NULL,           -- يدعم {v} لقيمة المستوى (مثل نسبة المتابعة)
  icon       TEXT NOT NULL,
  sort_order INT NOT NULL DEFAULT 0
);

CREATE TABLE vip_level_perks (
  level    INT NOT NULL REFERENCES vip_levels(level) ON DELETE CASCADE,
  perk_key TEXT NOT NULL REFERENCES vip_perks(key) ON DELETE CASCADE,
  value    TEXT,
  PRIMARY KEY (level, perk_key)
);

CREATE TABLE user_vip (
  uid          TEXT PRIMARY KEY,
  level        INT NOT NULL REFERENCES vip_levels(level),
  expires_at   TIMESTAMPTZ NOT NULL,
  ledger_tx_id BIGINT REFERENCES ledger_transactions(id),
  gifted_by    TEXT
);

INSERT INTO vip_levels(level) SELECT generate_series(1, 12);
-- السعران المعروفان من تصميم المرجع فقط؛ بقية المستويات تُضبط من الإدارة قبل تفعيلها
UPDATE vip_levels SET price_coins = 40000,  active = true WHERE level = 1;
UPDATE vip_levels SET price_coins = 160000, active = true WHERE level = 2;

INSERT INTO vip_perks(key, title_ar, icon, sort_order) VALUES
  ('elite_stealth',   'دخول رجل غامض الغرفة للتو', 'masks',                 0),
  ('vip_icon',        'أيقونة VIP',                 'verified',              1),
  ('premium_profile', 'براويز مميزة',               'workspace_premium',     2),
  ('entry_effects',   'مؤثرات الدخول',              'bolt',                  3),
  ('car',             'احصل على هذه السيارة',        'directions_car',        4),
  ('more_friends',    'مزيد من الأصدقاء',           'group_add',             5),
  ('follow_bonus',    'المتابعة *{v}',              'person_add_alt',        6),
  ('exclusive_bubble','فقاعة حصرية',                'chat_bubble_outline',   7),
  ('mic_wave',        'وابل',                       'graphic_eq',            8),
  ('hide_country',    'إخفاء الدولة/المنطقة والوقت عبر الإنترنت', 'shield', 9),
  ('exclusive_gifts', 'هدايا حصرية',                'card_giftcard',         10),
  ('kick_immunity',   'منع التعرض للطرد',           'gpp_good',              11),
  ('ban_protection',  'حماية من الحظر',             'block',                 12),
  ('invisible',       'مخفي',                       'visibility_off',        13),
  ('hide_visits',     'إخفاء سجل المشاهدة',        'history_toggle_off',    14),
  ('colored_nick',    'اسم مستعار ملون',           'badge',                 15),
  ('color_id',        'معرّف اللون',               'tag',                   16),
  ('dynamic_avatar',  'صورة رمزية ديناميكية',       'account_circle',        17),
  ('kick_users',      'إزالة المستخدمين',          'logout',                18),
  ('exclusive_emoji', 'إيموجي حصرية',              'emoji_emotions',        19),
  ('no_follow',       'لا تتبع',                    'person_off',            20),
  ('typing_effect',   'تأثير الكتابة الملون',      'keyboard',              21),
  ('colored_name',    'اسم ملون',                   'drive_file_rename_outline', 22),
  ('profile_decor',   'تأثير تزيين الملف الشخصي',  'auto_awesome',          23),
  ('no_hide_entry',   'لا يمكن إخفاء تأثيرات الدخولية', 'no_photography',    24),
  ('profile_effect',  'تأثير تزيين البروفيل',      'stars',                 25),
  ('animated_cover',  'صورة غلاف متحرك',           'movie_filter',          26);

-- كما يظهر في صورتي المرجع للمستويين 1 و2 (المتابعة 140% و200%)
INSERT INTO vip_level_perks(level, perk_key, value)
  SELECT l.level, p.key,
         CASE WHEN p.key = 'follow_bonus' THEN (CASE l.level WHEN 1 THEN '140%' ELSE '200%' END) END
    FROM vip_levels l CROSS JOIN vip_perks p WHERE l.level IN (1, 2);
