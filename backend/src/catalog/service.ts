import type pg from 'pg';
import { badRequest, conflict, notFound } from '../errors.js';

export type GiftRow = {
  id: string; nameAr: string; nameEn: string; priceCoins: number; tier: string;
  active: boolean; sortOrder: number; iconPath: string | null; effectPath: string | null;
};
export type FrameRow = {
  id: string; nameAr: string; nameEn: string; priceCoins: number;
  active: boolean; sortOrder: number; assetPath: string | null;
};

const ID_RE = /^[a-z0-9_]{2,32}$/;
const PATH_RE = /^[A-Za-z0-9_./-]{1,200}$/;
const TIERS = ['small', 'medium', 'large'];
const MAX_PRICE = 10_000_000;

/** مسار نسبي أو رابط https كامل؛ null/'' يمسح القيمة. */
function cleanPath(v: unknown): string | null | undefined {
  if (v === undefined) return undefined;
  if (v === null || v === '') return null;
  if (typeof v !== 'string') throw badRequest('invalid_path');
  if (/^https:\/\/[^\s]{4,300}$/.test(v)) return v;
  if (!PATH_RE.test(v) || v.includes('..') || v.startsWith('/')) throw badRequest('invalid_path');
  return v;
}

function cleanText(v: unknown, field: string): string | undefined {
  if (v === undefined) return undefined;
  if (typeof v !== 'string' || v.trim().length < 1 || v.trim().length > 40) throw badRequest(`invalid_${field}`);
  return v.trim();
}

function cleanInt(v: unknown, field: string, min: number, max: number): number | undefined {
  if (v === undefined) return undefined;
  if (typeof v !== 'number' || !Number.isInteger(v) || v < min || v > max) throw badRequest(`invalid_${field}`);
  return v;
}

function minVip(value: unknown) {
  return value === null ? null : cleanInt(value, 'min_vip', 1, 12);
}

export class CatalogService {
  constructor(private pool: pg.Pool, private baseUrl: string) {}

  /** رابط كامل لملف أصل، مع ?v= ليتجدد كاش الجهاز عند تعديل المشرف. */
  url(path: string | null, updatedAt: Date): string | null {
    if (!path) return null;
    if (path.startsWith('https://')) return path;
    if (!this.baseUrl) return null;
    return `${this.baseUrl.replace(/\/+$/, '')}/${path}?v=${updatedAt.getTime()}`;
  }

  async giftSections(admin = false) {
    const { rows } = await this.pool.query(
      `SELECT id, name_ar, icon_path, sort_order, active, updated_at
       FROM gift_sections WHERE $1 OR active ORDER BY sort_order, id`, [admin]);
    return rows.map((x) => ({
      id: x.id as string, nameAr: x.name_ar as string,
      iconUrl: this.url(x.icon_path, x.updated_at),
      ...(admin ? { iconPath: x.icon_path, active: x.active, sortOrder: x.sort_order } : {}),
    }));
  }

  async upsertGiftSection(id: string, b: Record<string, unknown>) {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const name = cleanText(b.nameAr, 'name_ar');
    const icon = cleanPath(b.iconPath);
    const sort = cleanInt(b.sortOrder, 'sort', -1000, 1000);
    if (!name || sort === undefined || typeof b.active !== 'boolean') throw badRequest('missing_fields');
    const saved = await this.pool.query(
      `INSERT INTO gift_sections(id, name_ar, icon_path, sort_order, active)
       VALUES ($1,$2,$3,$4,$5)
       ON CONFLICT (id) DO UPDATE SET name_ar=EXCLUDED.name_ar, icon_path=EXCLUDED.icon_path,
         sort_order=EXCLUDED.sort_order, active=EXCLUDED.active, updated_at=now()
       WHERE NOT $6::boolean`, [id, name, icon ?? null, sort, b.active, b.createOnly === true]);
    if (!saved.rowCount) throw badRequest('section_exists');
  }

