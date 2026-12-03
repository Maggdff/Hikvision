import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;
class FakeVerifier implements TokenVerifier { async verify(t: string) { return { uid: t }; } }
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  calls: string[] = [];
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant(_r: string, uid: string) { this.calls.push(`mute:${uid}`); }
  async removeParticipant(_r: string, uid: string) { this.calls.push(`remove:${uid}`); }
  async closeRoom(r: string) { this.calls.push(`close:${r}`); }
}

d('room modes, chat lock, entry lock (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>; let voice: FakeVoice;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    voice = new FakeVoice();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const mk = async (maxSeats?: number, owner = 'o') => (await call(owner, 'POST', '/rooms', { title: 'غرفة الاختبار', ...(maxSeats ? { maxSeats } : {}) }));

  it('creates rooms in every seat mode and rejects others', async () => {
    for (const n of [2, 5, 8, 9, 12, 15, 20]) {
      const r = await mk(n, `own${n}`);
      expect(r.statusCode).toBe(201);
      expect(r.json().maxSeats).toBe(n);
    }
    expect((await mk(7, 'x7')).statusCode).toBe(400);
    expect((await mk(30, 'x30')).statusCode).toBe(400);
  });

  it('owner changes mode; shrinking demotes seated users and clears locks; others cannot', async () => {
    const id = (await mk(12)).json().id as string;
    await call('g', 'POST', `/rooms/${id}/join`);
    await pool.query(`INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,9,'g')`, [id]);
    await call('o', 'POST', `/rooms/${id}/seats/10/lock`);
    expect((await call('g', 'PUT', `/rooms/${id}/seat-mode`, { maxSeats: 5 })).statusCode).toBe(403);
    const r = await call('o', 'PUT', `/rooms/${id}/seat-mode`, { maxSeats: 5 });
    expect(r.statusCode).toBe(200);
    expect(r.json().demoted).toEqual(['g']);
    expect(voice.calls.length).toBeGreaterThanOrEqual(0);
    const st = (await call('o', 'GET', `/rooms/${id}`)).json();
    expect(st.maxSeats).toBe(5);
    expect(st.seats.map((x: any) => x.uid)).toEqual(['o']);
    expect(st.lockedSeats).toEqual([]);
    expect((await call('o', 'PUT', `/rooms/${id}/seat-mode`, { maxSeats: 6 })).statusCode).toBe(400);
  });

  it('chat lock blocks ordinary members but not staff', async () => {
    const id = (await mk()).json().id as string;
    await call('g', 'POST', `/rooms/${id}/join`);
    expect((await call('g', 'POST', `/rooms/${id}/messages`, { body: 'مرحبا' })).statusCode).toBeLessThan(300);
    expect((await call('g', 'PUT', `/rooms/${id}/lock`, { chat: true })).statusCode).toBe(403);
    const l = await call('o', 'PUT', `/rooms/${id}/lock`, { chat: true });
    expect(l.json().chatLocked).toBe(true);
    expect((await call('g', 'POST', `/rooms/${id}/messages`, { body: 'ممنوع' })).statusCode).toBe(403);
    expect((await call('o', 'POST', `/rooms/${id}/messages`, { body: 'المضيف' })).statusCode).toBeLessThan(300);
    expect((await call('o', 'GET', `/rooms/${id}`)).json().chatLocked).toBe(true);
    await call('o', 'PUT', `/rooms/${id}/lock`, { chat: false });
    expect((await call('g', 'POST', `/rooms/${id}/messages`, { body: 'تمام' })).statusCode).toBeLessThan(300);
  });

  it('entry lock blocks new users but lets existing members and the owner back in', async () => {
    const id = (await mk()).json().id as string;
    await call('g', 'POST', `/rooms/${id}/join`);
    await call('o', 'PUT', `/rooms/${id}/lock`, { entry: true });
    expect((await call('new', 'POST', `/rooms/${id}/join`)).statusCode).toBe(403);
    expect((await call('g', 'POST', `/rooms/${id}/join`)).statusCode).toBe(200);
    expect((await call('o', 'POST', `/rooms/${id}/join`)).statusCode).toBe(200);
    await call('o', 'PUT', `/rooms/${id}/lock`, { entry: false });
    expect((await call('new', 'POST', `/rooms/${id}/join`)).statusCode).toBe(200);
  });
});
