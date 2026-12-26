import { recordGiftNotice } from '../rooms/notices.js';
import { creditDiamondsForGift } from './diamonds.js';
import pg from 'pg';
import { badRequest, conflict, forbidden, notFound, paymentRequired } from '../errors.js';

export interface Gift {
  id: string;
  nameAr: string;
  nameEn: string;
  priceCoins: number;
  minVip?: number | null;
  tier: 'small' | 'medium' | 'large';
}

export interface SendGiftResult {
  ok: true;
  giftMessageId: number;
  balance: number;
  replayed: boolean;
}

export interface LevelInfo {
  points: number;
  level: number;
  /** نقاط المستوى التالي، أو null عند أعلى مستوى */
  nextAt: number | null;
}

export interface Levels {
  wealth: LevelInfo; // مجموع ما أرسله المستخدم من هدايا
  charm: LevelInfo; // مجموع ما استلمه من هدايا
}

const MAX_GRANT = 1_000_000;

/**
 * العملات والهدايا فوق الدفتر المحاسبي. الرصيد = مجموع دائن محفظة المستخدم − مجموع مدينها،
 * ولا يُخزَّن في أي عمود قابل للتعديل. كل حركة معاملة متوازنة بمفتاح idempotency.
 */
export class EconomyService {
  /** يُضبط من التطبيق: معلومات VIP الفعّال للمستخدم. */
  vipInfo: (uid: string) => Promise<{ level: number; perks: string[] } | null> = async () => null;

  constructor(private readonly pool: pg.Pool) {}

  private async tx<T>(fn: (c: pg.PoolClient) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      const r = await fn(c);
      await c.query('COMMIT');
      return r;
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  }

  /** ينشئ محفظة المستخدم إن لزم ويقفل صفها: يسلسل كل الحركات على نفس المحفظة فلا سحب مزدوج. */
  private async lockWallet(c: pg.PoolClient, uid: string): Promise<number> {
    await c.query(
      `INSERT INTO ledger_accounts(code, name, kind, currency) VALUES ($1, $2, 'wallet_points', 'COIN')
       ON CONFLICT (code) DO NOTHING`,
      [`wallet:${uid}`, `Wallet ${uid}`],
    );
    const r = await c.query('SELECT id FROM ledger_accounts WHERE code = $1 FOR UPDATE', [`wallet:${uid}`]);
    return Number(r.rows[0].id);
  }

  private async platformAccount(c: pg.PoolClient, code: string): Promise<number> {
    const r = await c.query('SELECT id FROM ledger_accounts WHERE code = $1', [code]);
    if (!r.rows[0]) throw new Error(`missing ledger account ${code}`);
    return Number(r.rows[0].id);
  }

  private async balanceOf(q: pg.Pool | pg.PoolClient, accountId: number): Promise<number> {
    const r = await q.query(
      `SELECT COALESCE(SUM(amount) FILTER (WHERE direction = 'credit'), 0)
            - COALESCE(SUM(amount) FILTER (WHERE direction = 'debit'), 0) AS bal
         FROM ledger_entries WHERE account_id = $1`,
      [accountId],
    );
    return Number(r.rows[0].bal);
  }

  async getBalance(uid: string): Promise<number> {
    const r = await this.pool.query('SELECT id FROM ledger_accounts WHERE code = $1', [`wallet:${uid}`]);
    return r.rows[0] ? this.balanceOf(this.pool, Number(r.rows[0].id)) : 0;
  }

  /** المستويات من سجل الهدايا الفعلي والعتبات في الجدول. من لم يرسل أو يستقبل شيئاً مستواه 1 بنقاط 0. */
  async getLevels(uid: string): Promise<Levels> {
    const pts = await this.pool.query(
      `SELECT COALESCE(SUM(price_coins) FILTER (WHERE sender_uid = $1), 0)    AS wealth,
              COALESCE(SUM(price_coins) FILTER (WHERE recipient_uid = $1), 0) AS charm
         FROM room_gifts WHERE sender_uid = $1 OR recipient_uid = $1`,
      [uid],
    );
    const points = { wealth: Number(pts.rows[0].wealth), charm: Number(pts.rows[0].charm) };
    const info = async (kind: 'wealth' | 'charm'): Promise<LevelInfo> => {
      const r = await this.pool.query(
        `SELECT COALESCE(MAX(level) FILTER (WHERE min_points <= $2), 1) AS level,
                MIN(min_points) FILTER (WHERE min_points > $2)          AS next_at
           FROM level_thresholds WHERE kind = $1`,
        [kind, points[kind]],
      );
      const row = r.rows[0];
      return { points: points[kind], level: Number(row.level), nextAt: row.next_at == null ? null : Number(row.next_at) };
    };
    return { wealth: await info('wealth'), charm: await info('charm') };
  }

