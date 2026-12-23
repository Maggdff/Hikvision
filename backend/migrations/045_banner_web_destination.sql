ALTER TABLE banners ADD COLUMN target_url text CHECK (
  target_url IS NULL OR (target_url LIKE 'https://%' AND char_length(target_url) <= 2000)
);
