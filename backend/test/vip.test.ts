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

d('VIP membership (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  const call = (method: 'GET' | 'POST' | 'PUT', path: string, uid: string, payload?: object, key?: string) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}`, ...(key ? { 'idempotency-key': key } : {}) }, payload });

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
    await pool.query('TRUNCATE user_vip');
    await pool.query('UPDATE vip_levels SET active = false, price_coins = NULL WHERE level > 2');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['admin'] });
  });

  const fund = (uid: string, n: number, k: string) => call('POST', '/admin/grants', 'admin', { uid, amount: n, reason: 'اختبار' }, k);

  it('catalog lists 12 levels with DB-driven perks', async () => {
    const r = await call('GET', '/vip', 'u1');
    expect(r.statusCode).toBe(200);
    const j = r.json();
    expect(j.levels).toHaveLength(12);
    expect(j.levels[0].priceCoins).toBe(40000);
    expect(j.levels[0].perks.find((p: { key: string }) => p.key === 'follow_bonus').title).toContain('140%');
    expect(j.levels[5].active).toBe(false);
  });

  it('buy debits the wallet once (idempotent), then renews', async () => {
    await fund('b1', 100000, 'fund-b1-0001');
    const a = await call('POST', '/vip/1/buy', 'b1', {}, 'buy-key-0001');
    expect(a.statusCode).toBe(200);
    expect(a.json().balance).toBe(60000);
    const replay = await call('POST', '/vip/1/buy', 'b1', {}, 'buy-key-0001');
    expect(replay.json().balance).toBe(60000);
    const w = await call('GET', '/wallet', 'b1');
    expect(w.json().balance).toBe(60000);
    const mine = (await call('GET', '/vip', 'b1')).json().mine;
    expect(mine.level).toBe(1);
    const me = (await call('GET', '/me', 'b1')).json();
    expect(me.vip).toBe(1);
  });

  it('rejects insufficient funds, unavailable level, downgrade', async () => {
    const poor = await call('POST', '/vip/1/buy', 'poor', {}, 'buy-key-0002');
    expect(poor.statusCode).toBe(402);
    const na = await call('POST', '/vip/5/buy', 'poor', {}, 'buy-key-0003');
    expect(na.statusCode).toBe(409);
    await fund('rich', 300000, 'fund-rich-001');
    expect((await call('POST', '/vip/2/buy', 'rich', {}, 'buy-key-0004')).statusCode).toBe(200);
    const down = await call('POST', '/vip/1/buy', 'rich', {}, 'buy-key-0005');
    expect(down.statusCode).toBe(409);
    expect((await call('GET', '/wallet', 'rich')).json().balance).toBe(140000);
  });

  it('sending: payer is debited, recipient gets VIP', async () => {
    await fund('payer', 50000, 'fund-payer-01');
    const r = await call('POST', '/vip/1/buy', 'payer', { toUid: 'friend' }, 'buy-key-0006');
    expect(r.statusCode).toBe(200);
    expect((await call('GET', '/vip', 'friend')).json().mine.level).toBe(1);
    expect((await call('GET', '/wallet', 'payer')).json().balance).toBe(10000);
  });

  it('admin config: only admins; activation needs a price', async () => {
    expect((await call('PUT', '/admin/vip/3', 'u1', { priceCoins: 5, active: true })).statusCode).toBe(403);
    expect((await call('PUT', '/admin/vip/3', 'admin', { priceCoins: null, active: true })).statusCode).toBe(400);
    expect((await call('PUT', '/admin/vip/3', 'admin', { priceCoins: 400000, active: true })).statusCode).toBe(204);
    expect((await call('PUT', '/admin/vip/3/perks', 'admin', { perks: [{ key: 'vip_icon' }] })).statusCode).toBe(204);
    expect((await call('PUT', '/admin/vip/3/perks', 'admin', { perks: [{ key: 'nope' }] })).statusCode).toBe(400);
    const l3 = (await call('GET', '/vip', 'u1')).json().levels[2];
    expect(l3.priceCoins).toBe(400000);
    expect(l3.perks).toHaveLength(1);
  });
});
