-- Give unconfigured higher tiers their matching ride without changing sale settings.
INSERT INTO vip_level_perks (level, perk_key)
SELECT v.level, 'car'
FROM vip_levels v
WHERE v.level BETWEEN 3 AND 12
  AND v.active = false AND v.price_coins IS NULL
  AND NOT EXISTS (SELECT 1 FROM vip_level_perks p WHERE p.level = v.level)
ON CONFLICT DO NOTHING;
