import {chargeChess,chessBudget,type ChessState} from './chess.js';
import { recordWinNotice } from '../rooms/notices.js';
import { randomInt } from 'node:crypto';
import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound, tooManyRequests } from '../errors.js';
import type { GameEngine } from './engine.js';
import { ENGINES } from './registry.js';
import type { Rng } from './uno.js';

interface GameRow {
  id: string; private_peer: string | null; stale: boolean; room_id: string | null; kind: string; status: string; host_uid: string;
  state: any; version: number; winner_uid: string | null;
  deadline_ms: string | null; server_ms: string;
}

export interface RoomChecks {
  assertCanEnter(uid: string, roomId: string, q?: pg.Pool | pg.PoolClient): Promise<void>;
  staffRole(roomId: string, uid: string): Promise<boolean>;
}

/** الخادم هو الحَكَم: كل حركة تُتحقق داخل معاملة بقفل على صف اللعبة، والأوراق المخفية لا تغادر الخادم. */
export class GameService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly rooms: RoomChecks,
    private readonly rng: Rng = () => randomInt(0x100000000) / 0x100000000,
  ) {}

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

  private async load(q: pg.Pool | pg.PoolClient, id: string, lock: boolean): Promise<GameRow> {
    const r = await q.query(
      `SELECT id, room_id, private_peer, kind, status, host_uid, state, version, winner_uid,
              updated_at <= now()-CASE WHEN status='lobby' THEN interval '2 minutes' ELSE interval '30 minutes' END AS stale,
              (EXTRACT(EPOCH FROM turn_deadline) * 1000)::bigint AS deadline_ms,
              (EXTRACT(EPOCH FROM now()) * 1000)::bigint AS server_ms
         FROM games WHERE id = $1 ${lock ? 'FOR UPDATE' : ''}`,
      [id],
    );
    if (!r.rows[0]) throw notFound('game_not_found');
    // A transaction may have been waiting on another move's row lock.
    if(lock && r.rows[0].kind==='chess')r.rows[0].server_ms=(await q.query('SELECT floor(extract(epoch FROM clock_timestamp())*1000)::bigint AS ms')).rows[0].ms;
    return r.rows[0] as GameRow;
  }

  private async players(q: pg.Pool | pg.PoolClient, id: string): Promise<string[]> {
    const r = await q.query('SELECT uid FROM game_players WHERE game_id = $1 ORDER BY joined_at, uid', [id]);
    return r.rows.map((x) => x.uid as string);
  }

  private async accessibleGame(q: pg.Pool | pg.PoolClient, uid: string, id: string, lock: boolean) {
    const game = await this.load(q, id, lock);
    if (game.private_peer && (
      (game.private_peer !== uid && game.host_uid !== uid) ||
      (game.stale && (game.status==='lobby' || game.status==='playing')) ||
      !await this.canChallenge(q,game.host_uid,game.private_peer)
    )) throw notFound('game_not_found');
    if (game.room_id) await this.rooms.assertCanEnter(uid, game.room_id, q);
    return game;
  }

  private requireKind(g: GameRow, requiredKind?: string) {
    if (requiredKind !== undefined && g.kind !== requiredKind) throw notFound('game_not_found');
  }

  private engine(kind: string): GameEngine<any> {
    if (!Object.hasOwn(ENGINES, kind)) throw badRequest('invalid_kind');
    return ENGINES[kind]!;
  }

  private async walletBalances(q: pg.Pool | pg.PoolClient, uids: string[]): Promise<Record<string, number>> {
    const r = await q.query(
      `SELECT a.code, COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'credit'), 0)
                    - COALESCE(SUM(e.amount) FILTER (WHERE e.direction = 'debit'), 0) AS bal
         FROM ledger_accounts a LEFT JOIN ledger_entries e ON e.account_id = a.id
        WHERE a.code = ANY($1) GROUP BY a.code`,
      [uids.map((u) => `wallet:${u}`)],
    );
    const out: Record<string, number> = Object.fromEntries(uids.map((u) => [u, 0]));
    for (const x of r.rows) out[(x.code as string).slice(7)] = Number(x.bal);
    return out;
  }

  /**
   * ألعاب العملات: يقفل محافظ اللاعبين (بترتيب ثابت)، يحقن الرصيد في المحرك، ينفّذ الحركة،
   * ثم يسجّل صافي كل جولة محسومة في الدفتر داخل نفس المعاملة (فلا رصيد يُكتب خارج الدفتر).
   */
  private async withCoins(c: pg.PoolClient, g: GameRow, state: any, run: () => void): Promise<void> {
    const e = this.engine(g.kind);
    if (!e.usesCoins || !e.sync || !e.settlements) {
      run();
      return;
    }
    const uids = [...e.players(state)].sort();
    const ids: Record<string, number> = {};
    for (const u of uids) {
      await c.query(
        `INSERT INTO ledger_accounts(code, name, kind, currency) VALUES ($1,$2,'wallet_points','COIN') ON CONFLICT (code) DO NOTHING`,
        [`wallet:${u}`, `Wallet ${u}`],
      );
      ids[u] = Number((await c.query('SELECT id FROM ledger_accounts WHERE code = $1 FOR UPDATE', [`wallet:${u}`])).rows[0].id);
    }
    const bal = await this.walletBalances(c, uids);
    e.sync(state, bal);
    const prev = state.last?.seq ?? 0;
    run();
    const house = Number((await c.query(`SELECT id FROM ledger_accounts WHERE code = 'platform:games'`)).rows[0].id);
    for (const st of e.settlements(state, prev)) {
      if (bal[st.uid]! < st.stake) {
        e.voidPlayer?.(state, st.uid); // رصيد لم يعد يكفي (صُرف في مكان آخر): تُلغى جولته
        continue;
      }
      const net = st.payout - st.stake;
      if (net === 0) continue;
      const t = await c.query(
        `INSERT INTO ledger_transactions(idempotency_key, type, metadata) VALUES ($1,'game_round',$2) RETURNING id`,
        [`game:${g.id}:${state.last.seq}:${st.uid}`, JSON.stringify({ gameId: g.id, kind: g.kind, uid: st.uid, stake: st.stake, payout: st.payout })],
      );
      const [from, to] = net > 0 ? [house, ids[st.uid]!] : [ids[st.uid]!, house];
      const amt = Math.abs(net);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'debit',$3)`, [t.rows[0].id, from, amt]);
      await c.query(`INSERT INTO ledger_entries(transaction_id, account_id, direction, amount) VALUES ($1,$2,'credit',$3)`, [t.rows[0].id, to, amt]);
      if (net > 0 && !g.private_peer) {
        await recordWinNotice(c, {key: 'game:' + String(t.rows[0].id), uid: st.uid, roomId: g.room_id, amount: net});
      }
    }
  }

  private async save(c: pg.PoolClient, g: GameRow, state: unknown): Promise<void> {
    const e = this.engine(g.kind);
    const finished = e.finished(state);
    await c.query(
      `UPDATE games SET state = $2, version = version + 1, updated_at = now(),
              status = CASE WHEN $3 THEN 'finished' ELSE status END, winner_uid = $4,
              turn_deadline = CASE WHEN $3 THEN NULL ELSE to_timestamp($6::double precision / 1000) + ($5 || ' milliseconds')::interval END
        WHERE id = $1`,
      [g.id, JSON.stringify(state), finished, e.winner(state), String(g.kind==='chess'?chessBudget(state as ChessState):e.turnMs),g.server_ms],
    );
  }

  /** تخطّي دور من انتهت مهلته (يُنفَّذ كسولاً عند أي قراءة أو حركة). */
  private async expire(c: pg.PoolClient, g: GameRow): Promise<GameRow> {
    if (g.status !== 'playing' || !g.state || g.deadline_ms === null) return g;
    if (Number(g.server_ms) < Number(g.deadline_ms)) return g;
    if(g.kind==='chess')chargeChess(g.state,Number(g.deadline_ms),Number(g.server_ms));
    await this.withCoins(c, g, g.state, () => this.engine(g.kind).timeout(g.state, this.rng));
    await this.save(c, g, g.state);
    return this.load(c, g.id, true);
  }

  private async canChallenge(q: pg.Pool | pg.PoolClient, a:string, b:string) {
    const ok=await q.query(
      `SELECT 1 FROM follows a JOIN follows b ON b.followee_uid=a.follower_uid AND b.follower_uid=a.followee_uid
        WHERE a.follower_uid=$1 AND a.followee_uid=$2 AND NOT EXISTS (
          SELECT 1 FROM dm_blocks WHERE (blocker_uid=$1 AND blocked_uid=$2)
            OR (blocker_uid=$2 AND blocked_uid=$1))`,[a,b]);
    return !!ok.rowCount;
  }

  async challenge(uid:string, peer:string, kind:unknown) {
    if (uid===peer || (kind!=='orbit' && kind!=='chess' && kind!=='domino')) throw badRequest('invalid_kind');
    return this.tx(async c=>{
      for (const id of [uid,peer].sort()) {
        await c.query("SELECT pg_advisory_xact_lock(hashtext('private-connection'),hashtext($1))",[id]);
      }
      if (!await this.canChallenge(c,uid,peer)) throw forbidden('connection_unavailable');
      await c.query(`UPDATE games SET status='cancelled' WHERE private_peer IS NOT NULL
        AND (host_uid=ANY($1) OR private_peer=ANY($1)) AND status IN ('lobby','playing')
        AND updated_at <= now()-CASE WHEN status='lobby' THEN interval '2 minutes' ELSE interval '30 minutes' END`,[[uid,peer]]);
      const existing=await c.query(`SELECT id,host_uid,private_peer,kind FROM games
        WHERE private_peer IS NOT NULL AND status IN ('lobby','playing')
          AND (host_uid=ANY($1) OR private_peer=ANY($1)) FOR UPDATE`,[[uid,peer]]);
      if (existing.rowCount) {
        const g=existing.rows[0];
        if (g.host_uid===uid && g.private_peer===peer && g.kind===kind) return {id:g.id as string};
        throw conflict('challenge_active');
      }
      const attempts=await c.query(`SELECT 1 FROM games WHERE host_uid=$1 AND private_peer IS NOT NULL
        AND created_at>now()-interval '1 minute' OFFSET 4 LIMIT 1`,[uid]);
      if(attempts.rowCount) throw tooManyRequests('rate_limited');
      const r=await c.query('INSERT INTO games(host_uid,private_peer,kind) VALUES($1,$2,$3) RETURNING id',[uid,peer,kind]);
      const id=r.rows[0].id as string;
      await c.query('INSERT INTO game_players(game_id,uid) VALUES($1,$2)',[id,uid]);
      return {id};
    });
  }

  async challengesFor(uid:string) {
    const r=await this.pool.query(
      `SELECT g.id,g.kind,g.host_uid,g.private_peer,g.status,EXISTS(
           SELECT 1 FROM game_players p WHERE p.game_id=g.id AND p.uid=g.private_peer) AS accepted
         FROM games g WHERE g.private_peer IS NOT NULL AND (g.host_uid=$1 OR g.private_peer=$1)
           AND g.status IN ('lobby','playing')
           AND g.updated_at > now()-CASE WHEN g.status='lobby' THEN interval '2 minutes' ELSE interval '30 minutes' END
         ORDER BY g.created_at DESC LIMIT 1`,[uid]);
    const g=r.rows[0];
    if(!g || !await this.canChallenge(this.pool,g.host_uid,g.private_peer)) return [];
    return [{id:g.id as string,kind:'challenge',gameKind:g.kind as string,
      peerUid:g.host_uid===uid?g.private_peer:g.host_uid,incoming:g.private_peer===uid,
      status:g.accepted?'active':'pending'}];
  }

  /** Match only non-staking public games. Pair under the existing kind and row locks. */
  async quickPlay(uid: string, kind: string) {
    const engine = this.engine(kind);
    if (engine.usesCoins || engine.min < 2) throw badRequest('invalid_kind');
    return this.tx(async (c) => {
      await c.query("SELECT pg_advisory_xact_lock(hashtext('public-game'),hashtext($1))", [uid]);
      await c.query("SELECT pg_advisory_xact_lock(hashtext('quick-play'),hashtext($1))", [kind]);
      const current = await c.query(
        `SELECT g.id, g.kind FROM games g JOIN game_players p ON p.game_id = g.id
         WHERE p.uid=$1 AND g.room_id IS NULL AND g.private_peer IS NULL AND g.status IN ('lobby','playing')
           AND g.updated_at > now()-interval '30 minutes'
         ORDER BY g.updated_at DESC LIMIT 1 FOR UPDATE OF g`, [uid]);
      if (current.rows.length) {
        if (current.rows[0].kind !== kind) throw conflict('game_active');
        return { id: current.rows[0].id as string, outcome: 'resume' };
      }
      const tables = await c.query(
        `SELECT g.id FROM games g WHERE g.room_id IS NULL AND g.private_peer IS NULL AND g.kind=$1 AND g.status='lobby'
         AND g.updated_at > now()-interval '10 minutes'
         AND (SELECT count(*) FROM game_players p WHERE p.game_id=g.id)<$2
         ORDER BY g.created_at,g.id LIMIT 24 FOR UPDATE OF g`, [kind,engine.max]);
      for (const table of tables.rows) {
        // A manual join may have committed while waiting for the row lock.
        const peers = await this.players(c, table.id);
        if (peers.length >= engine.max) continue;
        const blocks = await c.query(
          `SELECT 1 FROM dm_blocks WHERE (blocker_uid=$1 AND blocked_uid=ANY($2))
           OR (blocked_uid=$1 AND blocker_uid=ANY($2)) LIMIT 1`, [uid,peers]);
        if (blocks.rowCount) continue;
        await c.query('INSERT INTO game_players(game_id,uid) VALUES ($1,$2)', [table.id,uid]);
        await c.query('UPDATE games SET updated_at=now() WHERE id=$1',[table.id]);
        await this.autoStart(c,await this.load(c,table.id,true),[...peers,uid],true);
        return {id: table.id as string, outcome: 'joined'};
      }
      await c.query(`UPDATE games SET status='cancelled' WHERE room_id IS NULL AND private_peer IS NULL AND host_uid=$1
        AND status IN ('lobby','playing') AND updated_at<=now()-interval '30 minutes'`,[uid]);
      const created = await c.query('INSERT INTO games(kind,host_uid) VALUES ($1,$2) RETURNING id',[kind,uid]);
      const id = created.rows[0].id as string;
      await c.query('INSERT INTO game_players(game_id,uid) VALUES ($1,$2)',[id,uid]);
      return {id, outcome: 'created'};
    });
  }

  async standings(uid: string) {
    const kinds = Object.values(ENGINES).filter(e => !e.usesCoins && e.min>1).map(e => e.kind);
    const [leaders, totals, recent] = await Promise.all([
      this.pool.query(
        `SELECT g.winner_uid AS uid, count(*)::int AS wins FROM games g
          WHERE g.status='finished' AND g.room_id IS NULL AND g.private_peer IS NULL AND g.kind=ANY($2)
           AND g.winner_uid IS NOT NULL AND g.updated_at>=now()-interval '7 days'
           AND NOT EXISTS (SELECT 1 FROM dm_blocks b WHERE
             (b.blocker_uid=$1 AND b.blocked_uid=g.winner_uid)
             OR (b.blocked_uid=$1 AND b.blocker_uid=g.winner_uid))
          GROUP BY g.winner_uid ORDER BY wins DESC,uid LIMIT 20`,[uid,kinds]),
      this.pool.query(
        `SELECT count(*)::int AS played, count(*) FILTER(WHERE g.winner_uid=$1)::int AS wins,
           count(DISTINCT g.kind)::int AS variety,
           count(*) FILTER(WHERE g.updated_at>=now()-interval '7 days')::int AS weekly
          FROM game_players p JOIN games g ON g.id=p.game_id
          WHERE p.uid=$1 AND g.status='finished' AND g.room_id IS NULL AND g.private_peer IS NULL AND g.kind=ANY($2)`,[uid,kinds]),
      this.pool.query(
        `SELECT g.kind, g.updated_at AS "finishedAt", CASE WHEN g.winner_uid=$1 THEN 'win'
          WHEN g.winner_uid IS NULL THEN 'draw' ELSE 'loss' END AS result
         FROM game_players p JOIN games g ON g.id=p.game_id
         WHERE p.uid=$1 AND g.status='finished' AND g.room_id IS NULL AND g.private_peer IS NULL AND g.kind=ANY($2)
         ORDER BY g.updated_at DESC,g.id DESC LIMIT 12`,[uid,kinds]),
    ]);
    return {leaders: leaders.rows, totals: totals.rows[0], recent: recent.rows};
  }

  async create(uid: string, roomId: string | null, kind: string) {
    this.engine(kind);
    if (roomId) await this.rooms.assertCanEnter(uid, roomId);
    try {
      return await this.tx(async (c) => {
        if (roomId === null) {
          await c.query("SELECT pg_advisory_xact_lock(hashtext('public-game'), hashtext($1))", [uid]);
          const own = await c.query(`SELECT 1 FROM games WHERE room_id IS NULL AND private_peer IS NULL AND host_uid = $1 AND status IN ('lobby','playing') AND updated_at > now() - interval '30 minutes'`, [uid]);
          if (own.rowCount) throw conflict('game_active');
          await c.query(`UPDATE games SET status = 'cancelled' WHERE room_id IS NULL AND private_peer IS NULL AND host_uid = $1 AND status IN ('lobby','playing') AND updated_at <= now() - interval '30 minutes'`, [uid]);
        }
        const r = await c.query(`INSERT INTO games(room_id, kind, host_uid) VALUES ($1,$2,$3) RETURNING id`, [roomId, kind, uid]);
        await c.query('INSERT INTO game_players(game_id, uid) VALUES ($1,$2)', [r.rows[0].id, uid]);
        return { id: r.rows[0].id as string };
      });
    } catch (e) {
      if ((e as { code?: string }).code === '23505') throw conflict('game_active');
      throw e;
    }
  }

  private automatic(kind:string) {
    const e=this.engine(kind);
    return e.min>=2&&!e.usesCoins;
  }

  private async autoStart(c:pg.PoolClient,g:GameRow,ps:string[],quick=false){
    const e=this.engine(g.kind);
    if(!this.automatic(g.kind)||g.status!=='lobby'||ps.length<e.min)return;
    // Public matching and accepted challenges start immediately. Room tables
    // allow a brief window for additional seats, independent of the creator.
    if(!quick&&!g.private_peer&&ps.length<e.max){
      if(g.deadline_ms===null){
        await c.query("UPDATE games SET turn_deadline=clock_timestamp()+interval '6 seconds' WHERE id=$1",[g.id]);
        return;
      }
      if(Number(g.server_ms)<Number(g.deadline_ms))return;
    }
    await c.query("UPDATE games SET status='playing' WHERE id=$1 AND status='lobby'",[g.id]);
    await this.save(c,g,e.init(ps,this.rng));
  }

  async join(uid: string, gameId: string): Promise<void> {
    await this.tx(async (c) => {
      const g = await this.accessibleGame(c, uid, gameId, true);
      if (g.status !== 'lobby') throw conflict('game_started');
      const ps = await this.players(c, gameId);
      if (ps.includes(uid)) return;
      if(this.automatic(g.kind)&&g.deadline_ms!==null&&Number(g.server_ms)>=Number(g.deadline_ms))throw conflict('game_started');
      if (!g.room_id) {
        const blocked = await c.query(
          `SELECT 1 FROM dm_blocks WHERE (blocker_uid=$1 AND blocked_uid=ANY($2))
             OR (blocked_uid=$1 AND blocker_uid=ANY($2)) LIMIT 1`, [uid,ps]);
        if (blocked.rowCount) throw forbidden('table_unavailable');
      }
      if (ps.length >= this.engine(g.kind).max) throw conflict('game_full');
      await c.query('INSERT INTO game_players(game_id, uid) VALUES ($1,$2)', [gameId, uid]);
      if (g.private_peer) await c.query('UPDATE games SET updated_at=now() WHERE id=$1',[gameId]);
      await this.autoStart(c,g,[...ps,uid]);
    });
  }

  async leave(uid: string, gameId: string): Promise<void> {
    await this.tx(async (c) => {
      const g = await this.accessibleGame(c, uid, gameId, true);
      if (g.status !== 'lobby') throw conflict('game_started');
      await c.query('DELETE FROM game_players WHERE game_id = $1 AND uid = $2', [gameId, uid]);
      if(this.automatic(g.kind)&&!g.private_peer){
        const remaining=await this.players(c,gameId);
        if(remaining.length){
          await c.query('UPDATE games SET host_uid=$2,turn_deadline=CASE WHEN $3 THEN NULL ELSE turn_deadline END WHERE id=$1',[gameId,remaining[0],remaining.length<this.engine(g.kind).min]);
          return;
        }
      }
      if (g.host_uid === uid || g.private_peer === uid) await c.query(`UPDATE games SET status = 'cancelled', updated_at = now() WHERE id = $1`, [gameId]);
    });
  }

  async start(uid: string, gameId: string): Promise<void> {
    await this.tx(async (c) => {
      const g = await this.accessibleGame(c, uid, gameId, true);
      if(this.automatic(g.kind))throw forbidden('automatic_start');
      if (g.host_uid !== uid) throw forbidden('host_only');
      if (g.status !== 'lobby') throw conflict('game_started');
      const ps = await this.players(c, gameId);
      const e = this.engine(g.kind);
      if (ps.length < e.min) throw conflict('not_enough_players');
      const state = e.init(ps, this.rng);
      await c.query(`UPDATE games SET status = 'playing' WHERE id = $1`, [gameId]);
      await this.save(c, g, state);
    });
  }

  async cancel(uid: string, gameId: string): Promise<void> {
    const g0 = await this.accessibleGame(this.pool, uid, gameId, false);
    if(this.automatic(g0.kind)){
      if(g0.private_peer&&g0.status==='lobby'){
        const result=await this.pool.query("UPDATE games SET status='cancelled',updated_at=now() WHERE id=$1 AND status='lobby'",[gameId]);
        if(!result.rowCount)throw conflict('game_started');
        return;
      }
      throw forbidden('automatic_start');
    }
    if (g0.host_uid !== uid && g0.private_peer !== uid && !(g0.room_id && (await this.rooms.staffRole(g0.room_id, uid)))) throw forbidden('host_or_staff_only');
    await this.pool.query(`UPDATE games SET status = 'cancelled', updated_at = now() WHERE id = $1 AND status IN ('lobby','playing')`, [gameId]);
  }

  async action(uid: string, gameId: string, b: Record<string, unknown>, opts?: { requiredKind?: string }) {
    const stale = await this.tx(async (c) => {
      const g = await this.accessibleGame(c, uid, gameId, true);
      this.requireKind(g, opts?.requiredKind);
      if (g.status !== 'playing' || !g.state) throw conflict('game_not_playing');
      const e = this.engine(g.kind);
      if (!e.players(g.state).includes(uid)) throw forbidden('not_a_player');
      const current = await this.expire(c, g);
      if (current.status !== 'playing' || ((g.kind === 'domino' || g.kind === 'orbit' || b.version !== undefined) && b.version !== current.version)) return true;
      const s = current.state!;
      if(current.kind==='chess')chargeChess(s,Number(current.deadline_ms),Number(current.server_ms));
      await this.withCoins(c, current, s, () => e.act(s, uid, b, this.rng));
      await this.save(c, current, s);
      return false;
    });
    if (stale) throw conflict('game_changed');
    return this.get(uid, gameId, opts);
  }

  /** حالة اللعبة لمشاهد: اللاعب يرى ورقه فقط، والمتفرج لا يرى أي ورق. */
  async get(uid: string, gameId: string, opts?: { seq?: number; requiredKind?: string }) {
    let g = await this.accessibleGame(this.pool, uid, gameId, false);
    this.requireKind(g, opts?.requiredKind);
    if(g.status==='lobby'&&this.automatic(g.kind)&&(g.deadline_ms===null||Number(g.server_ms)>=Number(g.deadline_ms))){
      const peers=await this.players(this.pool,gameId);
      if(peers.length>=this.engine(g.kind).min)g=await this.tx(async c=>{
        const locked=await this.accessibleGame(c,uid,gameId,true);
        await this.autoStart(c,locked,await this.players(c,gameId));
        return this.load(c,gameId,false);
      });
    }
    if (g.status === 'playing' && g.deadline_ms !== null && Number(g.server_ms) >= Number(g.deadline_ms)) {
      g = await this.tx(async (c) => {
        const locked = await this.accessibleGame(c, uid, gameId, true);
        this.requireKind(locked, opts?.requiredKind);
        return this.expire(c, locked);
      });
    }
    const ps = await this.players(this.pool, gameId);
    const e0 = this.engine(g.kind);
    if (g.state && e0.usesCoins && e0.sync) e0.sync(g.state, await this.walletBalances(this.pool, e0.players(g.state)));
    return {
      id: g.id,
      roomId: g.room_id,
      privateGame: !!g.private_peer,
      kind: g.kind,
      status: g.status,
      hostUid: g.host_uid,
      lobbyPlayers: ps,
      winnerUid: g.winner_uid,
      version: g.version,
      deadlineMs: g.status === 'playing' && g.deadline_ms !== null ? Number(g.deadline_ms) : null,
      serverTimeMs: Number((await this.pool.query('SELECT (EXTRACT(EPOCH FROM now()) * 1000)::bigint AS t')).rows[0].t),
      board: g.state ? this.engine(g.kind).view(g.state, uid, opts) : null,
      automaticStart:this.automatic(g.kind),
      startsAtMs:g.status==='lobby' && g.deadline_ms!==null ? Number(g.deadline_ms) : null,
      min: this.engine(g.kind).min,
      max: this.engine(g.kind).max,
    };
  }

  /** الطاولات العامة المفتوحة (خارج الغرف): انتظار لاعبين أو قيد اللعب، خلال آخر 30 دقيقة. */
  async listPublic(viewer: string) {
    const r = await this.pool.query(
      `SELECT g.id, g.kind, g.status, g.host_uid, (mine.uid IS NOT NULL) AS joined,
              (SELECT count(*)::int FROM game_players p WHERE p.game_id = g.id) AS players
         FROM games g LEFT JOIN game_players mine ON mine.game_id=g.id AND mine.uid=$1
        WHERE g.room_id IS NULL AND g.private_peer IS NULL AND g.status IN ('lobby','playing') AND g.updated_at > now() - interval '30 minutes'
          AND (mine.uid IS NOT NULL OR NOT EXISTS (
            SELECT 1 FROM game_players p JOIN dm_blocks b
              ON (b.blocker_uid=$1 AND b.blocked_uid=p.uid) OR (b.blocked_uid=$1 AND b.blocker_uid=p.uid)
            WHERE p.game_id=g.id))
        ORDER BY joined DESC, (g.status = 'lobby') DESC, g.created_at DESC LIMIT 30`, [viewer]);
    return r.rows.map((x) => ({ id: x.id as string, kind: x.kind as string, status: x.status as string, hostUid: x.host_uid as string, players: x.players as number, joined: x.joined as boolean, max: this.engine(x.kind).max }));
  }

  /** اللعبة النشطة للغرفة (أو آخر لعبة منتهية خلال 5 دقائق ليرى الجميع الفائز). */
  async forRoom(uid: string, roomId: string): Promise<{ id: string; kind: string; status: string; hostUid: string; players: number } | null> {
    await this.rooms.assertCanEnter(uid, roomId);
    const r = await this.pool.query(
      `SELECT g.id, g.kind, g.status, g.host_uid, (SELECT count(*)::int FROM game_players p WHERE p.game_id = g.id) AS players
         FROM games g WHERE g.room_id = $1
          AND (g.status IN ('lobby','playing') OR (g.status = 'finished' AND g.updated_at > now() - interval '5 minutes'))
        ORDER BY g.created_at DESC LIMIT 1`,
      [roomId],
    );
    const x = r.rows[0];
    return x ? { id: x.id, kind: x.kind, status: x.status, hostUid: x.host_uid, players: x.players } : null;
  }
}
