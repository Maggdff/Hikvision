-- أوضاع المقاعد حتى 20، قفل الدردشة، وإغلاق الدخول على الجدد
ALTER TABLE rooms DROP CONSTRAINT IF EXISTS rooms_max_seats_check;
ALTER TABLE rooms ADD CONSTRAINT rooms_max_seats_check CHECK (max_seats BETWEEN 2 AND 20);
ALTER TABLE rooms ADD COLUMN IF NOT EXISTS chat_locked  BOOLEAN NOT NULL DEFAULT false;
ALTER TABLE rooms ADD COLUMN IF NOT EXISTS entry_locked BOOLEAN NOT NULL DEFAULT false;