  async storeSections(admin = false) {
    const { rows } = await this.pool.query(
      `SELECT id, name_ar, kind, icon_path, sort_order, active, updated_at
         FROM store_sections WHERE $1 OR active ORDER BY sort_order, id`, [admin]);
    return rows.map((x) => ({
      id: x.id as string, nameAr: x.name_ar as string, kind: x.kind as string,
      iconUrl: this.url(x.icon_path, x.updated_at),
      ...(admin ? { iconPath: x.icon_path, active: x.active, sortOrder: x.sort_order } : {}),
    }));
  }

  async upsertStoreSection(id: string, b: Record<string, unknown>) {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const name = cleanText(b.nameAr, 'name_ar');
    const icon = cleanPath(b.iconPath);
    const sort = cleanInt(b.sortOrder, 'sort', -1000, 1000);
    const kind = b.kind;
    if (!name || sort === undefined || typeof b.active !== 'boolean') throw badRequest('missing_fields');
    if (typeof kind !== 'string' ||
        !(id === 'home' ? kind === 'home' : ['avatar', 'mic', 'wave', 'entry', 'card', 'ring', 'title'].includes(kind))) {
      throw badRequest('invalid_store_kind');
    }
    const saved = await this.pool.query(
      `INSERT INTO store_sections (id, name_ar, kind, icon_path, sort_order, active)
       VALUES ($1,$2,$3,$4,$5,$6)
       ON CONFLICT (id) DO UPDATE SET name_ar=EXCLUDED.name_ar, icon_path=EXCLUDED.icon_path,
         sort_order=EXCLUDED.sort_order, active=EXCLUDED.active, updated_at=now()
       WHERE store_sections.kind=EXCLUDED.kind AND NOT $7::boolean`,
      [id, name, kind, icon ?? null, sort, b.active, b.createOnly === true]);
    if (!saved.rowCount) throw badRequest(b.createOnly === true ? 'section_exists' : 'invalid_store_kind');
  }

  async equippedEffects(uids: string[]) {
    if (!uids.length) return [];
    const {rows} = await this.pool.query(
      `SELECT e.uid, e.kind, f.name_ar, f.asset_path, f.updated_at
       FROM user_store_effects e JOIN frames f ON f.id=e.item_id
       LEFT JOIN private_connections b ON b.id=e.bond_id AND b.kind='bond' AND b.status='active'
         AND (b.expires_at IS NULL OR b.expires_at>now()) AND e.uid IN (b.sender_uid,b.receiver_uid)
       WHERE e.uid=ANY($1::text[]) AND f.active AND (e.kind<>'ring' OR b.id IS NOT NULL)`, [uids]);
    return rows.map((x) => ({
      uid: x.uid as string, kind: x.kind as string, nameAr: x.name_ar as string,
      assetUrl: this.url(x.asset_path, x.updated_at),
    }));
  }

  async storeItems(uid: string) {
    const [sections, {rows}] = await Promise.all([
      this.storeSections(),
      this.pool.query(
        `SELECT f.id, f.name_ar, f.price_coins, f.asset_path, f.updated_at, s.kind, f.section_id,
           (f.active AND s.active) AS listed, (u.uid IS NOT NULL) AS owned,
           CASE WHEN s.kind='avatar' THEN a.uid IS NOT NULL
                WHEN s.kind='ring' THEN b.id IS NOT NULL
                ELSE e.uid IS NOT NULL END AS equipped
         FROM frames f JOIN store_sections s ON s.id=f.section_id
         LEFT JOIN user_frames u ON u.frame_id=f.id AND u.uid=$1
         LEFT JOIN user_equipped_frame a ON a.frame_id=f.id AND a.uid=$1
         LEFT JOIN user_store_effects e ON e.item_id=f.id AND e.uid=$1
         LEFT JOIN private_connections b ON b.id=e.bond_id AND b.kind='bond' AND b.status='active'
           AND (b.expires_at IS NULL OR b.expires_at>now()) AND $1 IN (b.sender_uid,b.receiver_uid)
         WHERE (f.active AND s.active) OR u.uid IS NOT NULL
         ORDER BY f.sort_order, f.price_coins, f.id`, [uid]),
    ]);
    return { sections, items: rows.map((x) => ({
      id: x.id, nameAr: x.name_ar, priceCoins: x.price_coins, kind: x.kind, sectionId: x.section_id,
      owned: x.owned, equipped: x.equipped, listed: x.listed,
      assetUrl: this.url(x.asset_path, x.updated_at),
    })) };
  }

