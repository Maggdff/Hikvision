import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;
class FakeVerifier implements TokenVerifier { async verify(t: string) { return { uid: t }; } }
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {} async muteParticipant() {} async removeParticipant() {} async closeRoom() {}
}

d('ludo through the API (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE games CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('lobby (2–4 players), start, roll and move are server-validated', async () => {
    const gid = (await call('h', 'POST', '/games', { kind: 'ludo' })).json().id as string;
    const lobby = (await call('h', 'GET', `/games/${gid}`)).json();
    expect(lobby).toMatchObject({ kind: 'ludo', status: 'lobby', min: 2, max: 4 });
    expect((await call('h', 'POST', `/games/${gid}/start`)).statusCode).toBe(409); // لاعب واحد لا يكفي
    for (const u of ['b', 'c', 'd']) expect((await call(u, 'POST', `/games/${gid}/join`)).statusCode).toBe(204);
    expect((await call('e', 'POST', `/games/${gid}/join`)).statusCode).toBe(409);  // الطاولة ممتلئة
    expect((await call('h', 'POST', `/games/${gid}/start`)).statusCode).toBe(204);

    const g = (await call('b', 'GET', `/games/${gid}`)).json();
    expect(g.status).toBe('playing');
    expect(g.board.colors).toEqual([0, 1, 2, 3]);
    expect(g.board.pos).toEqual([[-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1], [-1, -1, -1, -1]]);
    const first = g.board.turnUid as string;
    const other = g.board.players.find((u: string) => u !== first) as string;

    expect((await call(other, 'POST', `/games/${gid}/action`, { type: 'roll' })).statusCode).toBe(403); // ليس دوره
    expect((await call(first, 'POST', `/games/${gid}/action`, { type: 'move', piece: 0 })).statusCode).toBe(409); // ارمِ أولاً
    const r = await call(first, 'POST', `/games/${gid}/action`, { type: 'roll' });
    expect(r.statusCode).toBe(200);
    const v = r.json().board;
    expect(v.roll).toMatchObject({ by: v.players.indexOf(first) });
    expect(v.roll.value).toBeGreaterThanOrEqual(1);
    expect(v.roll.value).toBeLessThanOrEqual(6);
    if (v.dice !== null) {
      expect(v.legal.length).toBeGreaterThan(0);
      expect((await call(first, 'POST', `/games/${gid}/action`, { type: 'roll' })).statusCode).toBe(409);
      expect((await call(first, 'POST', `/games/${gid}/action`, { type: 'move', piece: 9 })).statusCode).toBe(400);
    } else {
      expect(v.turnUid).not.toBe(first); // لا حركة ممكنة: انتقل الدور
    }
    expect((await call('zz', 'GET', `/games/${gid}`)).json().board.you).toBe(-1);
  });
});
