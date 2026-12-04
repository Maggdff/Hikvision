-- صورة الغرفة (المسار في التخزين فقط)
ALTER TABLE rooms ADD COLUMN IF NOT EXISTS image_path TEXT;
