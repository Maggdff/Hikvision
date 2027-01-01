import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { EconomyService } from '../economy/service.js';

export interface VipPerk { key: string; title: string; icon: string; value: string | null }
export interface VipLevel { level: number; priceCoins: number | null; durationDays: number; active: boolean; carUrl: string | null; carPath: string | null; carPreset: number | null; frameUrl: string | null; framePath: string | null; framePreset: number | null; perks: VipPerk[] }
const skinKeys = new Set(['entry_effects', 'animated_cover', 'exclusive_bubble', 'profile_effect', 'profile_decor']);
const nameKeys = new Set(['colored_name','colored_nick']);
function validSkin(key: string, path: string): boolean {
  return (!nameKeys.has(key) && validMedia(path,false)) ||
    (path.startsWith('https://') && validMedia(path,true));
}
function validMedia(path: string, svga: boolean): boolean {
  if (path.length > 1024 || /[\s\\]/.test(path)) return false;
  if (svga && /^[\w.-]+(?:\/[\w.-]+)*\.svga$/i.test(path)) return !path.split('/').some(x => x === '.' || x === '..');
  try {
    const u = new URL(path);
    return u.protocol === 'https:' && !u.username && !u.password &&
      (svga ? /\.svga$/i : /\.(png|webp|gif|jpe?g)$/i).test(u.pathname);
  } catch { return false; }
}
interface VipStyle { expiresAt: string; media: Record<string,string>; level: number; perks: string[]; nameColor: string | null; entryMode: 'mystery' | 'invisible' | null; frameUrl: string | null; framePreset: number | null }
export interface VipMine { level: number; expiresAt: string }

