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

d('direct messages (Postgres)', () => {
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
    await pool.query('TRUNCATE dm_messages, dm_reads, dm_blocks');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });

  const call = (uid: string, method: 'GET' | 'POST' | 'PUT' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('sends, lists in order, tracks unread and marks read on open', async () => {
    expect((await call('uid-a', 'POST', '/dm/uid-b', { body: 'مرحبا' })).statusCode).toBe(201);
    expect((await call('uid-a', 'POST', '/dm/uid-b', { body: 'كيف حالك' })).statusCode).toBe(201);
    const tb = (await call('uid-b', 'GET', '/dm')).json().threads;
    expect(tb).toHaveLength(1);
    expect(tb[0]).toMatchObject({ peerUid: 'uid-a', lastBody: 'كيف حالك', unread: 2 });
    expect((await call('uid-b', 'GET', '/dm/unread')).json().unread).toBe(2);
    // المرسل لا يرى رسائله غير مقروءة
    expect((await call('uid-a', 'GET', '/dm')).json().threads[0].unread).toBe(0);
    const msgs = (await call('uid-b', 'GET', '/dm/uid-a')).json().messages;
    expect(msgs.map((m: { body: string }) => m.body)).toEqual(['مرحبا', 'كيف حالك']);
    expect((await call('uid-b', 'GET', '/dm/unread')).json().unread).toBe(0);
    const after = (await call('uid-b', 'GET', `/dm/uid-a?after=${msgs[1].id}`)).json().messages;
    expect(after).toHaveLength(0);
  });

  it('validates body, forbids self-messaging, rate-limits', async () => {
    expect((await call('uid-a', 'POST', '/dm/uid-a', { body: 'x' })).statusCode).toBe(400);
    expect((await call('uid-a', 'POST', '/dm/uid-b', { body: '   ' })).statusCode).toBe(400);
    expect((await call('uid-a', 'POST', '/dm/uid-b', { body: 'ص'.repeat(501) })).statusCode).toBe(400);
    for (let i = 0; i < 8; i++) expect((await call('uid-a', 'POST', '/dm/uid-b', { body: `m${i}` })).statusCode).toBe(201);
    const r = await call('uid-a', 'POST', '/dm/uid-b', { body: 'زيادة' });
    expect(r.statusCode).toBe(429);
  });

  it('blocking stops messages both ways; unblock restores', async () => {
    expect((await call('uid-b', 'PUT', '/dm-blocks/uid-a')).statusCode).toBe(204);
    const r = await call('uid-a', 'POST', '/dm/uid-b', { body: 'مرحبا' });
    expect(r.statusCode).toBe(403);
    expect(r.json().error).toBe('dm_blocked');
    expect((await call('uid-b', 'POST', '/dm/uid-a', { body: 'مرحبا' })).statusCode).toBe(403);
    expect((await call('uid-b', 'DELETE', '/dm-blocks/uid-a')).statusCode).toBe(204);
    expect((await call('uid-a', 'POST', '/dm/uid-b', { body: 'مرحبا' })).statusCode).toBe(201);
  });

  it('conversations are private to the two users', async () => {
    await call('uid-a', 'POST', '/dm/uid-b', { body: 'سر' });
    expect((await call('uid-c', 'GET', '/dm/uid-a')).json().messages).toHaveLength(0);
    expect((await call('uid-c', 'GET', '/dm')).json().threads).toHaveLength(0);
  });
});
