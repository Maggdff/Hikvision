ALTER TABLE banners
  ADD COLUMN creation_key text UNIQUE,
  ADD COLUMN image_path text,
  ADD COLUMN page_image_path text,
  ADD COLUMN page_title text CHECK (char_length(page_title) BETWEEN 1 AND 80),
  ADD COLUMN page_body text NOT NULL DEFAULT '' CHECK (char_length(page_body) <= 6000),
  ADD COLUMN art text NOT NULL DEFAULT 'events' CHECK (art IN ('games', 'leaders', 'events')),
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();

UPDATE banners SET page_title=title, page_body=COALESCE(subtitle, '');
ALTER TABLE banners ALTER COLUMN page_title SET NOT NULL;

INSERT INTO banners(title, subtitle, page_title, page_body, art, sort_order)
SELECT v.title, v.subtitle, v.title, v.body, v.art, v.sort_order
FROM (VALUES
  ('الألعاب', 'تصفّح الألعاب والتحديات', 'استكشف ألعاب VoiceUp وشارك أصدقاءك في تحدٍّ جديد.', 'games', -30),
  ('المتصدرون', 'شاهد قائمة الصدارة', 'تابع إنجازات أبرز الأعضاء في مجتمع VoiceUp.', 'leaders', -20),
  ('الفعاليات', 'الفعاليات الجارية والقادمة', 'تعرّف على أخبار مجتمع VoiceUp والمناسبات الجديدة.', 'events', -10)
) AS v(title, subtitle, body, art, sort_order)
WHERE NOT EXISTS (SELECT 1 FROM banners WHERE banners.title=v.title);
