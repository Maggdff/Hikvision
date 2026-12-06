-- إطار SVGA تلقائي لكل مستوى VIP (يظهر حول صورة العضو إن لم يلبس إطاراً من المتجر)
ALTER TABLE vip_levels ADD COLUMN frame_path TEXT;
