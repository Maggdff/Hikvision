-- خيار اختياري: الصعود إلى الميكروفون يتطلب موافقة المضيف/المشرف
ALTER TABLE rooms ADD COLUMN IF NOT EXISTS seat_approval BOOLEAN NOT NULL DEFAULT false;
