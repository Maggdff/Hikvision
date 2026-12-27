import { recordWinNotice } from '../rooms/notices.js';
import { randomUUID, randomInt } from 'node:crypto';
import type pg from 'pg';
import { badRequest, conflict } from '../errors.js';
import { CHIPS, ITEMS, MAX_ROUND_BET } from './cat.js';

export const CYCLE_MS = 30_000;
export const BET_MS = 22_000;
export type CatRequest = { roundId: number; requestId: string };

export function parseCatRequest(roundId: unknown, requestId: unknown): CatRequest | undefined {
  if (roundId === undefined && requestId === undefined) return;
  if (typeof roundId !== 'number' || !Number.isSafeInteger(roundId) || roundId < 0 ||
      typeof requestId !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(requestId)) {
    throw badRequest('invalid_request');
  }
  return { roundId, requestId };
}

const TOTAL_W = ITEMS.reduce((a, b) => a + b.w, 0);
/** رهان المجموعة: السلطة = الخضار (طماطم، فلفل، جزر، ذرة)، البيتزا = اللحوم (دجاجة، بقرة، سمكة، جمبري)؛ المبلغ يوضع على كل طبق. */
export const GROUPS: Record<string, number[]> = { veg: [1, 3, 5, 7], meat: [0, 2, 4, 6] };

/**
 * طاولة القط الجشع العالمية: جولة كل 30 ثانية (22 للرهان ثم 8 لإظهار النتيجة) يشترك فيها كل المستخدمين.
 * الرهان يُخصم فوراً من المحفظة إلى حساب اللعبة (ضمان)، والربح يُضاف عند السحب. كل حركة بالدفتر.
 * السحب والتسوية كسولان: أي طلب بعد إغلاق الجولة يسحبها ويسوّيها (قفل استشاري عام يسلسل العمليات).
 */
