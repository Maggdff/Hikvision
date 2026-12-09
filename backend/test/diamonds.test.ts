import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';
import type { PlayVerifier } from '../src/economy/diamonds.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;

class FakeVerifier implements TokenVerifier {
  async verify(token: string) {
    if (!token.startsWith('uid-')) throw new Error('bad token');
    return { uid: token };
  }
}
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant() {}
  async removeParticipant() {}
  async closeRoom() {}
}
const play: PlayVerifier = {
  async verify(_p, token) { return { ok: token.startsWith('valid-'), orderId: 'GPA.1' }; },
};

d('diamonds + recharge (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  let seq = 0;
  let fan = '', host = '';

  beforeAll(async () => {
    const admin = new pg.Client({ connectionString: url });
    await admin.connect();
    await admin.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
    await admin.end();
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url, max: 20 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(() => {
    seq++;
    fan = `uid-fan${seq}`;
    host = `uid-host${seq}`;
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['uid-admin'], playVerifier: play });
  });

  let n = 0;
  const key = () => `key-${Date.now()}-${n++}-abcdefgh`;
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object, k?: string) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}`, ...(k ? { 'idempotency-key': k } : {}) }, payload: body });

  async function giftTo(amountGift = 'coffee') {
    await call('uid-admin', 'POST', '/admin/grants', { uid: fan, amount: 1000, reason: 'اختبار منحة' }, key());
    const id = (await call(host, 'POST', '/rooms', { title: 'غرفة' })).json().id as string;
    await call(fan, 'POST', `/rooms/${id}/join`);
    const r = await call(fan, 'POST', `/rooms/${id}/gifts`, { giftId: amountGift, recipientUid: host }, key());
    expect(r.statusCode).toBe(200);
  }

  it('recipient earns diamonds from gifts and can withdraw them to coins', async () => {
    await giftTo(); // coffee = 100 coins
    const b = (await call(host, 'GET', '/diamonds')).json();
    expect(b.balance).toBe(Math.floor(100 * b.earnRate));
    const k = key();
    const w = await call(host, 'POST', '/diamonds/withdraw', { amount: b.balance }, k);
    expect(w.statusCode).toBe(200);
    expect(w.json().coins).toBe(Math.floor(b.balance * b.coinsPerDiamond));
    expect(w.json().diamondBalance).toBe(0);
    expect((await call(host, 'GET', '/wallet')).json().balance).toBe(w.json().coins);
    // نفس المفتاح: لا سحب ثانٍ
    const again = await call(host, 'POST', '/diamonds/withdraw', { amount: b.balance }, k);
    expect(again.json().replayed).toBe(true);
    expect((await call(host, 'GET', '/wallet')).json().balance).toBe(w.json().coins);
    const s = await pool.query(`SELECT COALESCE(SUM(amount) FILTER (WHERE direction='debit'),0) AS d, COALESCE(SUM(amount) FILTER (WHERE direction='credit'),0) AS c FROM ledger_entries`);
    expect(s.rows[0].d).toBe(s.rows[0].c);
  });

  it('cannot withdraw more than the diamond balance', async () => {
    await giftTo();
    const b = (await call(host, 'GET', '/diamonds')).json().balance as number;
    const r = await call(host, 'POST', '/diamonds/withdraw', { amount: b + 1 }, key());
    expect(r.statusCode).toBe(402);
    expect(r.json().error).toBe('insufficient_diamonds');
    expect((await call(host, 'POST', '/diamonds/withdraw', { amount: 0 }, key())).statusCode).toBe(400);
  });

  it('parallel withdrawals never overdraw', async () => {
    await giftTo();
    const b = (await call(host, 'GET', '/diamonds')).json().balance as number;
    const rs = await Promise.all(Array.from({ length: 6 }, () => call(host, 'POST', '/diamonds/withdraw', { amount: b }, key())));
    expect(rs.filter((r) => r.statusCode === 200).length).toBe(1);
    expect((await call(host, 'GET', '/diamonds')).json().balance).toBe(0);
  });

  it('lists packages and redeems a verified Google Play purchase exactly once', async () => {
    const pk = (await call(fan, 'GET', '/recharge/packages')).json().packages as { productId: string; coins: number }[];
    expect(pk.length).toBeGreaterThanOrEqual(6);
    const p = pk[0];
    const token = `valid-${seq}-abcdefghijkl`;
    const r = await call(fan, 'POST', '/recharge/google', { productId: p.productId, purchaseToken: token });
    expect(r.statusCode).toBe(200);
    expect(r.json().balance).toBe(p.coins);
    const again = await call(fan, 'POST', '/recharge/google', { productId: p.productId, purchaseToken: token });
    expect(again.json().replayed).toBe(true);
    expect(again.json().balance).toBe(p.coins);
    // مستخدم آخر لا يستطيع استخدام نفس الرمز
    const other = await call(host, 'POST', '/recharge/google', { productId: p.productId, purchaseToken: token });
    expect(other.statusCode).toBe(409);
  });

  it('rejects invalid purchases and unknown packages', async () => {
    const bad = await call(fan, 'POST', '/recharge/google', { productId: 'coins_3', purchaseToken: 'forged-token-1234567' });
    expect(bad.statusCode).toBe(402);
    const unk = await call(fan, 'POST', '/recharge/google', { productId: 'nope', purchaseToken: 'valid-token-1234567' });
    expect(unk.statusCode).toBe(404);
    expect((await call(fan, 'GET', '/wallet')).json().balance).toBe(0);
  });

  it('billing is disabled (503) when no verifier is configured', async () => {
    const a2 = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
    const r = await a2.inject({ method: 'POST', url: '/v1/recharge/google', headers: { authorization: `Bearer ${fan}` }, payload: { productId: 'coins_3', purchaseToken: 'valid-token-1234567' } });
    expect(r.statusCode).toBe(503);
    await a2.close();
  });
});