  /** لوحة الصدارة من سجل الهدايا الفعلي: الثروة = ما أرسله، الجاذبية = ما استلمه. */
  async leaderboard(kind: 'wealth' | 'charm', limit = 20): Promise<{ uid: string; points: number; level: number }[]> {
    const col = kind === 'wealth' ? 'sender_uid' : 'recipient_uid';
    const r = await this.pool.query(
      `SELECT t.uid, t.points,
              COALESCE((SELECT MAX(level) FROM level_thresholds WHERE kind = $1 AND min_points <= t.points), 1) AS level
         FROM (SELECT ${col} AS uid, SUM(price_coins)::bigint AS points FROM room_gifts GROUP BY ${col}
               ORDER BY SUM(price_coins) DESC, ${col} LIMIT $2) t
        ORDER BY t.points DESC, t.uid`,
      [kind, limit],
    );
    return r.rows.map((x) => ({ uid: x.uid as string, points: Number(x.points), level: Number(x.level) }));
  }

  async listGifts(): Promise<Gift[]> {
    const r = await this.pool.query(
      `SELECT id, name_ar, name_en, price_coins, tier, min_vip FROM gifts WHERE active AND section_id IN (SELECT id FROM gift_sections WHERE active) ORDER BY sort_order, price_coins`,
    );
    return r.rows.map((x) => ({
      id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins, tier: x.tier, minVip: x.min_vip ?? null,
    }));
  }

