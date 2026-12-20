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
  calls: string[] = [];
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant(_r: string, uid: string) { this.calls.push(`mute:${uid}`); }
  async removeParticipant(_r: string, uid: string) { this.calls.push(`remove:${uid}`); }
  async closeRoom(r: string) { this.calls.push(`close:${r}`); }
}

d('PK between two rooms (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const mk = async (owner: string, pw?: string) => (await call(owner, 'POST', '/rooms', { title: 'غرفة ' + owner, ...(pw ? { password: pw } : {}) })).json().id as string;
  const gift = (room: string, to: string, coins: number, ago = 0) =>
    pool.query(`INSERT INTO ledger_transactions(idempotency_key, type) VALUES ($1,'gift_sent') RETURNING id`, [`k${Math.random()}`]).then((r) =>
      pool.query(`INSERT INTO gifts(id,name_ar,name_en,price_coins,tier,active,sort_order) VALUES ('tg','ه','g',1,'small',true,0) ON CONFLICT DO NOTHING`).then(() =>
        pool.query(`INSERT INTO room_gifts(room_id,sender_uid,recipient_uid,gift_id,price_coins,ledger_tx_id,created_at) VALUES ($1,'s',$2,'tg',$3,$4, now() - make_interval(secs => $5))`, [room, to, coins, r.rows[0].id, ago])));

  it('invite → accept → scores only count gifts inside the window → ends with a winner', async () => {
    const a = await mk('A'), b = await mk('B');
    expect((await call('B', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 5 })).statusCode).toBe(403);
    const inv = await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 5 });
    expect(inv.statusCode).toBe(201);
    const id = inv.json().id as string;
    expect((await call('B', 'GET', `/rooms/${b}`)).json().pk.status).toBe('pending');
    expect((await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 5 })).statusCode).toBe(409);
    expect((await call('A', 'POST', `/rooms/${a}/pk/${id}/accept`)).statusCode).toBe(409); // المرسِل لا يقبل
    expect((await call('B', 'POST', `/rooms/${b}/pk/${id}/accept`)).statusCode).toBe(200);
    await gift(a, 'A', 100, 3600); // قبل التحدي: لا يُحسب
    await gift(a, 'A', 50);
    await gift(b, 'B', 20);
    const sa = (await call('A', 'GET', `/rooms/${a}`)).json().pk;
    expect(sa.status).toBe('active');
    expect([sa.mine, sa.theirs]).toEqual([50, 20]);
    const sb = (await call('B', 'GET', `/rooms/${b}`)).json().pk;
    expect([sb.mine, sb.theirs]).toEqual([20, 50]);
    await pool.query(`UPDATE room_gifts SET created_at = now() - interval '30 seconds' WHERE created_at > now() - interval '10 minutes' AND price_coins < 100`);
    await pool.query(`UPDATE room_pk SET ends_at = now() - interval '1 second', started_at = now() - interval '5 minutes' WHERE id = $1`, [id]);
    const ea = (await call('A', 'GET', `/rooms/${a}`)).json().pk;
    expect(ea.status).toBe('ended');
    expect(ea.result).toBe('win');
    expect((await call('B', 'GET', `/rooms/${b}`)).json().pk.result).toBe('lose');
  });

  it('decline, private targets, bad durations, and early cancel', async () => {
    const a = await mk('A'), b = await mk('B'), p = await mk('P', '123456');
    expect((await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: p, minutes: 5 })).statusCode).toBe(403);
    expect((await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 7 })).statusCode).toBe(400);
    const id = (await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 3 })).json().id as string;
    expect((await call('B', 'POST', `/rooms/${b}/pk/${id}/decline`)).statusCode).toBe(200);
    expect((await call('A', 'GET', `/rooms/${a}`)).json().pk).toBeNull();
    const id2 = (await call('A', 'POST', `/rooms/${a}/pk`, { targetRoomId: b, minutes: 3 })).json().id as string;
    await call('B', 'POST', `/rooms/${b}/pk/${id2}/accept`);
    expect((await call('A', 'POST', `/rooms/${a}/pk/${id2}/cancel`)).statusCode).toBe(200);
    expect((await call('A', 'GET', `/rooms/${a}`)).json().pk.status).toBe('ended');
  });
});
