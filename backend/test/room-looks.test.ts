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

d('room looks, seat locks, profile stats (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); await (async () => { const z = new pg.Client({ connectionString: url }); await z.connect(); await z.query('ALTER TABLE rooms ALTER COLUMN seat_approval SET DEFAULT true'); await z.end(); })(); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE; TRUNCATE follows, profile_visits');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('new rooms get a built-in background and the list exposes themeId + seated', async () => {
    const room = (await call('uid-o', 'POST', '/rooms', { title: 'غرفة الاختبار' })).json();
    expect(room.themeId).toMatch(/^bg_/);
    const list = (await call('uid-x', 'GET', '/rooms')).json().rooms as any[];
    expect(list[0].themeId).toBe(room.themeId);
    expect(list[0].seated).toEqual([{ uid: 'uid-o', frame: null }]);
  });

  it('staff lock seats; locked seats are skipped on approval and shown in state', async () => {
    const id = (await call('uid-o', 'POST', '/rooms', { title: 'غرفة الاختبار' })).json().id as string;
    expect((await call('uid-m', 'POST', `/rooms/${id}/seats/1/lock`)).statusCode).toBe(403);
    expect((await call('uid-o', 'POST', `/rooms/${id}/seats/0/lock`)).statusCode).toBe(409);
    const r = await call('uid-o', 'POST', `/rooms/${id}/seats/1/lock`);
    expect(r.json().lockedSeats).toEqual([1]);
    await call('uid-m', 'POST', `/rooms/${id}/join`);
    const rq = (await call('uid-m', 'POST', `/rooms/${id}/seat-requests`)).json();
    const ok = (await call('uid-o', 'POST', `/rooms/${id}/seat-requests/${rq.id}/approve`)).json();
    expect(ok.seat).toBe(2);
    const st = (await call('uid-o', 'GET', `/rooms/${id}`)).json();
    expect(st.lockedSeats).toEqual([1]);
    expect((await call('uid-o', 'POST', `/rooms/${id}/seats/2/lock`)).statusCode).toBe(409);
    expect((await call('uid-o', 'POST', `/rooms/${id}/seats/1/unlock`)).json().lockedSeats).toEqual([]);
  });

  it('profile stats count visitors once, mutual friends, following and fans', async () => {
    await call('uid-a', 'PUT', '/follows/uid-b');
    await call('uid-b', 'PUT', '/follows/uid-a');
    await call('uid-c', 'PUT', '/follows/uid-a');
    await call('uid-b', 'GET', '/users/uid-a/stats');
    await call('uid-b', 'GET', '/users/uid-a/stats');
    const s = (await call('uid-c', 'GET', '/users/uid-a/stats')).json();
    expect(s).toEqual({ visitors: 2, friends: 1, following: 1, fans: 2 });
    const me = (await call('uid-a', 'GET', '/users/uid-a/stats')).json();
    expect(me.visitors).toBe(2);
  });

  it('a seated user can move to a free unlocked seat only', async () => {
    const id = (await call('uid-o', 'POST', `/rooms`, { title: 'غرفة الاختبار' })).json().id as string;
    await call('uid-m', 'POST', `/rooms/${id}/join`);
    const rq = (await call('uid-m', 'POST', `/rooms/${id}/seat-requests`)).json();
    await call('uid-o', 'POST', `/rooms/${id}/seat-requests/${rq.id}/approve`); // المقعد 1
    await call('uid-o', 'POST', `/rooms/${id}/seats/3/lock`);
    expect((await call('uid-m', 'POST', `/rooms/${id}/seat/move`, { seat: 3 })).statusCode).toBe(409);
    expect((await call('uid-m', 'POST', `/rooms/${id}/seat/move`, { seat: 0 })).statusCode).toBe(400);
    expect((await call('uid-m', 'POST', `/rooms/${id}/seat/move`, { seat: 5 })).json()).toEqual({ seat: 5 });
    expect((await call('uid-o', 'GET', `/rooms/${id}`)).json().seats.find((x: any) => x.uid === 'uid-m').seat).toBe(5);
    expect((await call('uid-o', 'POST', `/rooms/${id}/seat/move`, { seat: 2 })).statusCode).toBe(409);
    expect((await call('uid-x', 'POST', `/rooms/${id}/seat/move`, { seat: 2 })).statusCode).toBe(409);
  });
});
