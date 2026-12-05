import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { EconomyService } from '../economy/service.js';

export interface VipPerk { key: string; title: string; icon: string; value: string | null }
export interface VipLevel { level: number; priceCoins: number | null; durationDays: number; active: boolean; perks: VipPerk[] }
export interface VipMine { level: number; expiresAt: string }

/** عضوية VIP: الشراء يمرّ بدفتر الأستاذ ذرّياً مع منح العضوية. لا بيانات ثابتة في الكود. */
export class VipService {
  constructor(private readonly pool: pg.Pool, private readonly economy: EconomyService) {}

  async mine(uid: string): Promise<VipMine | null> {
    const r = await this.pool.query('SELECT level, expires_at FROM user_vip WHERE uid = $1 AND expires_at > now()', [uid]);
    return r.rows[0] ? { level: r.rows[0].level, expiresAt: (r.rows[0].expires_at as Date).toISOString() } : null;
  }

  /** مستوى VIP الفعّال وامتيازاته، أو null. */
  async info(uid: string): Promise<{ level: number; perks: string[]; nameColor: string | null } | null> {
    const r = await this.pool.query(
      `SELECT u.level, u.name_color, COALESCE(array_agg(lp.perk_key) FILTER (WHERE lp.perk_key IS NOT NULL), '{}') AS perks
         FROM user_vip u LEFT JOIN vip_level_perks lp ON lp.level = u.level
        WHERE u.uid = $1 AND u.expires_at > now() GROUP BY u.level, u.name_color`,
      [uid],
    );
    return r.rows[0] ? { level: r.rows[0].level, perks: r.rows[0].perks as string[], nameColor: r.rows[0].name_color } : null;
  }

  async hasPerk(uid: string, key: string): Promise<boolean> {
    return !!(await this.info(uid))?.perks.includes(key);
  }

  /** أنماط العرض العلنية لعدة مستخدمين (للأسماء الملونة والأيقونة والإخفاء). VIP فعّال فقط. */
  async styles(uids: string[]): Promise<Record<string, { level: number; perks: string[]; nameColor: string | null }>> {
    const out: Record<string, { level: number; perks: string[]; nameColor: string | null }> = {};
    for (const u of uids.slice(0, 60)) {
      const i = await this.info(u);
      if (i) out[u] = i;
    }
    return out;
  }

  async setNameColor(uid: string, color: string | null): Promise<void> {
    const i = await this.info(uid);
    if (!i || !(i.perks.includes('colored_name') || i.perks.includes('colored_nick') || i.perks.includes('color_id'))) throw forbidden('vip_required');
    if (color !== null && !/^#[0-9A-Fa-f]{6}$/.test(color)) throw badRequest('invalid_color');
    await this.pool.query('UPDATE user_vip SET name_color = $2 WHERE uid = $1', [uid, color]);
  }

  async catalog(uid: string): Promise<{ levels: VipLevel[]; mine: VipMine | null; perkCatalog: { key: string; title: string; icon: string }[] }> {
    const lv = await this.pool.query('SELECT level, price_coins, duration_days, active FROM vip_levels ORDER BY level');
    const pk = await this.pool.query(
      `SELECT lp.level, p.key, p.title_ar, p.icon, lp.value FROM vip_level_perks lp
         JOIN vip_perks p ON p.key = lp.perk_key ORDER BY p.sort_order`,
    );
    const levels: VipLevel[] = lv.rows.map((x) => ({
      level: x.level, priceCoins: x.price_coins, durationDays: x.duration_days, active: x.active,
      perks: pk.rows.filter((p) => p.level === x.level).map((p) => ({
        key: p.key, icon: p.icon, value: p.value,
        title: (p.title_ar as string).replace('{v}', (p.value as string | null) ?? ''),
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
      const cur = (await c.query('SELECT level, expires_at FROM user_vip WHERE uid = $1 FOR UPDATE', [target])).rows[0];
      const active = cur && (cur.expires_at as Date).getTime() > Date.now();
      if (active && cur.level > level) throw conflict('higher_vip_active');
      const r = await c.query(
        `INSERT INTO user_vip(uid, level, expires_at, ledger_tx_id, gifted_by)
         VALUES ($1, $2, now() + make_interval(days => $3), $4, $5)
         ON CONFLICT (uid) DO UPDATE SET level = EXCLUDED.level, ledger_tx_id = EXCLUDED.ledger_tx_id, gifted_by = EXCLUDED.gifted_by,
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
  async adminSetLevel(level: number, b: { priceCoins?: unknown; durationDays?: unknown; active?: unknown }): Promise<void> {
    if (!Number.isInteger(level) || level < 1 || level > 12) throw badRequest('invalid_level');
    const price = b.priceCoins === null ? null : b.priceCoins;
    if (price !== null && (!Number.isInteger(price) || (price as number) < 1)) throw badRequest('invalid_price');
    const days = b.durationDays ?? 30;
    if (!Number.isInteger(days) || (days as number) < 1 || (days as number) > 365) throw badRequest('invalid_duration');
    const active = b.active === true;
    if (active && price === null) throw badRequest('price_required');
    await this.pool.query('UPDATE vip_levels SET price_coins = $2, duration_days = $3, active = $4 WHERE level = $1', [level, price, days, active]);
  }

  async adminSetPerks(level: number, perks: unknown): Promise<void> {
    if (!Number.isInteger(level) || level < 1 || level > 12) throw badRequest('invalid_level');
    if (!Array.isArray(perks) || perks.length > 60) throw badRequest('invalid_perks');
    const items = perks.map((p) => {
      const o = (p ?? {}) as { key?: unknown; value?: unknown };
      if (typeof o.key !== 'string') throw badRequest('invalid_perks');
      if (o.value !== undefined && o.value !== null && (typeof o.value !== 'string' || o.value.length > 20)) throw badRequest('invalid_perks');
      return { key: o.key, value: (o.value as string | null | undefined) ?? null };
    });
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await c.query('DELETE FROM vip_level_perks WHERE level = $1', [level]);
      for (const it of items) {
        const ok = await c.query('SELECT 1 FROM vip_perks WHERE key = $1', [it.key]);
        if (!ok.rowCount) throw badRequest('unknown_perk');
        await c.query('INSERT INTO vip_level_perks(level, perk_key, value) VALUES ($1,$2,$3)', [level, it.key, it.value]);
      }
      await c.query('COMMIT');
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  }
}
