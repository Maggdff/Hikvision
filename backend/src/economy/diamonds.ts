import { createSign } from 'node:crypto';
import type pg from 'pg';
import { badRequest, conflict, HttpError, notFound } from '../errors.js';

/** كل 1 عملة من قيمة الهدية المستلمة تمنح المستلم هذا العدد من الماس (قابل للضبط بمتغير بيئة). */
export const DIAMOND_EARN_RATE = Number(process.env.DIAMOND_EARN_RATE ?? 0.5);
/** عملات تُمنح مقابل كل ماسة عند السحب. */
export const COINS_PER_DIAMOND = Number(process.env.DIAMOND_TO_COIN ?? 1);

type Q = pg.Pool | pg.PoolClient;

async function account(c: pg.PoolClient, code: string, name: string, currency: string, lock = false): Promise<number> {
  await c.query(
    `INSERT INTO ledger_accounts(code, name, kind, currency) VALUES ($1,$2,'wallet_points',$3) ON CONFLICT (code) DO NOTHING`,
    [code, name, currency],
  );
  const r = await c.query(`SELECT id FROM ledger_accounts WHERE code = $1 ${lock ? 'FOR UPDATE' : ''}`, [code]);
  return Number(r.rows[0].id);
}

async function platform(c: pg.PoolClient, code: string): Promise<number> {
  const r = await c.query('SELECT id FROM ledger_accounts WHERE code = $1', [code]);
  if (!r.rows[0]) throw new Error(`missing ledger account ${code}`);
  return Number(r.rows[0].id);
}

async function balance(q: Q, id: number): Promise<number> {
  const r = await q.query(
    `SELECT COALESCE(SUM(amount) FILTER (WHERE direction='credit'),0) - COALESCE(SUM(amount) FILTER (WHERE direction='debit'),0) AS bal
       FROM ledger_entries WHERE account_id = $1`,
    [id],
  );
  return Number(r.rows[0].bal);
}

async function move(c: pg.PoolClient, key: string, type: string, from: number, to: number, amount: number, meta: object): Promise<void> {
  const t = await c.query(`INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,$2,$3) RETURNING id`, [key, type, JSON.stringify(meta)]);
  const id = t.rows[0].id;
  await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [id, from, amount]);
  await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [id, to, amount]);
}

/** يُستدعى داخل معاملة الهدية: يمنح المستلم ماساً بنسبة من السعر (ضمن نفس المعاملة فلا يضيع ولا يتكرر). */
export async function creditDiamondsForGift(c: pg.PoolClient, recipientUid: string, priceCoins: number, giftTxKey: string): Promise<number> {
  const amount = Math.floor(priceCoins * DIAMOND_EARN_RATE);
  if (amount < 1) return 0;
  const to = await account(c, `diamond:${recipientUid}`, `Diamonds ${recipientUid}`, 'DIAMOND');
  const pool = await platform(c, 'platform:diamond_pool');
  await move(c, `dcr:${giftTxKey}`, 'diamond_credit', pool, to, amount, { to: recipientUid, priceCoins });
  return amount;
}

export interface PlayVerifier {
  /** يتحقق من رمز شراء منتج استهلاكي لدى Google Play. */
  verify(productId: string, token: string): Promise<{ ok: boolean; orderId?: string }>;
}

/** تحقق حقيقي عبر Google Play Developer API بحساب خدمة (JSON في GOOGLE_PLAY_SERVICE_ACCOUNT) واسم الحزمة في GOOGLE_PLAY_PACKAGE. */
export class GooglePlayVerifier implements PlayVerifier {
  private cached: { token: string; exp: number } | null = null;
  constructor(private readonly sa: { client_email: string; private_key: string }, private readonly pkg: string) {}

  static fromEnv(): GooglePlayVerifier | undefined {
    const raw = process.env.GOOGLE_PLAY_SERVICE_ACCOUNT;
    const pkg = process.env.GOOGLE_PLAY_PACKAGE;
    if (!raw || !pkg) return undefined;
    try {
      const sa = JSON.parse(raw) as { client_email: string; private_key: string };
      return new GooglePlayVerifier(sa, pkg);
    } catch {
      return undefined;
    }
  }

  private async accessToken(): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    if (this.cached && this.cached.exp > now + 60) return this.cached.token;
    const b64 = (o: object) => Buffer.from(JSON.stringify(o)).toString('base64url');
    const head = b64({ alg: 'RS256', typ: 'JWT' });
    const claim = b64({ iss: this.sa.client_email, scope: 'https://www.googleapis.com/auth/androidpublisher', aud: 'https://oauth2.googleapis.com/token', iat: now, exp: now + 3600 });
    const sig = createSign('RSA-SHA256').update(`${head}.${claim}`).sign(this.sa.private_key).toString('base64url');
    const r = await fetch('https://oauth2.googleapis.com/token', {
      method: 'POST',
      headers: { 'content-type': 'application/x-www-form-urlencoded' },
      body: new URLSearchParams({ grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer', assertion: `${head}.${claim}.${sig}` }),
    });
    if (!r.ok) throw new HttpError(502, 'billing_auth_failed');
    const j = (await r.json()) as { access_token: string; expires_in: number };
    this.cached = { token: j.access_token, exp: now + j.expires_in };
    return j.access_token;
  }

  async verify(productId: string, token: string): Promise<{ ok: boolean; orderId?: string }> {
    const at = await this.accessToken();
    const url = `https://androidpublisher.googleapis.com/androidpublisher/v3/applications/${encodeURIComponent(this.pkg)}/purchases/products/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}`;
    const r = await fetch(url, { headers: { authorization: `Bearer ${at}` } });
    if (r.status === 404 || r.status === 400) return { ok: false };
    if (!r.ok) throw new HttpError(502, 'billing_unavailable');
    const j = (await r.json()) as { purchaseState?: number; orderId?: string };
    return { ok: j.purchaseState === 0, orderId: j.orderId };
  }
}

export class DiamondService {
  constructor(private readonly pool: pg.Pool, private readonly play?: PlayVerifier) {}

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

