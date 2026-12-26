import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;

class FakeVerifier implements TokenVerifier {
  async verify(t: string) { return { uid: t }; }
}
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant() {}
  async removeParticipant() {}
  async closeRoom() {}
}

d('games API: UNO in a room (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;

  beforeAll(async () => {
    const admin = new pg.Client({ connectionString: url });
    await admin.connect();
    await admin.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
    await admin.end();
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });

  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  async function room() {
    const id = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة الألعاب' })).json().id as string;
    await call('uid-h', 'POST', `/rooms/${id}/join`);
    return id;
  }
  async function started(users = ['uid-h', 'uid-b']) {
    const rid = await room();
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).json().id as string;
    for (const u of users.slice(1)) expect((await call(u, 'POST', `/games/${gid}/join`)).statusCode).toBe(204);
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(403);
    await pool.query("UPDATE games SET turn_deadline=now()-interval '1 second' WHERE id=$1 AND status='lobby'",[gid]);
    await call('uid-h','GET','/games/'+gid);
    return { rid, gid };
  }

  it('lobby: one active game per room, join/leave, server-only start, min players', async () => {
    const rid = await room();
    expect((await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'xyz' })).statusCode).toBe(400);
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).json().id as string;
    expect((await call('uid-b', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).statusCode).toBe(409);
    expect((await call('uid-b', 'GET', `/rooms/${rid}/game`)).json().game).toMatchObject({ id: gid, status: 'lobby', players: 1 });
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(403); // لاعب واحد
    await call('uid-b', 'POST', `/games/${gid}/join`);
    await call('uid-b', 'POST', `/games/${gid}/join`); // مكرر: بلا أثر
    expect((await call('uid-h', 'GET', `/games/${gid}`)).json().lobbyPlayers).toHaveLength(2);
    expect((await call('uid-b', 'POST', `/games/${gid}/start`)).statusCode).toBe(403);
    await call('uid-b', 'POST', `/games/${gid}/leave`);
    expect((await call('uid-h', 'GET', `/games/${gid}`)).json().lobbyPlayers).toEqual(['uid-h']);
  });

  it('board shows each player only their own hand; spectators see none', async () => {
    const { gid } = await started(['uid-h', 'uid-b']);
    const h = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    const b = (await call('uid-b', 'GET', `/games/${gid}`)).json();
    const sp = (await call('uid-z', 'GET', `/games/${gid}`)).json();
    expect(h.status).toBe('playing');
    expect(h.board.you.hand).toHaveLength(7);
    expect(b.board.you.hand).toHaveLength(7);
    expect(h.board.players).toEqual([{ uid: 'uid-h', cards: 7 }, { uid: 'uid-b', cards: 7 }]);
    expect(sp.board.you).toBeNull();
    // لا تسريب لأوراق الخصم في أي رد
    expect(JSON.stringify(h.board)).not.toContain(JSON.stringify(b.board.you.hand));
    expect(h.deadlineMs).toBeGreaterThan(h.serverTimeMs);
  });

  it('actions: wrong turn, non-player and bad moves are rejected; a legal move advances the turn', async () => {
    const { gid } = await started();
    const view = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    const first = view.board.turnUid as string;
    const other = first === 'uid-h' ? 'uid-b' : 'uid-h';
    expect((await call(other, 'POST', `/games/${gid}/action`, { type: 'draw' })).statusCode).toBe(403);
    expect((await call('uid-z', 'POST', `/games/${gid}/action`, { type: 'draw' })).statusCode).toBe(403);
    expect((await call(first, 'POST', `/games/${gid}/action`, { type: 'bogus' })).statusCode).toBe(400);
    expect((await call(first, 'POST', `/games/${gid}/action`, { type: 'pass' })).statusCode).toBe(409);
    const mine = (await call(first, 'GET', `/games/${gid}`)).json().board.you;
    const idx = mine.playable.findIndex((x: boolean) => x);
    let r;
    if (idx >= 0) r = await call(first, 'POST', `/games/${gid}/action`, { type: 'play', card: idx, color: 'R' });
    else r = await call(first, 'POST', `/games/${gid}/action`, { type: 'draw' });
    expect(r.statusCode).toBe(200);
    const after = r.json();
    expect(after.version).toBeGreaterThan(view.version);
    expect(after.board.players.find((p: { uid: string }) => p.uid === first).cards).not.toBe(7);
  });

  it('a timed-out turn is skipped lazily: the idle player draws and the turn passes', async () => {
    const { gid } = await started();
    const before = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    const idle = before.board.turnUid as string;
    await pool.query(`UPDATE games SET turn_deadline = now() - interval '1 second' WHERE id = $1`, [gid]);
    const after = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    expect(after.board.turnUid).not.toBe(idle);
    expect(after.board.players.find((p: { uid: string }) => p.uid === idle).cards).toBe(8);
    expect(after.board.last.kind).toBe('auto');
    expect(after.deadlineMs).toBeGreaterThan(after.serverTimeMs);
  });
  it('checks current room membership policy for discovery, spectating and game actions', async () => {
    const {rid, gid} = await started();
    await pool.query('INSERT INTO room_bans(room_id,uid,banned_by) VALUES ($1,$2,$3)', [rid, 'uid-b', 'uid-h']);
    for (const path of [`/rooms/${rid}/game`, `/games/${gid}`]) {
      expect((await call('uid-b', 'GET', path)).statusCode).toBe(403);
      expect((await call('uid-h', 'GET', path)).statusCode).toBe(200);
    }
    for (const op of ['action', 'join', 'start', 'cancel', 'leave']) {
      expect((await call('uid-b', 'POST', `/games/${gid}/${op}`, {type:'draw'})).statusCode).toBe(403);
    }
  });

  it('neither host nor spectator may stop an automatic match', async () => {
    const { gid } = await started();
    expect((await call('uid-z', 'POST', `/games/${gid}/cancel`)).statusCode).toBe(403);
    expect((await call('uid-h', 'POST', `/games/${gid}/cancel`)).statusCode).toBe(403);
    expect((await call('uid-h','GET','/games/'+gid)).json().status).toBe('playing');
  });

  it('banned users cannot join; finishing a game records the winner', async () => {
    const rid = await room();
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).json().id as string;
    await call('uid-b', 'POST', `/games/${gid}/join`);
    await call('uid-h', 'POST', `/games/${gid}/start`);
    await pool.query("UPDATE games SET turn_deadline=now()-interval '1 second' WHERE id=$1 AND status='lobby'",[gid]);
    await call('uid-h','GET','/games/'+gid);
    // نُجبر نهاية اللعبة: صاحب الدور يملك ورقة واحدة قابلة للعب
    const row = (await pool.query('SELECT state FROM games WHERE id = $1', [gid])).rows[0].state;
    const turnUid = row.order[row.turn] as string;
    row.hands[turnUid] = [{ c: row.color, v: '9' }];
    await pool.query('UPDATE games SET state = $2 WHERE id = $1', [gid, JSON.stringify(row)]);
    const r = await call(turnUid, 'POST', `/games/${gid}/action`, { type: 'play', card: 0 });
    expect(r.statusCode).toBe(200);
    expect(r.json()).toMatchObject({ status: 'finished', winnerUid: turnUid });
    expect(r.json().board.turnUid).toBeNull();
    expect((await call('uid-h', 'GET', `/rooms/${rid}/game`)).json().game.status).toBe('finished');
    // اللعبة المنتهية لا تمنع بدء لعبة جديدة
    expect((await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).statusCode).toBe(201);
  });
});
