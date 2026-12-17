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

d('public games outside rooms (Postgres)', () => {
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

  it('anyone can open a public table, others find and join it, play without any room', async () => {
    const gid = (await call('uid-h', 'POST', '/games', { kind: 'chess' })).json().id as string;
    expect((await call('uid-h', 'POST', '/games', { kind: 'uno' })).statusCode).toBe(409); // طاولة واحدة لكل مضيف
    const list = (await call('uid-b', 'GET', '/games')).json().games as any[];
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({ id: gid, kind: 'chess', status: 'lobby', players: 1, max: 2 });
    expect((await call('uid-b', 'POST', `/games/${gid}/join`)).statusCode).toBe(204);
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(204);
    const g = (await call('uid-b', 'GET', `/games/${gid}`)).json();
    expect(g.roomId).toBeNull();
    expect(g.status).toBe('playing');
    expect((await call('uid-h', 'POST', `/games/${gid}/cancel`)).statusCode).toBe(204);
    expect((await call('uid-b', 'GET', '/games')).json().games).toHaveLength(0);
  });
  it('room-bound games still work and are not listed publicly', async () => {
    const rid = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة الألعاب' })).json().id as string;
    await call('uid-h', 'POST', `/rooms/${rid}/join`);
    expect((await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).statusCode).toBe(201);
    expect((await call('uid-b', 'GET', '/games')).json().games).toHaveLength(0);
  });
});
