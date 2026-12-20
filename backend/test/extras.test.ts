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

d('extras: moments + tasks (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  const H = (u: string) => ({ authorization: `Bearer ${u}` });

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
    await pool.query('TRUNCATE moments, daily_task_claims');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });

  it('moments: add, list, delete', async () => {
    const a = await app.inject({ method: 'POST', url: '/v1/me/moments', headers: H('u1'), payload: { body: 'مرحبا' } });
    expect(a.statusCode).toBe(201);
    const l = await app.inject({ method: 'GET', url: '/v1/users/u1/moments', headers: H('u2') });
    expect(l.json().moments).toHaveLength(1);
    const bad = await app.inject({ method: 'POST', url: '/v1/me/moments', headers: H('u1'), payload: { body: '  ' } });
    expect(bad.statusCode).toBe(400);
    const del = await app.inject({ method: 'DELETE', url: `/v1/me/moments/${a.json().id}`, headers: H('u1') });
    expect(del.statusCode).toBe(204);
  });

  it('tasks: check-in claims once and credits the wallet', async () => {
    const t = await app.inject({ method: 'GET', url: '/v1/me/tasks', headers: H('u3') });
    expect(t.json().tasks.find((x: { id: string }) => x.id === 'checkin').done).toBe(true);
    const c = await app.inject({ method: 'POST', url: '/v1/me/tasks/checkin/claim', headers: H('u3') });
    expect(c.statusCode).toBe(200);
    expect(c.json().balance).toBe(50);
    const again = await app.inject({ method: 'POST', url: '/v1/me/tasks/checkin/claim', headers: H('u3') });
    expect(again.statusCode).toBe(409);
    const notDone = await app.inject({ method: 'POST', url: '/v1/me/tasks/gift/claim', headers: H('u3') });
    expect(notDone.statusCode).toBe(403);
  });
});
