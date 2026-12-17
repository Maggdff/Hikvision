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
  async setCanPublish() {}
  async muteParticipant() {}
  async removeParticipant() {}
  async closeRoom() {}
}

d('growth: events, badges, host center (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE events, follows, invites');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['admin'] });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const hr = (h: number) => new Date(Date.now() + h * 3600_000).toISOString();

  it('events: admin-only create/delete; list hides ended and flags live', async () => {
    expect((await call('u', 'POST', '/admin/events', { title: 'x1', startsAt: hr(1), endsAt: hr(2) })).statusCode).toBe(403);
    expect((await call('admin', 'POST', '/admin/events', { title: 'x', startsAt: hr(1), endsAt: hr(2) })).statusCode).toBe(400);
    expect((await call('admin', 'POST', '/admin/events', { title: 'خطأ', startsAt: hr(2), endsAt: hr(1) })).statusCode).toBe(400);
    const live = (await call('admin', 'POST', '/admin/events', { title: 'جارية', startsAt: hr(-1), endsAt: hr(1) })).json();
    await call('admin', 'POST', '/admin/events', { title: 'قادمة', startsAt: hr(5), endsAt: hr(6) });
    await call('admin', 'POST', '/admin/events', { title: 'منتهية', startsAt: hr(-3), endsAt: hr(-2) });
    const list = (await call('u', 'GET', '/events')).json().events as { title: string; live: boolean }[];
    expect(list.map((e) => e.title)).toEqual(['جارية', 'قادمة']);
    expect(list[0].live).toBe(true);
    expect((await call('admin', 'DELETE', `/admin/events/${live.id}`)).statusCode).toBe(204);
    expect((await call('admin', 'DELETE', `/admin/events/${live.id}`)).statusCode).toBe(404);
  });

  it('badges and host center reflect real data', async () => {
    const earned = async (u: string) => ((await call(u, 'GET', `/users/${u}/badges`)).json().badges as { id: string; earned: boolean }[]).filter((b) => b.earned).map((b) => b.id);
    expect(await earned('p')).toEqual([]);
    const r = await call('p', 'POST', '/rooms', { title: 'غرفتي', maxSeats: 8 });
    expect(r.statusCode).toBeLessThan(300);
    expect(await earned('p')).toContain('host');
    const h = (await call('p', 'GET', '/me/host-center')).json();
    expect(h.rooms).toBe(1);
    expect(h.daily).toHaveLength(7);
    expect(h.coins7d).toBe(0);
  });

  it('push token: stored once per token and moves with the latest user', async () => {
    const tok = 'fcm_token_abcdefghijklmnopqrstuvwxyz';
    expect((await call('u1', 'PUT', '/me/push-token', { token: 'short' })).statusCode).toBe(400);
    expect((await call('u1', 'PUT', '/me/push-token', { token: tok })).statusCode).toBe(204);
    expect((await call('u2', 'PUT', '/me/push-token', { token: tok })).statusCode).toBe(204);
    const r = await pool.query('SELECT uid FROM push_tokens WHERE token = $1', [tok]);
    expect(r.rows).toEqual([{ uid: 'u2' }]);
  });
});