export class CatTableService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly rng: () => number = () => randomInt(0x100000000) / 0x100000000,
    private readonly clock: (() => number) | null = null, // للاختبار فقط
  ) {}

  private draw(): number {
    let x = this.rng() * TOTAL_W;
    for (let i = 0; i < ITEMS.length; i++) {
      x -= ITEMS[i]!.w;
      if (x < 0) return i;
    }
    return ITEMS.length - 1;
  }

  private async tx<T>(fn: (c: pg.PoolClient, nowMs: number) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await c.query('SELECT pg_advisory_xact_lock(70011)');
      const nowMs = this.clock ? this.clock() : Number((await c.query('SELECT (EXTRACT(EPOCH FROM clock_timestamp()) * 1000)::bigint AS t')).rows[0].t);
      const r = await fn(c, nowMs);
      await c.query('COMMIT');
      return r;
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  }

  private async wallet(c: pg.PoolClient, uid: string): Promise<number> {
    await c.query(`INSERT INTO ledger_accounts(code, name, kind, currency) VALUES ($1,$2,'wallet_points','COIN') ON CONFLICT (code) DO NOTHING`, [`wallet:${uid}`, `Wallet ${uid}`]);
    return Number((await c.query('SELECT id FROM ledger_accounts WHERE code = $1 FOR UPDATE', [`wallet:${uid}`])).rows[0].id);
  }
  private async houseId(c: pg.PoolClient): Promise<number> {
    return Number((await c.query(`SELECT id FROM ledger_accounts WHERE code = 'platform:games'`)).rows[0].id);
  }
  private async balance(c: pg.PoolClient, id: number): Promise<number> {
    const r = await c.query(
      `SELECT COALESCE(SUM(amount) FILTER (WHERE direction='credit'),0) - COALESCE(SUM(amount) FILTER (WHERE direction='debit'),0) AS b FROM ledger_entries WHERE account_id = $1`, [id]);
    return Number(r.rows[0].b);
  }
  private async move(c: pg.PoolClient, key: string, from: number, to: number, amount: number, meta: object) {
    const t = await c.query(`INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'game_round',$2) RETURNING id`, [key, JSON.stringify(meta)]);
    await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [t.rows[0].id, from, amount]);
    await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [t.rows[0].id, to, amount]);
  }

  /** يسحب كل جولة أُغلقت (ولها رهانات أو هي الجولة الحالية/السابقة) ثم يسوّي ما لم يُسوَّ. */
  private async closeAndSettle(c: pg.PoolClient, nowMs: number): Promise<void> {
    const cur = Math.floor(nowMs / CYCLE_MS);
    const closedCur = nowMs % CYCLE_MS >= BET_MS;
    const lastClosed = closedCur ? cur : cur - 1;
    const need = await c.query(
      `SELECT DISTINCT b.round_id FROM cat_bets b LEFT JOIN cat_rounds r ON r.round_id = b.round_id
        WHERE r.round_id IS NULL AND b.round_id <= $1`, [lastClosed]);
    const ids = new Set<number>(need.rows.map((x) => Number(x.round_id)));
    ids.add(lastClosed); // الجولة المغلقة الأحدث تظهر نتيجتها للجميع حتى بلا رهانات
    for (const id of ids) {
      await c.query('INSERT INTO cat_rounds(round_id, item) VALUES ($1,$2) ON CONFLICT DO NOTHING', [id, this.draw()]);
    }
    const open = await c.query('SELECT round_id, item FROM cat_rounds WHERE NOT settled ORDER BY round_id FOR UPDATE');
    if (!open.rows.length) return;
    const house = await this.houseId(c);
    for (const r of open.rows) {
      const rid = Number(r.round_id), item = Number(r.item);
      const wins = await c.query(
        `SELECT uid, SUM(amount) AS stake, SUM(amount) FILTER (WHERE item=$2) AS amount
         FROM cat_bets WHERE round_id=$1 GROUP BY uid HAVING bool_or(item=$2) ORDER BY uid`, [rid, item]);
      for (const w of wins.rows) {
        const payout = Number(w.amount) * ITEMS[item]!.m;
        const wid = await this.wallet(c, w.uid as string);
        await this.move(c, `cat:${rid}:${w.uid}:payout`, house, wid, payout, { kind: 'cat', round: rid, uid: w.uid, item, payout });
        const net = payout - Number(w.stake);
        if (net > 0 && nowMs - (rid * CYCLE_MS + BET_MS) < 120_000) {
          await recordWinNotice(c, {key: `cat:${rid}:${w.uid}`, uid: w.uid, roomId: null, amount: net});
        }
      }
      await c.query('UPDATE cat_rounds SET settled = true WHERE round_id = $1', [rid]);
    }
  }

  async state(uid: string) {
    return this.tx(async (c, nowMs) => {
      await this.closeAndSettle(c, nowMs);
      return this.view(c, uid, nowMs);
    });
  }

  private async view(c: pg.PoolClient, uid: string, nowMs: number) {
    const cur = Math.floor(nowMs / CYCLE_MS);
    const off = nowMs % CYCLE_MS;
    const betting = off < BET_MS;
    const mine = await c.query('SELECT item, amount FROM cat_bets WHERE round_id = $1 AND uid = $2', [cur, uid]);
    const myBets = ITEMS.map(() => 0);
    for (const b of mine.rows) myBets[Number(b.item)] = Number(b.amount);
    const hist = await c.query('SELECT round_id, item FROM cat_rounds ORDER BY round_id DESC LIMIT 10');
    const history = hist.rows.map((x) => Number(x.item)).reverse();
    const lastRow = hist.rows[0];
    // نتائج جولاتي الأخيرة (20)
    const mylog = await c.query(
      `SELECT b.round_id, b.item, b.amount, r.item AS won
         FROM cat_bets b JOIN cat_rounds r ON r.round_id = b.round_id
        WHERE b.uid = $1 AND b.round_id IN (
              SELECT bb.round_id FROM cat_bets bb JOIN cat_rounds rr ON rr.round_id = bb.round_id
               WHERE bb.uid = $1 GROUP BY bb.round_id ORDER BY bb.round_id DESC LIMIT 20)
        ORDER BY b.round_id`, [uid]);
    const perRound = new Map<number, { stake: number; payout: number; item: number }>();
    for (const x of mylog.rows) {
      const k = Number(x.round_id);
      const e = perRound.get(k) ?? { stake: 0, payout: 0, item: Number(x.won) };
      e.stake += Number(x.amount);
      if (Number(x.item) === Number(x.won)) e.payout += Number(x.amount) * ITEMS[Number(x.won)]!.m;
      perRound.set(k, e);
    }
    const log = [...perRound.entries()].map(([round, e]) => ({ round, item: e.item, delta: e.payout - e.stake }));
    const lastId = lastRow ? Number(lastRow.round_id) : null;
    const lastMine = lastId !== null ? perRound.get(lastId) : undefined;
    const players = await c.query('SELECT count(DISTINCT uid)::int AS n FROM cat_bets WHERE round_id = $1', [cur]);
    // الطبق الأكثر رهاناً في الجولة الحالية (علامة Hot) أثناء الرهان فقط
    let hot: number | null = null;
    if (betting) {
      const h = await c.query('SELECT item FROM cat_bets WHERE round_id = $1 GROUP BY item HAVING SUM(amount) > 0 ORDER BY SUM(amount) DESC, item LIMIT 1', [cur]);
      if (h.rows[0]) hot = Number(h.rows[0].item);
    }
    // أكبر 3 فائزين في آخر جولة مسوّاة
    let winners: { uid: string; payout: number }[] = [];
    if (lastRow) {
      const w = await c.query(
        'SELECT uid, amount FROM cat_bets WHERE round_id = $1 AND item = $2 ORDER BY amount DESC, uid LIMIT 3', [Number(lastRow.round_id), Number(lastRow.item)]);
      winners = w.rows.map((x) => ({ uid: x.uid as string, payout: Number(x.amount) * ITEMS[Number(lastRow.item)]!.m }));
    }
    const wid = await this.wallet(c, uid);
    return {
      roundId: cur,
      phase: betting ? 'betting' : 'result',
      msLeft: betting ? BET_MS - off : CYCLE_MS - off,
      serverTimeMs: nowMs,
      items: ITEMS.map((x) => ({ n: x.n, m: x.m })),
      chips: CHIPS,
      maxBet: MAX_ROUND_BET,
      myBets,
      history,
      last: lastRow ? { seq: lastId, item: Number(lastRow.item), delta: lastMine ? lastMine.payout - lastMine.stake : 0 } : null,
      log,
      balance: await this.balance(c, wid),
      bettors: players.rows[0].n,
      hot,
      winners,
    };
  }

  private async acceptBet(
    client: pg.PoolClient, uid: string, nowMs: number, selection: number | string,
    amount: number, request?: CatRequest,
  ) {
    const round = Math.floor(nowMs / CYCLE_MS);
    const key = request ? JSON.stringify(['cat-bet', uid, request.requestId]) : `cat:${round}:${uid}:bet:${randomUUID()}`;
    if (request) {
      const result = await client.query(
        'SELECT metadata FROM ledger_transactions WHERE idempotency_key=$1', [key]);
      if (result.rows.length) {
        const metadata = result.rows[0].metadata;
        if (metadata.round !== request.roundId || metadata.selection !== selection || metadata.chip !== amount) {
          throw conflict('request_id_mismatch');
        }
        return { round, key, replay: true };
      }
      if (request.roundId !== round) throw conflict('stale_round');
    }
    if (nowMs % CYCLE_MS >= BET_MS) throw conflict('betting_closed');
    return { round, key, replay: false };
  }

  async bet(uid: string, item: unknown, amount: unknown, request?: CatRequest) {
    const i = Number(item), amt = Number(amount);
    if (!Number.isInteger(i) || i < 0 || i >= ITEMS.length || !CHIPS.includes(amt)) throw badRequest('invalid_action');
    return this.tx(async (c, nowMs) => {
      await this.closeAndSettle(c, nowMs);
      const { round: cur, key, replay } = await this.acceptBet(c, uid, nowMs, i, amt, request);
      if (replay) return this.view(c, uid, nowMs);
      const wid = await this.wallet(c, uid);
      const sum = Number((await c.query('SELECT COALESCE(SUM(amount),0) AS s FROM cat_bets WHERE round_id = $1 AND uid = $2', [cur, uid])).rows[0].s);
      if (sum + amt > MAX_ROUND_BET) throw conflict('bet_limit');
      if ((await this.balance(c, wid)) < amt) throw conflict('insufficient_funds');
      await this.move(c, key, wid, await this.houseId(c), amt, { kind: 'cat', round: cur, uid, item: i, stake: amt, selection: i, chip: amt });
      await c.query(
        `INSERT INTO cat_bets(round_id, uid, item, amount) VALUES ($1,$2,$3,$4)
         ON CONFLICT (round_id, uid, item) DO UPDATE SET amount = cat_bets.amount + EXCLUDED.amount`, [cur, uid, i, amt]);
      return this.view(c, uid, nowMs);
    });
  }

  /** رهان مجموعة (السلطة/البيتزا): نفس المبلغ على كل أطباق المجموعة بعملية واحدة ذرّية. */
  async betGroup(uid: string, group: unknown, amount: unknown, request?: CatRequest) {
    const items = typeof group === 'string' && Object.hasOwn(GROUPS, group) ? GROUPS[group] : undefined;
    const amt = Number(amount);
    if (!items || !CHIPS.includes(amt)) throw badRequest('invalid_action');
    return this.tx(async (c, nowMs) => {
      await this.closeAndSettle(c, nowMs);
      const { round: cur, key, replay } = await this.acceptBet(c, uid, nowMs, group as string, amt, request);
      if (replay) return this.view(c, uid, nowMs);
      const wid = await this.wallet(c, uid);
      const total = amt * items.length;
      const sum = Number((await c.query('SELECT COALESCE(SUM(amount),0) AS s FROM cat_bets WHERE round_id = $1 AND uid = $2', [cur, uid])).rows[0].s);
      if (sum + total > MAX_ROUND_BET) throw conflict('bet_limit');
      if ((await this.balance(c, wid)) < total) throw conflict('insufficient_funds');
      await this.move(c, key, wid, await this.houseId(c), total, { kind: 'cat', round: cur, uid, group, stake: total, selection: group, chip: amt });
      for (const i of items) {
        await c.query(
          `INSERT INTO cat_bets(round_id, uid, item, amount) VALUES ($1,$2,$3,$4)
           ON CONFLICT (round_id, uid, item) DO UPDATE SET amount = cat_bets.amount + EXCLUDED.amount`, [cur, uid, i, amt]);
      }
      return this.view(c, uid, nowMs);
    });
  }

  async clear(uid: string, request?: CatRequest) {
    return this.tx(async (c, nowMs) => {
      await this.closeAndSettle(c, nowMs);
      if (nowMs % CYCLE_MS >= BET_MS) throw conflict('betting_closed');
      const cur = Math.floor(nowMs / CYCLE_MS);
      if (request) {
        if (request.roundId !== cur) throw conflict('stale_round');
        const result = await c.query(`INSERT INTO cat_clear_requests(uid,request_id,round_id)
          VALUES($1,$2,$3) ON CONFLICT DO NOTHING RETURNING round_id`, [uid, request.requestId, cur]);
        if (!result.rowCount) {
          const previous = (await c.query('SELECT round_id FROM cat_clear_requests WHERE uid=$1 AND request_id=$2',
            [uid, request.requestId])).rows[0];
          if (Number(previous.round_id) !== cur) throw conflict('request_id_mismatch');
          return this.view(c, uid, nowMs);
        }
      }
      const wid = await this.wallet(c, uid);
      const sum = Number((await c.query('SELECT COALESCE(SUM(amount),0) AS s FROM cat_bets WHERE round_id = $1 AND uid = $2', [cur, uid])).rows[0].s);
      if (sum > 0) {
        await this.move(c, `cat:${cur}:${uid}:refund:${randomUUID()}`, await this.houseId(c), wid, sum, { kind: 'cat', round: cur, uid, refund: sum });
        await c.query('DELETE FROM cat_bets WHERE round_id = $1 AND uid = $2', [cur, uid]);
      }
      return this.view(c, uid, nowMs);
    });
  }
}
