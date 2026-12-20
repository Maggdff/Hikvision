import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import { EconomyService } from '../src/economy/service.js';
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

d('Greedy Cat with real wallet coins (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>; let eco: EconomyService;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 }); eco = new EconomyService(pool);
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const house = async () => Number((await pool.query(
    `SELECT COALESCE(SUM(CASE WHEN direction='credit' THEN amount ELSE -amount END),0) AS b FROM ledger_entries e JOIN ledger_accounts a ON a.id=e.account_id WHERE a.code='platform:games'`)).rows[0].b);

  it('bets settle through the ledger: wallet change = round delta, house mirrors it, zero-sum', async () => {
    await eco.grant('admin', 'uid-h', 1000, 'test grant', 'grant-key-h1');
    await eco.grant('admin', 'uid-b', 1000, 'test grant', 'grant-key-b1');
    const rid = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة القط' })).json().id as string;
    for (const u of ['uid-h', 'uid-b']) await call(u, 'POST', `/rooms/${rid}/join`);
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'cat' })).json().id as string;
    await call('uid-b', 'POST', `/games/${gid}/join`);
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(204);
    const act = (u: string, a: object) => call(u, 'POST', `/games/${gid}/action`, a);

    let g = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    expect(g.board.real).toBe(true);
    expect(g.board.players.find((p: any) => p.uid === 'uid-h').score).toBe(1000);

    expect((await act('uid-h', { type: 'bet', item: 1, amount: 500 })).statusCode).toBe(200);
    expect((await act('uid-h', { type: 'bet', item: 4, amount: 500 })).statusCode).toBe(200);
    expect((await act('uid-h', { type: 'bet', item: 0, amount: 10 })).statusCode).toBe(409); // يتجاوز الرصيد
    await act('uid-b', { type: 'bet', item: 2, amount: 100 });
    await act('uid-h', { type: 'ready' });
    await act('uid-b', { type: 'ready' }); // يحسم الجولة

    g = (await call('uid-h', 'GET', `/games/${gid}`)).json();
    const dh = g.board.last.deltas['uid-h'] as number, db = g.board.last.deltas['uid-b'] as number;
    expect(await eco.getBalance('uid-h')).toBe(1000 + dh);
    expect(await eco.getBalance('uid-b')).toBe(1000 + db);
    expect(await house()).toBe(-(dh + db)); // الدفتر متوازن: ما يربحه لاعب تدفعه المنصة/الخاسر
    expect(g.board.players.find((p: any) => p.uid === 'uid-h').score).toBe(1000 + dh);
  });

  it('a player with no coins cannot bet; round limit enforced', async () => {
    await eco.grant('admin', 'uid-h', 5000, 'test grant', 'grant-key-h2');
    const rid = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة القط' })).json().id as string;
    for (const u of ['uid-h', 'uid-z']) await call(u, 'POST', `/rooms/${rid}/join`);
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'cat' })).json().id as string;
    await call('uid-z', 'POST', `/games/${gid}/join`);
    await call('uid-h', 'POST', `/games/${gid}/start`);
    const act = (u: string, a: object) => call(u, 'POST', `/games/${gid}/action`, a);
    expect((await act('uid-z', { type: 'bet', item: 0, amount: 10 })).statusCode).toBe(409);
    for (let i = 0; i < 4; i++) expect((await act('uid-h', { type: 'bet', item: 0, amount: 500 })).statusCode).toBe(200);
    expect((await act('uid-h', { type: 'bet', item: 0, amount: 10 })).statusCode).toBe(409); // سقف 2000 للجولة
    expect(await eco.getBalance('uid-z')).toBe(0);
  });
});