  async equipStoreEffect(uid: string, kind: string, itemId: unknown) {
    if (!['mic', 'wave', 'entry', 'card', 'ring', 'title'].includes(kind)) throw badRequest('invalid_store_kind');
    if (itemId === null) {
      await this.pool.query('DELETE FROM user_store_effects WHERE uid=$1 AND kind=$2', [uid, kind]);
      return;
    }
    if (typeof itemId !== 'string' || !ID_RE.test(itemId)) throw badRequest('invalid_id');
    const result = await this.pool.query(
      `INSERT INTO user_store_effects(uid, kind, item_id, bond_id)
       SELECT u.uid, s.kind, f.id, b.id
       FROM user_frames u JOIN frames f ON f.id=u.frame_id
       JOIN store_sections s ON s.id=f.section_id
       LEFT JOIN LATERAL (
         SELECT id FROM private_connections
         WHERE $2='ring' AND kind='bond' AND status='active'
           AND (expires_at IS NULL OR expires_at>now()) AND $1 IN (sender_uid,receiver_uid)
         ORDER BY accepted_at DESC LIMIT 1
       ) b ON true
       WHERE u.uid=$1 AND f.id=$3 AND s.kind=$2 AND f.active AND (s.kind<>'ring' OR b.id IS NOT NULL)
       ON CONFLICT (uid, kind) DO UPDATE SET item_id=EXCLUDED.item_id, bond_id=EXCLUDED.bond_id`, [uid, kind, itemId]);
    if (!result.rowCount) throw badRequest(kind === 'ring' ? 'ring_not_available' : 'effect_not_owned');
  }

  async publicGifts() {
    const g = await this.pool.query(
      `SELECT g.id, g.name_ar, g.name_en, g.price_coins, g.tier, g.icon_path, g.effect_path, g.updated_at, g.min_vip, g.section_id
         FROM gifts g JOIN gift_sections s ON s.id=g.section_id WHERE g.active AND s.active
         ORDER BY g.sort_order, g.price_coins, g.id`);
    return g.rows.map((x) => ({
        id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins, tier: x.tier, minVip: x.min_vip ?? null, sectionId: x.section_id,
        iconUrl: this.url(x.icon_path, x.updated_at), effectUrl: this.url(x.effect_path, x.updated_at),
      }));
  }

  async publicCatalog() {
    const gifts = await this.publicGifts();
    const f = await this.pool.query(
      `SELECT id, name_ar, name_en, price_coins, asset_path, updated_at, min_vip
         FROM frames WHERE active AND section_id IN (SELECT id FROM store_sections WHERE kind='avatar') ORDER BY sort_order, price_coins`);
    const th = await this.pool.query(
      `SELECT id, name_ar, name_en, image_path, updated_at FROM room_themes WHERE active ORDER BY sort_order, id`);
    const tr = await this.pool.query(
      `SELECT id, title, artist, path, updated_at FROM music_tracks WHERE active ORDER BY sort_order, id`);
    return {
      themes: th.rows.map((x) => ({ id: x.id, nameAr: x.name_ar, nameEn: x.name_en, imageUrl: this.url(x.image_path, x.updated_at) })),
      tracks: tr.rows.map((x) => ({ id: x.id, title: x.title, artist: x.artist, url: this.url(x.path, x.updated_at) })),
      gifts,
      frames: f.rows.map((x) => ({
        id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins, minVip: x.min_vip ?? null,
        assetUrl: this.url(x.asset_path, x.updated_at),
      })),
    };
  }

