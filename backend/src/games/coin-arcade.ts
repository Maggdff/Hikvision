import { randomInt } from 'node:crypto';
import type pg from 'pg';
import { badRequest, conflict, notFound } from '../errors.js';
import { ITEMS } from './cat.js';
import { BET_MS, CYCLE_MS, parseCatRequest } from './cat-table.js';

type Option = { id: string; label: string; multiplier: number; weight: number };
const asCat = (options: readonly (readonly [string, string])[]): Option[] =>
  options.map(([id, label], index) => ({
    id, label, multiplier: ITEMS[index]!.m, weight: ITEMS[index]!.w,
  }));

export const coinArcadeTables = {
  wheel: Array.from({ length: 10 }, (_, index) => ({
    id: String(index + 1), label: String(index + 1), multiplier: 10, weight: 1,
  })),
  'golden-dragon': asCat([
    ['ruby', 'الياقوت'], ['emerald', 'الزمرد'], ['pearl', 'اللؤلؤة'], ['crown', 'التاج'],
    ['chalice', 'الكأس'], ['ingots', 'السبائك'], ['egg', 'البيضة'], ['diamond', 'الألماس'],
  ]),
  'lucky-fruit': asCat([
    ['strawberry', 'الفراولة'], ['lemon', 'الليمون'], ['watermelon', 'البطيخ'], ['orange', 'البرتقال'],
    ['mango', 'المانجو'], ['cherry', 'الكرز'], ['apple', 'التفاح'], ['grapes', 'العنب'],
  ]),
  'royal-gem-wheel': asCat([
    ['ruby', 'الياقوت'], ['sapphire', 'الزفير'], ['emerald', 'الزمرد'], ['amethyst', 'الجمشت'],
    ['citrine', 'السترين'], ['opal', 'الأوبال'], ['aquamarine', 'الأكوامارين'], ['tourmaline', 'التورمالين'],
  ]),
};
export type CoinArcadeGame = keyof typeof coinArcadeTables;
const scale = 1_000_000n;
// The shared ledger stores NUMERIC(20,6). Reserve space for the entire payout.
const maxWholeLedgerAmount = 99_999_999_999_999n;
const balanceSQL = `SELECT (COALESCE(SUM(CASE direction WHEN 'credit'
    THEN amount ELSE -amount END),0)*1000000)::numeric(32,0)::text AS units
  FROM ledger_entries WHERE account_id=$1`;

