import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { GameEngine } from './engine.js';
import { ENGINES } from './registry.js';
import type { Rng } from './uno.js';

interface GameRow {
  id: string; room_id: string; kind: string; status: string; host_uid: string;
  state: any; version: number; winner_uid: string | null;
  deadline_ms: string | null; server_ms: string;
}

export interface RoomChecks {
  assertCanEnter(uid: string, roomId: string): Promise<void>;
  staffRole(roomId: string, uid: string): Promise<boolean>;
}

/** الخادم هو الحَكَم: كل حركة تُتحقق داخل معاملة بقفل على صف اللعبة، والأوراق المخفية لا تغادر الخادم. */
export class GameService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly rooms: RoomChecks,
    private readonly rng: Rng = Math.random,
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
      `SELECT id, room_id, kind, status, host_uid, state, version, winner_uid,
              (EXTRACT(EPOCH FROM turn_deadline) * 1000)::bigint AS deadline_ms,
              (EXTRACT(EPOCH FROM now()) * 1000)::bigint AS server_ms
         FROM games WHERE id = $1 ${lock ? 'FOR UPDATE' : ''}`,
      [id],
    );
    if (!r.rows[0]) throw notFound('game_not_found');
    return r.rows[0] as GameRow;
  }

  private async players(q: pg.Pool | pg.PoolClient, id: string): Promise<string[]> {
    const r = await q.query('SELECT uid FROM game_players WHERE game_id = $1 ORDER BY joined_at, uid', [id]);
    return r.rows.map((x) => x.uid as string);
  }

  private engine(kind: string): GameEngine<any> {
    const e = ENGINES[kind];
    if (!e) throw badRequest('invalid_kind');
    return e;
  }

  private async save(c: pg.PoolClient, g: GameRow, state: unknown): Promise<void> {
    const e = this.engine(g.kind);
    const finished = e.finished(state);
    await c.query(
      `UPDATE games SET state = $2, version = version + 1, updated_at = now(),
              status = CASE WHEN $3 THEN 'finished' ELSE status END, winner_uid = $4,
              turn_deadline = CASE WHEN $3 THEN NULL ELSE now() + ($5 || ' milliseconds')::interval END
        WHERE id = $1`,
      [g.id, JSON.stringify(state), finished, e.winner(state), String(e.turnMs)],
    );
  }

  /** تخطّي دور من انتهت مهلته (يُنفَّذ كسولاً عند أي قراءة أو حركة). */
  private async expire(c: pg.PoolClient, g: GameRow): Promise<GameRow> {
    if (g.status !== 'playing' || !g.state || g.deadline_ms === null) return g;
    if (Number(g.server_ms) <= Number(g.deadline_ms)) return g;
    this.engine(g.kind).timeout(g.state, this.rng);
    await this.save(c, g, g.state);
    return this.load(c, g.id, true);
  }

  async create(uid: string, roomId: string, kind: string) {
    this.engine(kind);
    await this.rooms.assertCanEnter(uid, roomId);
    try {
      return await this.tx(async (c) => {
        const r = await c.query(`INSERT INTO games(room_id, kind, host_uid) VALUES ($1,$2,$3) RETURNING id`, [roomId, kind, uid]);
        await c.query('INSERT INTO game_players(game_id, uid) VALUES ($1,$2)', [r.rows[0].id, uid]);
        return { id: r.rows[0].id as string };
      });
    } catch (e) {
      if ((e as { code?: string }).code === '23505') throw conflict('game_active');
      throw e;
    }
  }

  async join(uid: string, gameId: string): Promise<void> {
    const g0 = await this.load(this.pool, gameId, false);
    await this.rooms.assertCanEnter(uid, g0.room_id);
    await this.tx(async (c) => {
      const g = await this.load(c, gameId, true);
      if (g.status !== 'lobby') throw conflict('game_started');
      const ps = await this.players(c, gameId);
      if (ps.includes(uid)) return;
      if (ps.length >= this.engine(g.kind).max) throw conflict('game_full');
      await c.query('INSERT INTO game_players(game_id, uid) VALUES ($1,$2)', [gameId, uid]);
    });
  }

  async leave(uid: string, gameId: string): Promise<void> {
    await this.tx(async (c) => {
      const g = await this.load(c, gameId, true);
      if (g.status !== 'lobby') throw conflict('game_started');
      await c.query('DELETE FROM game_players WHERE game_id = $1 AND uid = $2', [gameId, uid]);
      if (g.host_uid === uid) await c.query(`UPDATE games SET status = 'cancelled', updated_at = now() WHERE id = $1`, [gameId]);
    });
  }

  async start(uid: string, gameId: string): Promise<void> {
    await this.tx(async (c) => {
      const g = await this.load(c, gameId, true);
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
    const g0 = await this.load(this.pool, gameId, false);
    if (g0.host_uid !== uid && !(await this.rooms.staffRole(g0.room_id, uid))) throw forbidden('host_or_staff_only');
    await this.pool.query(`UPDATE games SET status = 'cancelled', updated_at = now() WHERE id = $1 AND status IN ('lobby','playing')`, [gameId]);
  }

  async action(uid: string, gameId: string, b: Record<string, unknown>) {
    await this.tx(async (c) => {
      let g = await this.load(c, gameId, true);
      if (g.status !== 'playing' || !g.state) throw conflict('game_not_playing');
      const e = this.engine(g.kind);
      if (!e.players(g.state).includes(uid)) throw forbidden('not_a_player');
      g = await this.expire(c, g);
      const s = g.state!;
      if (g.status !== 'playing') throw conflict('game_not_playing');
      e.act(s, uid, b, this.rng);
      await this.save(c, g, s);
    });
    return this.get(uid, gameId);
  }

  /** حالة اللعبة لمشاهد: اللاعب يرى ورقه فقط، والمتفرج لا يرى أي ورق. */
  async get(uid: string, gameId: string) {
    let g = await this.load(this.pool, gameId, false);
    if (g.status === 'playing' && g.deadline_ms !== null && Number(g.server_ms) > Number(g.deadline_ms)) {
      g = await this.tx(async (c) => this.expire(c, await this.load(c, gameId, true)));
    }
    const ps = await this.players(this.pool, gameId);
    return {
      id: g.id,
      roomId: g.room_id,
      kind: g.kind,
      status: g.status,
      hostUid: g.host_uid,
      lobbyPlayers: ps,
      winnerUid: g.winner_uid,
      version: g.version,
      deadlineMs: g.status === 'playing' && g.deadline_ms !== null ? Number(g.deadline_ms) : null,
      serverTimeMs: Number((await this.pool.query('SELECT (EXTRACT(EPOCH FROM now()) * 1000)::bigint AS t')).rows[0].t),
      board: g.state ? this.engine(g.kind).view(g.state, uid) : null,
      min: this.engine(g.kind).min,
      max: this.engine(g.kind).max,
    };
  }

  /** اللعبة النشطة للغرفة (أو آخر لعبة منتهية خلال 5 دقائق ليرى الجميع الفائز). */
  async forRoom(roomId: string): Promise<{ id: string; kind: string; status: string; hostUid: string; players: number } | null> {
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