  async adminCatalog() {
    const g = await this.pool.query(
      `SELECT id, name_ar, name_en, price_coins, tier, active, sort_order, icon_path, effect_path, min_vip, section_id FROM gifts ORDER BY sort_order, price_coins`);
    const f = await this.pool.query(
      `SELECT id, name_ar, name_en, price_coins, active, sort_order, asset_path, min_vip, section_id FROM frames ORDER BY sort_order, price_coins`);
    const th = await this.pool.query(
      `SELECT id, name_ar, name_en, image_path, active, sort_order FROM room_themes ORDER BY sort_order, id`);
    const tr = await this.pool.query(
      `SELECT id, title, artist, path, active, sort_order FROM music_tracks ORDER BY sort_order, id`);
    return {
      themes: th.rows.map((x) => ({ id: x.id as string, nameAr: x.name_ar as string, nameEn: x.name_en as string, imagePath: x.image_path as string | null, active: x.active as boolean, sortOrder: x.sort_order as number })),
      tracks: tr.rows.map((x) => ({ id: x.id as string, title: x.title as string, artist: x.artist as string | null, path: x.path as string, active: x.active as boolean, sortOrder: x.sort_order as number })),
      storeSections: await this.storeSections(true),
      giftSections: await this.giftSections(true),
      assetsBaseUrl: this.baseUrl,
      gifts: g.rows.map((x) => ({
        id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins, tier: x.tier,
        active: x.active, sortOrder: x.sort_order, iconPath: x.icon_path, effectPath: x.effect_path, minVip: x.min_vip ?? null, sectionId: x.section_id,
      })),
      frames: f.rows.map((x) => ({
        id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins,
        active: x.active, sortOrder: x.sort_order, assetPath: x.asset_path, minVip: x.min_vip ?? null, sectionId: x.section_id,
      })),
    };
  }

  /** إنشاء أو تعديل هدية. السعر الجديد يسري على الإرسالات القادمة فقط (الدفتر يحفظ السعر وقت كل عملية). */
  async upsertGift(id: string, b: Record<string, unknown>): Promise<void> {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const v = {
      nameAr: cleanText(b.nameAr, 'name_ar'), nameEn: cleanText(b.nameEn, 'name_en'),
      priceCoins: cleanInt(b.priceCoins, 'price', 1, MAX_PRICE), sortOrder: cleanInt(b.sortOrder, 'sort', -1000, 1000),
      iconPath: cleanPath(b.iconPath), effectPath: cleanPath(b.effectPath),
      tier: b.tier === undefined ? undefined : TIERS.includes(b.tier as string) ? (b.tier as string) : (() => { throw badRequest('invalid_tier'); })(),
      active: b.active === undefined ? undefined : typeof b.active === 'boolean' ? b.active : (() => { throw badRequest('invalid_active'); })(),
    };
    const sectionId = b.sectionId;
    if (sectionId !== undefined &&
        (typeof sectionId !== 'string' || !(await this.pool.query('SELECT 1 FROM gift_sections WHERE id=$1', [sectionId])).rowCount)) {
      throw badRequest('invalid_gift_section');
    }
    const exists = (await this.pool.query('SELECT 1 FROM gifts WHERE id = $1', [id])).rowCount;
    if (!exists) {
      if (!v.nameAr || !v.nameEn || v.priceCoins === undefined) throw badRequest('missing_fields');
      await this.pool.query(
        `INSERT INTO gifts(id, name_ar, name_en, price_coins, tier, active, sort_order, icon_path, effect_path, section_id)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)`,
        [id, v.nameAr, v.nameEn, v.priceCoins, v.tier ?? 'small', v.active ?? true, v.sortOrder ?? 0, v.iconPath ?? null, v.effectPath ?? null, sectionId ?? v.tier ?? 'small']);
      return;
    }
    await this.pool.query(
      `UPDATE gifts SET
         name_ar = COALESCE($2, name_ar), name_en = COALESCE($3, name_en), price_coins = COALESCE($4, price_coins),
         tier = COALESCE($5, tier), active = COALESCE($6, active), sort_order = COALESCE($7, sort_order),
         icon_path = CASE WHEN $8::boolean THEN $9 ELSE icon_path END,
         effect_path = CASE WHEN $10::boolean THEN $11 ELSE effect_path END,
         section_id = COALESCE($12, section_id), updated_at = now()
       WHERE id = $1`,
      [id, v.nameAr ?? null, v.nameEn ?? null, v.priceCoins ?? null, v.tier ?? null, v.active ?? null, v.sortOrder ?? null,
        v.iconPath !== undefined, v.iconPath ?? null, v.effectPath !== undefined, v.effectPath ?? null, sectionId ?? null]);
  }

