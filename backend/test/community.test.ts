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

d('community: families, invites, friend requests (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE families CASCADE; TRUNCATE invites, invite_codes, follows');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['admin'] });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('family lifecycle: create, join, roles, kick, owner leaves → ownership moves', async () => {
    const c = await call('o1', 'POST', '/families', { name: 'النخبة', emblem: '🦅', description: 'عائلة' });
    expect(c.statusCode).toBe(201);
    const id = c.json().id as string;
    expect((await call('o1', 'POST', '/families', { name: 'ثانية' })).statusCode).toBe(409); // عائلة واحدة
    expect((await call('x', 'POST', '/families', { name: 'النخبة' })).statusCode).toBe(409); // الاسم محجوز
    expect((await call('m1', 'POST', `/families/${id}/join`)).statusCode).toBe(204);
    expect((await call('m2', 'POST', `/families/${id}/join`)).statusCode).toBe(204);
    expect((await call('m1', 'POST', `/families/${id}/join`)).statusCode).toBe(409);
    const g = (await call('x', 'GET', `/families/${id}`)).json();
    expect(g.members).toHaveLength(3);
    expect((await call('m1', 'PUT', '/me/family/members/m2/role', { role: 'admin' })).statusCode).toBe(403); // للمالك فقط
    expect((await call('o1', 'PUT', '/me/family/members/m1/role', { role: 'admin' })).statusCode).toBe(204);
    expect((await call('m2', 'DELETE', '/me/family/members/m1')).statusCode).toBe(403); // عضو عادي
    expect((await call('m1', 'DELETE', '/me/family/members/m2')).statusCode).toBe(204);
    expect((await call('m1', 'DELETE', '/me/family/members/o1')).statusCode).toBe(403); // لا يُطرد المالك
    expect((await call('o1', 'POST', '/me/family/leave')).statusCode).toBe(204);
    const mine = (await call('m1', 'GET', '/me/family')).json().family;
    expect(mine.role).toBe('owner');
    expect((await call('m1', 'GET', '/users/m1/family')).json().family.name).toBe('النخبة');
    expect((await call('m1', 'GET', '/families?q=نخ')).json().families).toHaveLength(1);
    expect((await call('m1', 'POST', '/me/family/leave')).statusCode).toBe(204);
    expect((await call('x', 'GET', `/families/${id}`)).statusCode).toBe(404); // حُذفت لأنها فرغت
  });

  it('invites: one-time redeem credits both through the ledger', async () => {
    const info = (await call('inv', 'GET', '/me/invite')).json();
    expect(info.code).toMatch(/^[A-Z0-9]{5,10}$/);
    expect((await call('inv', 'GET', '/me/invite')).json().code).toBe(info.code); // ثابت
    expect((await call('inv', 'POST', '/me/invite/redeem', { code: info.code })).statusCode).toBe(400); // نفسه
    expect((await call('new1', 'POST', '/me/invite/redeem', { code: 'ZZZZZZZ' })).statusCode).toBe(404);
    const ok = await call('new1', 'POST', '/me/invite/redeem', { code: info.code });
    expect(ok.statusCode).toBe(200);
    expect((await call('new1', 'POST', '/me/invite/redeem', { code: info.code })).statusCode).toBe(409);
    expect((await call('inv', 'GET', '/wallet')).json().balance).toBe(500);
    expect((await call('new1', 'GET', '/wallet')).json().balance).toBe(200);
    const after = (await call('inv', 'GET', '/me/invite')).json();
    expect(after.invited).toBe(1);
    expect(after.earned).toBe(500);
  });

  it('friend requests: followers I do not follow back; threads carry friend flag', async () => {
    await call('a', 'PUT', '/follows/me');
    await call('b', 'PUT', '/follows/me');
    await call('me', 'PUT', '/follows/b');
    const fr = (await call('me', 'GET', '/me/friend-requests')).json().uids as string[];
    expect(fr).toEqual(['a']);
    await call('b', 'POST', '/dm/me', { body: 'hi' });
    await call('a', 'POST', '/dm/me', { body: 'hello' });
    const th = (await call('me', 'GET', '/dm')).json().threads as { peerUid: string; friend: boolean }[];
    expect(th.find((t) => t.peerUid === 'b')!.friend).toBe(true);
    expect(th.find((t) => t.peerUid === 'a')!.friend).toBe(false);
  });
});
