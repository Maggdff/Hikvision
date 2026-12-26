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

d('carrom through the API (Postgres)', () => {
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

  it('three players can play: shots are stored, replays are sent once, only the shooter may act', async () => {
    const gid = (await call('uid-a', 'POST', '/games', { kind: 'carrom' })).json().id as string;
    await call('uid-b', 'POST', `/games/${gid}/join`);
    await call('uid-c', 'POST', `/games/${gid}/join`);
    expect((await call('uid-a', 'POST', `/games/${gid}/start`)).statusCode).toBe(403);
    await pool.query("UPDATE games SET turn_deadline=now()-interval '1 second' WHERE id=$1 AND status='lobby'",[gid]);
    await call('uid-a','GET','/games/'+gid);
    const g0 = (await call('uid-b', 'GET', `/games/${gid}`)).json();
    expect(g0.board.players).toHaveLength(3);
    expect(g0.board.coins).toHaveLength(19);
    expect(g0.board.turn).toBe(0);
    const bad = await call('uid-b', 'POST', `/games/${gid}/action`, { type: 'shoot', x: 0.5, angle: 0, power: 0.6 });
    expect(bad.statusCode).toBe(403);
    const ok = await call('uid-a', 'POST', `/games/${gid}/action`, { type: 'shoot', x: 0.5, angle: 0, power: 0.7 });
    expect(ok.statusCode).toBe(200);
    const first = (await call('uid-b', 'GET', `/games/${gid}?seq=0`)).json().board;
    expect(first.shotSeq).toBe(1);
    expect(first.shot.frames.length).toBeGreaterThan(3);
    const seen = (await call('uid-b', 'GET', `/games/${gid}?seq=1`)).json().board;
    expect(seen.shot.frames).toHaveLength(0);
    expect(seen.shot.seq).toBe(1);
  });
});
