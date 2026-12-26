-- أنواع الألعاب تُتحقق في الكود (سجل المحركات) فلا نحتاج ترحيلاً لكل لعبة جديدة.
ALTER TABLE games DROP CONSTRAINT IF EXISTS games_kind_check;