  /** منحة ترويجية يصدرها مشرف النظام. تُسجَّل في الدفتر: مدين حساب الترويج، دائن محفظة المستخدم. */
  async grant(adminUid: string, uid: string, amount: number, reason: string, key: string, transaction?: pg.PoolClient): Promise<{ balance: number; replayed: boolean }> {
    if (!Number.isInteger(amount) || amount < 1 || amount > MAX_GRANT) throw badRequest('invalid_amount');
    const why = reason.trim();
    if (why.length < 3 || why.length > 200) throw badRequest('invalid_reason');
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');

    const apply = async (c: pg.PoolClient) => {
      const wallet = await this.lockWallet(c, uid);
      const idem = `grant:${key}`;
      const existing = await c.query('SELECT id FROM ledger_transactions WHERE idempotency_key = $1', [idem]);
      if (existing.rows[0]) return { balance: await this.balanceOf(c, wallet), replayed: true };

      const promo = await this.platformAccount(c, 'platform:promo');
      const t = await c.query(
        `INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'promo_grant',$2) RETURNING id`,
        [idem, JSON.stringify({ by: adminUid, to: uid, reason: why })],
      );
      const id = t.rows[0].id;
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [id, promo, amount]);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [id, wallet, amount]);
      return { balance: await this.balanceOf(c, wallet), replayed: false };
    };
    return transaction ? apply(transaction) : this.tx(apply);
  }

  async sendGift(uid: string, roomId: string, giftId: string, recipientUid: string, key: string): Promise<SendGiftResult> {
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
    if (uid === recipientUid) throw badRequest('cannot_gift_self');

    return this.tx(async (c) => {
      const wallet = await this.lockWallet(c, uid);
      const idem = `gift:${uid}:${key}`;

      // إعادة الطلب بنفس المفتاح: نفس النتيجة دون خصم ثانٍ
      const prior = await c.query(
        `SELECT m.id AS msg_id FROM ledger_transactions t
           JOIN room_gifts g ON g.ledger_tx_id = t.id
           JOIN room_messages m ON m.room_id = g.room_id AND m.kind = 'gift' AND (m.meta->>'giftRowId')::bigint = g.id
          WHERE t.idempotency_key = $1`,
        [idem],
      );
      if (prior.rows[0]) {
        return { ok: true as const, giftMessageId: Number(prior.rows[0].msg_id), balance: await this.balanceOf(c, wallet), replayed: true };
      }

      const room = await c.query(`SELECT id FROM rooms WHERE id = $1 AND status = 'open'`, [roomId]);
      if (!room.rows[0]) throw notFound('room_not_found');
      if ((await c.query('SELECT 1 FROM room_bans WHERE room_id = $1 AND uid = $2', [roomId, uid])).rowCount) {
        throw forbidden('banned_from_room');
      }
      const isOwner = (await c.query(`SELECT 1 FROM room_roles WHERE room_id = $1 AND uid = $2 AND role = 'owner'`, [roomId, uid])).rowCount;
      const hasAccess = isOwner || (await c.query('SELECT 1 FROM room_access WHERE room_id = $1 AND uid = $2', [roomId, uid])).rowCount;
      if (!hasAccess) throw forbidden('join_required');

      // المستلم يجب أن يكون على المنصة الآن
      if (!(await c.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, recipientUid])).rowCount) {
        throw conflict('recipient_not_on_stage');
      }

      const g = await c.query('SELECT id, name_ar, name_en, price_coins, min_vip FROM gifts WHERE id = $1 AND active AND section_id IN (SELECT id FROM gift_sections WHERE active)', [giftId]);
      if (!g.rows[0]) throw notFound('gift_not_found');
      if (g.rows[0].min_vip) {
        const v = await this.vipInfo(uid);
        if (!v || v.level < Number(g.rows[0].min_vip) || !v.perks.includes('exclusive_gifts')) throw forbidden('vip_required');
      }
      const price = Number(g.rows[0].price_coins);

      const bal = await this.balanceOf(c, wallet);
      if (bal < price) throw paymentRequired('insufficient_funds');

      const sink = await this.platformAccount(c, 'platform:gift_value');
      const t = await c.query(
        `INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'gift_sent',$2) RETURNING id`,
        [idem, JSON.stringify({ roomId, from: uid, to: recipientUid, giftId, price })],
      );
      const txId = t.rows[0].id;
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [txId, wallet, price]);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [txId, sink, price]);

      await creditDiamondsForGift(c, recipientUid, price, idem);
      const rg = await c.query(
        `INSERT INTO room_gifts(room_id, sender_uid, recipient_uid, gift_id, price_coins, ledger_tx_id)
         VALUES ($1,$2,$3,$4,$5,$6) RETURNING id`,
        [roomId, uid, recipientUid, giftId, price, txId],
      );
      const meta = {
        giftRowId: Number(rg.rows[0].id), giftId, recipientUid, priceCoins: price,
        nameAr: g.rows[0].name_ar, nameEn: g.rows[0].name_en,
      };
      const msg = await c.query(
        `INSERT INTO room_messages(room_id, uid, body, kind, meta) VALUES ($1,$2,$3,'gift',$4) RETURNING id`,
        [roomId, uid, giftId, JSON.stringify(meta)],
      );
      await recordGiftNotice(c, {
        key: 'gift:' + String(txId), roomId, uid, recipientUid, giftId,
        giftName: g.rows[0].name_ar, amount: price,
      });
      return { ok: true as const, giftMessageId: Number(msg.rows[0].id), balance: bal - price, replayed: false };
    });
  }

  // ───────────── متجر الإطارات ─────────────

  async listFrames(uid: string): Promise<Array<{ id: string; nameAr: string; nameEn: string; priceCoins: number; owned: boolean; equipped: boolean }>> {
    const r = await this.pool.query(
      `SELECT f.id, f.name_ar, f.name_en, f.price_coins,
              (u.uid IS NOT NULL) AS owned, (e.frame_id IS NOT NULL) AS equipped
         FROM frames f
         LEFT JOIN user_frames u ON u.frame_id = f.id AND u.uid = $1
         LEFT JOIN user_equipped_frame e ON e.frame_id = f.id AND e.uid = $1
        WHERE f.active AND f.section_id IN
          (SELECT id FROM store_sections WHERE kind='avatar' AND (active OR u.uid IS NOT NULL))
        ORDER BY f.sort_order, f.price_coins`,
      [uid],
    );
    return r.rows.map((x) => ({
      id: x.id, nameAr: x.name_ar, nameEn: x.name_en, priceCoins: x.price_coins, owned: x.owned, equipped: x.equipped,
    }));
  }

  /** شراء إطار: خصم من المحفظة وقيد مزدوج إلى حساب مبيعات المتجر، بمفتاح idempotency. */
  async buyFrame(uid: string, frameId: string, key: string): Promise<{ ok: true; balance: number; replayed: boolean }> {
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
    return this.tx(async (c) => {
      const wallet = await this.lockWallet(c, uid);
      const idem = `frame:${uid}:${key}`;
      if ((await c.query('SELECT 1 FROM ledger_transactions WHERE idempotency_key = $1', [idem])).rowCount) {
        return { ok: true as const, balance: await this.balanceOf(c, wallet), replayed: true };
      }
      const f = await c.query("SELECT f.id, f.price_coins, f.min_vip FROM frames f JOIN store_sections s ON s.id=f.section_id WHERE f.id=$1 AND f.active AND s.active", [frameId]);
      if (!f.rows[0]) throw notFound('frame_not_found');
      if (f.rows[0].min_vip) {
        const v = await this.vipInfo(uid);
        if (!v || v.level < Number(f.rows[0].min_vip) || !v.perks.includes('premium_profile')) throw forbidden('vip_required');
      }
      if ((await c.query('SELECT 1 FROM user_frames WHERE uid = $1 AND frame_id = $2', [uid, frameId])).rowCount) {
        throw conflict('already_owned');
      }
      const price = Number(f.rows[0].price_coins);
      const bal = await this.balanceOf(c, wallet);
      if (bal < price) throw paymentRequired('insufficient_funds');
      const sink = await this.platformAccount(c, 'platform:store_sales');
      const t = await c.query(
        `INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'wallet_debit',$2) RETURNING id`,
        [idem, JSON.stringify({ kind: 'frame', uid, frameId, price })],
      );
      const txId = t.rows[0].id;
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [txId, wallet, price]);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [txId, sink, price]);
      await c.query('INSERT INTO user_frames(uid, frame_id, ledger_tx_id) VALUES ($1,$2,$3)', [uid, frameId, txId]);
      return { ok: true as const, balance: bal - price, replayed: false };
    });
  }

  /** خصم عملات من محفظة المستخدم إلى حساب مبيعات المتجر، ثم تنفيذ `after` داخل نفس المعاملة (ذرّياً). */
  async spendCoins<T>(
    uid: string, price: number, idem: string, meta: Record<string, unknown>,
    after: (c: pg.PoolClient, txId: number) => Promise<T>,
  ): Promise<{ replayed: boolean; balance: number; result: T | null }> {
    return this.tx(async (c) => {
      const wallet = await this.lockWallet(c, uid);
      if ((await c.query('SELECT 1 FROM ledger_transactions WHERE idempotency_key = $1', [idem])).rowCount) {
        return { replayed: true, balance: await this.balanceOf(c, wallet), result: null };
      }
      const bal = await this.balanceOf(c, wallet);
      if (bal < price) throw paymentRequired('insufficient_funds');
      const sink = await this.platformAccount(c, 'platform:store_sales');
      const t = await c.query(
        `INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'wallet_debit',$2) RETURNING id`,
        [idem, JSON.stringify({ ...meta, uid, price })],
      );
      const txId = Number(t.rows[0].id);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [txId, wallet, price]);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [txId, sink, price]);
      const result = await after(c, txId);
      return { replayed: false, balance: bal - price, result };
    });
  }

  /** تفعيل إطار مملوك، أو إزالة الإطار بتمرير null. */
  async equipFrame(uid: string, frameId: string | null): Promise<void> {
    if (frameId === null) {
      await this.pool.query('DELETE FROM user_equipped_frame WHERE uid = $1', [uid]);
      return;
    }
    if (!(await this.pool.query(
      `SELECT 1 FROM user_frames u JOIN frames f ON f.id=u.frame_id
       JOIN store_sections s ON s.id=f.section_id
       WHERE u.uid=$1 AND f.id=$2 AND s.kind='avatar'`, [uid, frameId])).rowCount) {
      throw forbidden('frame_not_owned');
    }
    await this.pool.query(
      `INSERT INTO user_equipped_frame(uid, frame_id) VALUES ($1,$2)
       ON CONFLICT (uid) DO UPDATE SET frame_id = EXCLUDED.frame_id`,
      [uid, frameId],
    );
  }

  async frameOf(uid: string): Promise<string | null> {
    const r = await this.pool.query('SELECT frame_id FROM user_equipped_frame WHERE uid = $1', [uid]);
    return (r.rows[0]?.frame_id as string | undefined) ?? null;
  }
}