  /** اشتراط مستوى VIP أدنى لهدية (null = للجميع). */
  async setGiftMinVip(id: string, v: unknown): Promise<void> {
    if (v === undefined) return;
    await this.pool.query('UPDATE gifts SET min_vip = $2 WHERE id = $1', [id, minVip(v)]);
  }

  async upsertFrame(id: string, b: Record<string, unknown>): Promise<void> {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const v = {
      nameAr: cleanText(b.nameAr, 'name_ar'), nameEn: cleanText(b.nameEn, 'name_en'),
      priceCoins: cleanInt(b.priceCoins, 'price', 1, MAX_PRICE), sortOrder: cleanInt(b.sortOrder, 'sort', -1000, 1000),
      assetPath: cleanPath(b.assetPath), minVip: minVip(b.minVip),
      active: b.active === undefined ? undefined : typeof b.active === 'boolean' ? b.active : (() => { throw badRequest('invalid_active'); })(),
    };
    const current = await this.pool.query(
      'SELECT s.kind FROM frames f JOIN store_sections s ON s.id=f.section_id WHERE f.id=$1', [id]);
    const exists = Boolean(current.rowCount);
    if (exists && b.createOnly === true) throw conflict('product_exists');
    const sectionId = b.sectionId ?? (exists ? undefined : 'frames');
    let kind = current.rows[0]?.kind as string | undefined;
    if (sectionId !== undefined) {
      if (typeof sectionId !== 'string') throw badRequest('invalid_store_section');
      const section = await this.pool.query('SELECT kind FROM store_sections WHERE id=$1', [sectionId]);
      const selected = section.rows[0]?.kind as string | undefined;
      if (!selected || selected === 'home') throw badRequest('invalid_store_section');
      if (kind && kind !== selected) throw badRequest('invalid_store_kind');
      kind = selected;
    }
    if (kind !== 'avatar' && (!exists || v.assetPath !== undefined)) {
      if ((kind !== 'title' || v.assetPath) && (!v.assetPath || !/\.svga(?:[?#]|$)/i.test(v.assetPath))) {
        throw badRequest('invalid_store_asset');
      }
    }
    if (!exists) {
      if (!v.nameAr || !v.nameEn || v.priceCoins === undefined) throw badRequest('missing_fields');
      const inserted = await this.pool.query(
        `INSERT INTO frames(id, name_ar, name_en, price_coins, active, sort_order, asset_path, section_id, min_vip)
         VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9) ON CONFLICT (id) DO NOTHING`,
        [id, v.nameAr, v.nameEn, v.priceCoins, v.active ?? true, v.sortOrder ?? 0, v.assetPath ?? null, sectionId, v.minVip ?? null]);
      if (!inserted.rowCount) throw conflict('product_exists');
      return;
    }
    const r = await this.pool.query(
      `UPDATE frames SET
         name_ar = COALESCE($2, name_ar), name_en = COALESCE($3, name_en), price_coins = COALESCE($4, price_coins),
         active = COALESCE($5, active), sort_order = COALESCE($6, sort_order),
         asset_path = CASE WHEN $7::boolean THEN $8 ELSE asset_path END,
         section_id = COALESCE($9, section_id), updated_at = now(),
         min_vip = CASE WHEN $10::boolean THEN $11 ELSE min_vip END
       WHERE id = $1`,
      [id, v.nameAr ?? null, v.nameEn ?? null, v.priceCoins ?? null, v.active ?? null, v.sortOrder ?? null,
        v.assetPath !== undefined, v.assetPath ?? null, sectionId ?? null, v.minVip !== undefined, v.minVip ?? null]);
    if (!r.rowCount) throw notFound('frame_not_found');
  }

  async upsertTheme(id: string, b: Record<string, unknown>): Promise<void> {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const nameAr = cleanText(b.nameAr, 'name_ar'), nameEn = cleanText(b.nameEn, 'name_en');
    const sortOrder = cleanInt(b.sortOrder, 'sort', -1000, 1000), imagePath = cleanPath(b.imagePath);
    const active = b.active === undefined ? undefined : typeof b.active === 'boolean' ? b.active : (() => { throw badRequest('invalid_active'); })();
    const exists = (await this.pool.query('SELECT 1 FROM room_themes WHERE id = $1', [id])).rowCount;
    if (!exists) {
      if (!nameAr || !nameEn) throw badRequest('missing_fields');
      await this.pool.query(
        `INSERT INTO room_themes(id, name_ar, name_en, image_path, active, sort_order) VALUES ($1,$2,$3,$4,$5,$6)`,
        [id, nameAr, nameEn, imagePath ?? null, active ?? true, sortOrder ?? 0]);
      return;
    }
    await this.pool.query(
      `UPDATE room_themes SET name_ar = COALESCE($2, name_ar), name_en = COALESCE($3, name_en),
         active = COALESCE($4, active), sort_order = COALESCE($5, sort_order),
         image_path = CASE WHEN $6::boolean THEN $7 ELSE image_path END, updated_at = now() WHERE id = $1`,
      [id, nameAr ?? null, nameEn ?? null, active ?? null, sortOrder ?? null, imagePath !== undefined, imagePath ?? null]);
  }

  async upsertTrack(id: string, b: Record<string, unknown>): Promise<void> {
    if (!ID_RE.test(id)) throw badRequest('invalid_id');
    const title = cleanText(b.title, 'title');
    const artist = b.artist === undefined ? undefined : b.artist === null || b.artist === '' ? null : cleanText(b.artist, 'artist');
    const sortOrder = cleanInt(b.sortOrder, 'sort', -1000, 1000), path = cleanPath(b.path);
    const active = b.active === undefined ? undefined : typeof b.active === 'boolean' ? b.active : (() => { throw badRequest('invalid_active'); })();
    const exists = (await this.pool.query('SELECT 1 FROM music_tracks WHERE id = $1', [id])).rowCount;
    if (!exists) {
      if (!title || !path) throw badRequest('missing_fields');
      await this.pool.query(
        `INSERT INTO music_tracks(id, title, artist, path, active, sort_order) VALUES ($1,$2,$3,$4,$5,$6)`,
        [id, title, artist ?? null, path, active ?? true, sortOrder ?? 0]);
      return;
    }
    if (path === null) throw badRequest('invalid_path');
    await this.pool.query(
      `UPDATE music_tracks SET title = COALESCE($2, title), active = COALESCE($3, active), sort_order = COALESCE($4, sort_order),
         path = COALESCE($5, path), artist = CASE WHEN $6::boolean THEN $7 ELSE artist END, updated_at = now() WHERE id = $1`,
      [id, title ?? null, active ?? null, sortOrder ?? null, path ?? null, artist !== undefined, artist ?? null]);
  }
}