/** عضوية VIP: الشراء يمرّ بدفتر الأستاذ ذرّياً مع منح العضوية. لا بيانات ثابتة في الكود. */
export class VipService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly economy: EconomyService,
    private readonly assetUrl: (path: string) => string | null = () => null,
  ) {}

  private mediaUrl(path: string) {
    return /^https:\/\//i.test(path) ? path : this.assetUrl(path);
  }

  /** قيمة امتياز كنسبة (مثل 140% → 1.4)؛ بلا امتياز أو بلا قيمة → 1. */
  async multiplier(uid: string, key: string): Promise<number> {
    const r = await this.pool.query(
      `SELECT lp.value FROM user_vip u JOIN vip_level_perks lp ON lp.level = u.level AND lp.perk_key = $2
        WHERE u.uid = $1 AND u.expires_at > now()`,
      [uid, key],
    );
    const m = /^(\d{2,4})%$/.exec((r.rows[0]?.value as string | null) ?? '');
    return m ? Number(m[1]) / 100 : r.rowCount && (key === 'more_friends' || key === 'follow_bonus') ? 1.5 : 1;
  }

  /** سيارة المستوى الفعّال إن امتلك امتياز «السيارة». */
  async entryCar(uid: string): Promise<{ carUrl: string | null; carPreset: number | null } | null> {
    const r = await this.pool.query(
      `SELECT v.level, v.car_path FROM user_vip u JOIN vip_levels v ON v.level = u.level
         JOIN vip_level_perks lp ON lp.level = u.level AND lp.perk_key = 'car'
        WHERE u.uid = $1 AND u.expires_at > now()`,
      [uid],
    );
    const row = r.rows[0];
    if (!row) return null;
    return row.car_path ? { carUrl: this.mediaUrl(row.car_path), carPreset: null }
      : { carUrl: null, carPreset: row.level };
  }

  async setting(key: string): Promise<number> {
    const r = await this.pool.query('SELECT value FROM app_settings WHERE key = $1', [key]);
    return r.rows[0]?.value ?? 0;
  }

  async settings(): Promise<Record<string, number>> {
    const r = await this.pool.query('SELECT key, value FROM app_settings');
    return Object.fromEntries(r.rows.map((x) => [x.key as string, x.value as number]));
  }

  async setSetting(key: string, value: unknown): Promise<void> {
    if (!['follow_limit', 'friend_limit', 'invite_reward_inviter', 'invite_reward_invitee', 'family_max_members'].includes(key)) throw notFound('setting_not_found');
    if (!Number.isInteger(value) || (value as number) < 1 || (value as number) > 100000) throw badRequest('invalid_value');
    await this.pool.query('UPDATE app_settings SET value = $2 WHERE key = $1', [key, value]);
  }


  async mine(uid: string): Promise<VipMine | null> {
    const r = await this.pool.query('SELECT level, expires_at FROM user_vip WHERE uid = $1 AND expires_at > now()', [uid]);
    return r.rows[0] ? { level: r.rows[0].level, expiresAt: (r.rows[0].expires_at as Date).toISOString() } : null;
  }

  /** مستوى VIP الفعّال وامتيازاته، أو null. */
  async info(uid: string): Promise<VipStyle | null> {
    return (await this.styles([uid]))[uid] ?? null;
  }

  async hasPerk(uid: string, key: string): Promise<boolean> {
    return !!(await this.info(uid))?.perks.includes(key);
  }

  /** أنماط العرض العلنية لعدة مستخدمين (للأسماء الملونة والأيقونة والإخفاء). VIP فعّال فقط. */
  async styles(uids: string[]): Promise<Record<string, VipStyle>> {
    const out: Record<string, VipStyle> = Object.create(null);
    if (!uids.length) return out;
    const r = await this.pool.query(
      `SELECT u.uid, u.level, u.expires_at, u.name_color, u.entry_mode, v.frame_path,
              jsonb_object_agg(lp.perk_key,lp.value) FILTER (WHERE lp.value IS NOT NULL) AS props,
              COALESCE(array_agg(lp.perk_key ORDER BY lp.perk_key) FILTER (WHERE lp.perk_key IS NOT NULL), '{}') AS perks
         FROM user_vip u JOIN vip_levels v ON v.level = u.level LEFT JOIN vip_level_perks lp ON lp.level = u.level
        WHERE u.uid = ANY($1::text[]) AND u.expires_at > now()
        GROUP BY u.uid, u.level, u.name_color, u.entry_mode, v.frame_path`, [uids.slice(0, 60)]);
    for (const row of r.rows) {
      const has = (k: string) => row.perks.includes(k);
      const media: Record<string,string> = {};
      for (const k of [...skinKeys,...nameKeys]) if (row.props?.[k] && validSkin(k,row.props[k])) media[k] = row.props[k];
      out[row.uid] = { level: row.level, perks: row.perks, expiresAt: row.expires_at.toISOString(), media,
        nameColor: has('colored_name') || has('colored_nick') || has('color_id') ? row.name_color : null,
        entryMode: has(row.entry_mode === 'mystery' ? 'elite_stealth' : 'invisible') ? row.entry_mode : null,
        frameUrl: row.frame_path && row.perks.includes('premium_profile') ? this.mediaUrl(row.frame_path) : null,
        framePreset: row.frame_path || !has('premium_profile') ? null : row.level };
    }
    return out;
  }

  async setEntryMode(uid: string, mode: unknown): Promise<void> {
    const i = await this.info(uid);
    if (!i) throw forbidden('vip_required');
    if (mode !== null && mode !== 'mystery' && mode !== 'invisible') throw badRequest('invalid_mode');
    if (mode === 'mystery' && !i.perks.includes('elite_stealth')) throw forbidden('vip_required');
    if (mode === 'invisible' && !i.perks.includes('invisible')) throw forbidden('vip_required');
    await this.pool.query('UPDATE user_vip SET entry_mode = $2 WHERE uid = $1', [uid, mode]);
  }

  async setNameColor(uid: string, color: string | null): Promise<void> {
    const i = await this.info(uid);
    if (!i || !(i.perks.includes('colored_name') || i.perks.includes('colored_nick') || i.perks.includes('color_id'))) throw forbidden('vip_required');
    if (color !== null && !/^#[0-9A-Fa-f]{6}$/.test(color)) throw badRequest('invalid_color');
    await this.pool.query('UPDATE user_vip SET name_color = $2 WHERE uid = $1', [uid, color]);
  }

  async catalog(uid: string): Promise<{ levels: VipLevel[]; mine: VipMine | null; perkCatalog: { key: string; title: string; icon: string }[] }> {
    const lv = await this.pool.query('SELECT level, price_coins, duration_days, active, car_path, frame_path FROM vip_levels ORDER BY level');
    const pk = await this.pool.query(
      `SELECT lp.level, p.key, p.title_ar, p.icon, lp.value FROM vip_level_perks lp
         JOIN vip_perks p ON p.key = lp.perk_key ORDER BY p.sort_order`,
    );
    const levels: VipLevel[] = lv.rows.map((x) => ({
      level: x.level, priceCoins: x.price_coins, durationDays: x.duration_days, active: x.active,
      carUrl: x.car_path ? this.mediaUrl(x.car_path as string) : null,
      carPreset: x.car_path ? null : x.level,
      carPath: (x.car_path as string | null) ?? null,
      frameUrl: x.frame_path ? this.mediaUrl(x.frame_path as string) : null,
      framePath: (x.frame_path as string | null) ?? null,
      framePreset: x.frame_path ? null : x.level,
      perks: pk.rows.filter((p) => p.level === x.level).map((p) => ({
        key: p.key, icon: p.icon, value: p.value,
        title: (p.title_ar as string).replace('{v}', (p.value as string | null) ?? '').trim(),
      })),
    }));
    const all = await this.pool.query('SELECT key, title_ar, icon FROM vip_perks ORDER BY sort_order');
    return {
      levels, mine: await this.mine(uid),
      perkCatalog: all.rows.map((x) => ({ key: x.key as string, title: x.title_ar as string, icon: x.icon as string })),
    };
  }

  /** شراء لنفسك (toUid فارغ) أو إرسال العضوية هدية لمستخدم آخر. الدافع هو من تُخصم عملاته دائماً. */
  async buy(uid: string, level: number, key: string, toUid?: string): Promise<{ balance: number; expiresAt: string; replayed: boolean }> {
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
    if (!Number.isInteger(level) || level < 1 || level > 12) throw badRequest('invalid_level');
    const target = toUid && toUid !== uid ? toUid : uid;
    const lv = (await this.pool.query('SELECT price_coins, duration_days, active FROM vip_levels WHERE level = $1', [level])).rows[0];
    if (!lv) throw notFound('level_not_found');
    if (!lv.active || lv.price_coins === null) throw conflict('level_unavailable');
    const days = lv.duration_days as number;

    const out = await this.economy.spendCoins(uid, lv.price_coins as number, `vip:${uid}:${key}`, { kind: 'vip', level, to: target }, async (c, txId) => {
      await c.query('SELECT pg_advisory_xact_lock(hashtextextended($1,0))', [target]);
      const cur = (await c.query('SELECT level, expires_at FROM user_vip WHERE uid = $1 FOR UPDATE', [target])).rows[0];
      const active = cur && (cur.expires_at as Date).getTime() > Date.now();
      if (active && cur.level > level) throw conflict('higher_vip_active');
      const r = await c.query(
        `INSERT INTO user_vip(uid, level, expires_at, ledger_tx_id, gifted_by)
         VALUES ($1, $2, now() + make_interval(days => $3), $4, $5)
         ON CONFLICT (uid) DO UPDATE SET level = EXCLUDED.level, ledger_tx_id = EXCLUDED.ledger_tx_id, gifted_by = EXCLUDED.gifted_by,
           entry_mode = CASE WHEN user_vip.level=EXCLUDED.level AND user_vip.expires_at>now() THEN user_vip.entry_mode END,
           name_color = CASE WHEN user_vip.level=EXCLUDED.level AND user_vip.expires_at>now() THEN user_vip.name_color END,
           expires_at = CASE WHEN user_vip.level = EXCLUDED.level AND user_vip.expires_at > now()
                             THEN user_vip.expires_at + make_interval(days => $3)
                             ELSE now() + make_interval(days => $3) END
         RETURNING expires_at`,
        [target, level, days, txId, target === uid ? null : uid],
      );
      return (r.rows[0].expires_at as Date).toISOString();
    });
    const expiresAt = out.result ?? (await this.mine(target))?.expiresAt ?? '';
    return { balance: out.balance, expiresAt, replayed: out.replayed };
  }

  // ---- الإدارة ----
  async adminSetLevel(level: number, b: { priceCoins?: unknown; durationDays?: unknown; active?: unknown; carPath?: unknown; framePath?: unknown }): Promise<void> {
    if (!Number.isInteger(level) || level < 1 || level > 12) throw badRequest('invalid_level');
    const price = b.priceCoins === null ? null : b.priceCoins;
    if (price !== null && (!Number.isInteger(price) || (price as number) < 1)) throw badRequest('invalid_price');
    const days = b.durationDays ?? 30;
    if (!Number.isInteger(days) || (days as number) < 1 || (days as number) > 365) throw badRequest('invalid_duration');
    const active = b.active === true;
    if (active && price === null) throw badRequest('price_required');
    const car = typeof b.carPath === 'string' && b.carPath.trim() ? b.carPath.trim() : null;
    if (car && !validMedia(car, true)) throw badRequest('invalid_path');
    const frame = typeof b.framePath === 'string' && b.framePath.trim() ? b.framePath.trim() : null;
    if (frame && !validMedia(frame, true)) throw badRequest('invalid_path');
    await this.pool.query('UPDATE vip_levels SET price_coins = $2, duration_days = $3, active = $4, car_path = $5, frame_path = $6 WHERE level = $1', [level, price, days, active, car, frame]);
  }

  async adminSetPerks(level: number, perks: unknown): Promise<void> {
    if (!Number.isInteger(level) || level < 1 || level > 12) throw badRequest('invalid_level');
    if (!Array.isArray(perks) || perks.length > 60) throw badRequest('invalid_perks');
    const items = perks.map((p) => {
      const o = (p ?? {}) as { key?: unknown; value?: unknown };
      if (typeof o.key !== 'string') throw badRequest('invalid_perks');
      if (o.value != null && typeof o.value !== 'string') throw badRequest('invalid_perks');
      let value = (o.value as string | null)?.trim() || null;
      if (skinKeys.has(o.key) || nameKeys.has(o.key)) {
        if (value && !validSkin(o.key,value)) throw badRequest('invalid_path');
      } else if (o.key === 'follow_bonus' || o.key === 'more_friends') {
        if (value && !/^(?:1\d\d|[2-9]\d\d|1000)%?$/.test(value)) throw badRequest('invalid_perks');
        value = (value ?? '150').replace(/%$/, '') + '%';
      } else if (value && value.length > 20) throw badRequest('invalid_perks');
      return { key: o.key, value };
    });
    if (new Set(items.map(i => i.key)).size !== items.length) throw badRequest('invalid_perks');
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await c.query('SELECT level FROM vip_levels WHERE level=$1 FOR UPDATE', [level]);
      await c.query('DELETE FROM vip_level_perks WHERE level = $1', [level]);
      for (const it of items) {
        const ok = await c.query('SELECT 1 FROM vip_perks WHERE key = $1', [it.key]);
        if (!ok.rowCount) throw badRequest('unknown_perk');
        await c.query('INSERT INTO vip_level_perks(level, perk_key, value) VALUES ($1,$2,$3)', [level, it.key, it.value]);
      }
      await c.query(`UPDATE user_vip SET entry_mode=NULL WHERE level=$1 AND entry_mode IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM vip_level_perks WHERE level=$1
          AND perk_key=CASE user_vip.entry_mode WHEN 'mystery' THEN 'elite_stealth' ELSE 'invisible' END)`, [level]);
      await c.query('COMMIT');
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  }
}