export class CoinArcadeService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly clock?: () => number,
    private readonly draw = randomInt,
  ) {}

  private options(slug: string) {
    if (!Object.hasOwn(coinArcadeTables, slug)) throw notFound('game_not_found');
    return coinArcadeTables[slug as CoinArcadeGame];
  }

  private async transaction<T>(slug: string, run: (c: pg.PoolClient, now: number, options: Option[]) => Promise<T>) {
    const options = this.options(slug);
    const client = await this.pool.connect();
    try {
      await client.query('BEGIN');
      // Use the original Cat lock to avoid locking the same wallets in a different order.
      await client.query('SELECT pg_advisory_xact_lock(70011)');
      // Serialize money operations with other tables through the wallet rows.
      const now = await this.now(client);
      const value = await run(client, now, options);
      await client.query('COMMIT');
      return value;
    } catch (error) {
      await client.query('ROLLBACK');
      throw error;
    } finally {
      client.release();
    }
  }

  private async now(client: pg.PoolClient) {
    if (this.clock) return this.clock();
    return Number((await client.query(
      'SELECT floor(extract(epoch FROM clock_timestamp())*1000)::bigint AS now',
    )).rows[0].now);
  }

  private async wallet(client: pg.PoolClient, uid: string) {
    const code = 'wallet:' + uid;
    await client.query(`INSERT INTO ledger_accounts(code,name,kind,currency)
      VALUES ($1,$1,'wallet_points','COIN') ON CONFLICT(code) DO NOTHING`, [code]);
    return String((await client.query(
      'SELECT id FROM ledger_accounts WHERE code=$1 AND currency=\'COIN\' FOR UPDATE', [code],
    )).rows[0].id);
  }

  private async move(client: pg.PoolClient, key: string, from: string, to: string, amount: string, metadata: object) {
    const entry = (await client.query(`INSERT INTO ledger_transactions (idempotency_key,type,metadata)
      VALUES ($1,'game_round',$2) RETURNING id`, [key, metadata])).rows[0].id;
    await client.query(`INSERT INTO ledger_entries(transaction_id,account_id,direction,amount)
      VALUES ($1,$2,'debit',$4),($1,$3,'credit',$4)`, [entry, from, to, amount]);
  }

  private async house(client: pg.PoolClient) {
    return String((await client.query(
      "SELECT id FROM ledger_accounts WHERE code='platform:games' AND currency='COIN'",
    )).rows[0].id);
  }

  private async settle(client: pg.PoolClient, slug: string, now: number, options: Option[]) {
    const current = Math.floor(now / CYCLE_MS);
    const closed = now % CYCLE_MS >= BET_MS ? current : current - 1;
    const pending = await client.query(`SELECT DISTINCT b.round_id FROM coin_arcade_bets b
      LEFT JOIN coin_arcade_rounds r USING(game,round_id)
      WHERE b.game=$1 AND b.round_id <= $2 AND r.round_id IS NULL`, [slug, closed]);
    const rounds = [...new Set([...pending.rows.map(row => Number(row.round_id)), closed])].sort((a, b) => a - b);
    const house = await this.house(client);
    // Lock all affected wallets once and in the same order used by competing settlements.
    const players = await client.query(`SELECT DISTINCT uid FROM coin_arcade_bets
      WHERE game=$1 AND round_id=ANY($2::bigint[]) ORDER BY uid`, [slug, rounds]);
    const wallets = new Map<string, string>();
    for (const player of players.rows) wallets.set(player.uid, await this.wallet(client, player.uid));
    for (const round of rounds) {
      let index = this.draw(options.reduce((sum, option) => sum + option.weight, 0));
      const outcome = options.find(option => (index -= option.weight) < 0)!;
      const inserted = await client.query(`INSERT INTO coin_arcade_rounds(game,round_id,result)
        VALUES($1,$2,$3) ON CONFLICT DO NOTHING RETURNING result`, [slug, round, outcome.id]);
      if (!inserted.rowCount) continue;
      const winners = await client.query(`SELECT uid,sum(amount::numeric*multiplier)::text AS payout
        FROM coin_arcade_bets WHERE game=$1 AND round_id=$2 AND selection=$3 GROUP BY uid`,
        [slug, round, outcome.id]);
      for (const winner of winners.rows) {
        await this.move(client, JSON.stringify(['coin-arcade-payout', slug, round, winner.uid]),
          house, wallets.get(winner.uid)!, winner.payout, { game: slug, round, selection: outcome.id });
      }
    }
  }

  private async view(client: pg.PoolClient, slug: string, uid: string, now: number, options: Option[]) {
    const current = Math.floor(now / CYCLE_MS);
    const start = current * CYCLE_MS;
    const results = await client.query(`SELECT round_id,result FROM coin_arcade_rounds
      WHERE game=$1 ORDER BY round_id DESC LIMIT 10`, [slug]);
    const bets = await client.query(`SELECT selection,sum(amount)::text AS amount FROM coin_arcade_bets
      WHERE game=$1 AND round_id=$2 AND uid=$3 GROUP BY selection`, [slug, current, uid]);
    const balance = await client.query(`SELECT COALESCE(SUM(CASE direction WHEN 'credit'
      THEN amount ELSE -amount END),0)::text AS amount
      FROM ledger_entries WHERE account_id=(SELECT id FROM ledger_accounts WHERE code=$1)`, ['wallet:' + uid]);
    const personal = await client.query(`SELECT b.round_id,r.result,sum(b.amount)::text AS stake,
      coalesce(sum(b.amount::numeric*b.multiplier) FILTER(WHERE b.selection=r.result),0)::text AS payout
      FROM coin_arcade_bets b JOIN coin_arcade_rounds r USING(game,round_id)
      WHERE b.game=$1 AND b.uid=$2 GROUP BY b.round_id,r.result ORDER BY b.round_id DESC LIMIT 10`, [slug, uid]);
    return {
      slug, currency: 'COIN', serverTimeMs: now, options,
      round: { id: current, closesAt: start + BET_MS, endsAt: start + CYCLE_MS,
        outcome: Number(results.rows[0]?.round_id) === current
          ? results.rows[0].result : null },
      player: { balance: balance.rows[0].amount, bets: bets.rows, history: personal.rows },
      history: results.rows,
    };
  }

  state(slug: string, uid: string) {
    return this.transaction(slug, async (client, now, options) => {
      await this.settle(client, slug, now, options);
      return this.view(client, slug, uid, now, options);
    });
  }

  bet(slug: string, uid: string, body: { roundId?: unknown; selection?: unknown; amount?: unknown }, requestId: unknown) {
    const request = parseCatRequest(body.roundId, requestId);
    if (!request || typeof body.amount !== 'string' || !/^[1-9]\d{0,13}$/.test(body.amount)) {
      throw badRequest('invalid_bet');
    }
    const amount = BigInt(body.amount);
    return this.transaction(slug, async (client, now, options) => {
      const option = options.find(item => item.id === body.selection);
      if (!option) throw badRequest('invalid_bet');
      await this.settle(client, slug, now, options);
      const previous = (await client.query(`SELECT round_id,selection,amount FROM coin_arcade_bets
        WHERE game=$1 AND uid=$2 AND request_id=$3`, [slug, uid, request.requestId])).rows[0];
      if (previous) {
        if (Number(previous.round_id) !== request.roundId || previous.selection !== option.id ||
            String(previous.amount) !== amount.toString()) throw conflict('request_id_mismatch');
        return this.view(client, slug, uid, now, options);
      }
      if (request.roundId !== Math.floor(now / CYCLE_MS)) throw conflict('stale_round');
      if (now % CYCLE_MS >= BET_MS) throw conflict('betting_closed');
      const wallet = await this.wallet(client, uid);
      const balance = BigInt((await client.query(balanceSQL, [wallet])).rows[0].units);
      if (balance < amount * scale) throw conflict('insufficient_funds');
      const exposure = BigInt((await client.query(`SELECT coalesce(sum(amount::numeric*multiplier),0)::text AS payout
        FROM coin_arcade_bets WHERE game=$1 AND round_id=$2 AND uid=$3 AND selection=$4`,
        [slug, request.roundId, uid, option.id])).rows[0].payout);
      if (exposure + amount * BigInt(option.multiplier) > maxWholeLedgerAmount) {
        throw conflict('amount_out_of_range');
      }
      const acceptedAt = await this.now(client);
      if (request.roundId !== Math.floor(acceptedAt / CYCLE_MS)) throw conflict('stale_round');
      if (acceptedAt % CYCLE_MS >= BET_MS) throw conflict('betting_closed');
      await this.move(client, JSON.stringify(['coin-arcade-bet', slug, uid, request.requestId]),
        wallet, await this.house(client), amount.toString(), { game: slug, round: request.roundId, selection: option.id });
      await client.query(`INSERT INTO coin_arcade_bets(game,round_id,uid,selection,multiplier,amount,request_id)
        VALUES($1,$2,$3,$4,$5,$6,$7)`, [slug, request.roundId, uid, option.id, option.multiplier, amount.toString(), request.requestId]);
      return this.view(client, slug, uid, now, options);
    });
  }
}