  async balance(uid: string): Promise<number> {
    const r = await this.pool.query('SELECT id FROM ledger_accounts WHERE code = $1', [`diamond:${uid}`]);
    return r.rows[0] ? balance(this.pool, Number(r.rows[0].id)) : 0;
  }

  /** سحب الماس إلى عملات المحفظة. آمن للتكرار بنفس المفتاح، ولا يسمح بتجاوز الرصيد. */
  async withdraw(uid: string, amount: number, key: string): Promise<{ diamonds: number; coins: number; replayed: boolean }> {
    if (!Number.isInteger(amount) || amount < 1) throw badRequest('invalid_amount');
    if (!/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
    const coins = Math.floor(amount * COINS_PER_DIAMOND);
    if (coins < 1) throw badRequest('invalid_amount');
    return this.tx(async (c) => {
      const dia = await account(c, `diamond:${uid}`, `Diamonds ${uid}`, 'DIAMOND', true);
      const prior = await c.query('SELECT metadata FROM ledger_transactions WHERE idempotency_key = $1', [`dwd:${uid}:${key}`]);
      if (prior.rows[0]) return { diamonds: Number(prior.rows[0].metadata.diamonds), coins: Number(prior.rows[0].metadata.coins), replayed: true };
      if ((await balance(c, dia)) < amount) throw new HttpError(402, 'insufficient_diamonds');
      const wallet = await account(c, `wallet:${uid}`, `Wallet ${uid}`, 'COIN');
      const pool = await platform(c, 'platform:diamond_pool');
      const exch = await platform(c, 'platform:diamond_exchange');
      await move(c, `dwd:${uid}:${key}`, 'diamond_withdraw', dia, pool, amount, { uid, diamonds: amount, coins });
      await move(c, `dwc:${uid}:${key}`, 'diamond_withdraw', exch, wallet, coins, { uid, diamonds: amount, coins });
      return { diamonds: amount, coins, replayed: false };
    });
  }

  async packages(): Promise<{ id: string; productId: string; coins: number; usdCents: number; bonusPct: number }[]> {
    const r = await this.pool.query('SELECT id, product_id, coins, usd_cents, bonus_pct FROM recharge_packages WHERE active ORDER BY sort_order');
    return r.rows.map((x) => ({ id: x.id, productId: x.product_id, coins: x.coins, usdCents: x.usd_cents, bonusPct: x.bonus_pct }));
  }

  /** يتحقق من شراء Google Play ثم يضيف العملات مرة واحدة لكل رمز شراء. */
  async redeemGoogle(uid: string, productId: string, token: string): Promise<{ coins: number; replayed: boolean }> {
    if (!this.play) throw new HttpError(503, 'billing_not_configured');
    if (typeof productId !== 'string' || typeof token !== 'string' || token.length < 10 || token.length > 2000) throw badRequest('invalid_request');
    const replay = (purchase: { uid: string; product_id: string; coins: number }) => {
      if (purchase.uid !== uid || purchase.product_id !== productId) throw conflict('purchase_already_used');
      return { coins: Number(purchase.coins), replayed: true };
    };
    const seen = await this.pool.query('SELECT uid, product_id, coins FROM play_purchases WHERE token = $1', [token]);
    if (seen.rows[0]) return replay(seen.rows[0]);
    const pk = await this.pool.query('SELECT coins FROM recharge_packages WHERE product_id = $1 AND active', [productId]);
    if (!pk.rows[0]) throw notFound('package_not_found');
    const coins = Number(pk.rows[0].coins);
    const v = await this.play.verify(productId, token);
    if (!v.ok) throw new HttpError(402, 'purchase_not_valid');
    return this.tx(async (c) => {
      const ins = await c.query(
        'INSERT INTO play_purchases(token, uid, product_id, coins, order_id) VALUES ($1,$2,$3,$4,$5) ON CONFLICT (token) DO NOTHING RETURNING token',
        [token, uid, productId, coins, v.orderId ?? null],
      );
      if (!ins.rows[0]) {
        const existing = await c.query('SELECT uid, product_id, coins FROM play_purchases WHERE token = $1', [token]);
        return replay(existing.rows[0]);
      }
      const wallet = await account(c, `wallet:${uid}`, `Wallet ${uid}`, 'COIN');
      const sales = await platform(c, 'platform:play_sales');
      await move(c, `play:${token}`, 'points_purchase', sales, wallet, coins, { uid, productId, orderId: v.orderId ?? null });
      return { coins, replayed: false };
    });
  }
}
