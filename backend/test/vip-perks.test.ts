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
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant() {}
  async removeParticipant() {}
  async closeRoom() {}
}

d('VIP perks take effect (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE; TRUNCATE user_vip');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['admin'] });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT', path: string, body?: object, key?: string) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}`, ...(key ? { 'idempotency-key': key } : {}) }, payload: body });
  const makeVip = (uid: string, level = 1) =>
    pool.query(`INSERT INTO user_vip(uid, level, expires_at) VALUES ($1,$2, now() + interval '30 days') ON CONFLICT (uid) DO UPDATE SET level = $2, expires_at = now() + interval '30 days'`, [uid, level]);
  const mk = async (owner: string) => (await call(owner, 'POST', '/rooms', { title: 'غرفة ' + owner })).json().id as string;

  it('kick/ban immunity protects VIP; non-VIP is kickable', async () => {
    const room = await mk('own');
    await makeVip('vipguy');
    await call('vipguy', 'POST', `/rooms/${room}/join`);
    await call('plain', 'POST', `/rooms/${room}/join`);
    expect((await call('own', 'POST', `/rooms/${room}/members/vipguy/kick`)).statusCode).toBe(403);
    expect((await call('own', 'POST', `/rooms/${room}/members/plain/kick`)).statusCode).toBe(200);
  });

  it('kick_users lets a VIP remove a regular member but not a moderator', async () => {
    const room = await mk('own2');
    await pool.query(`UPDATE vip_levels SET active = true, price_coins = 5 WHERE level = 3`);
    await pool.query(`INSERT INTO vip_level_perks(level, perk_key) VALUES (3, 'kick_users') ON CONFLICT DO NOTHING`);
    await makeVip('boss', 3);
    await call('boss', 'POST', `/rooms/${room}/join`);
    await call('victim', 'POST', `/rooms/${room}/join`);
    expect((await call('boss', 'POST', `/rooms/${room}/members/victim/kick`)).statusCode).toBe(200);
    expect((await call('boss', 'POST', `/rooms/${room}/members/own2/kick`)).statusCode).toBe(403);
  });

  it('entry announcements: mystery for elite, named for entry effects, none for plain', async () => {
    const room = await mk('own3');
    await makeVip('elite');
    await call('elite', 'POST', `/rooms/${room}/join`);
    await call('plain2', 'POST', `/rooms/${room}/join`);
    const msgs = (await call('own3', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string; uid: string; meta: { mystery?: boolean } }[];
    const entries = msgs.filter((m) => m.kind === 'entry');
    expect(entries).toHaveLength(1);
    expect(entries[0]!.meta.mystery).toBe(true);
    expect(entries[0]!.uid).toBe('mystery');
  });

  it('exclusive emoji and exclusive gifts require VIP', async () => {
    const room = await mk('own4');
    await call('fan', 'POST', `/rooms/${room}/join`);
    expect((await call('fan', 'POST', `/rooms/${room}/messages`, { body: '👑' })).statusCode).toBe(403);
    await makeVip('fan');
    expect((await call('fan', 'POST', `/rooms/${room}/messages`, { body: '👑' })).statusCode).toBe(201);
    await pool.query(`INSERT INTO gifts(id,name_ar,name_en,price_coins,tier,active,sort_order,min_vip) VALUES ('vg','ح','vg',5,'small',true,0,2) ON CONFLICT DO NOTHING`);
    await call('admin', 'POST', '/admin/grants', { uid: 'fan', amount: 100, reason: 'اختبار' }, 'grant-fan-0001');
    await call('own4', 'POST', `/rooms/${room}/seat-requests`);
    const g = await call('fan', 'POST', `/rooms/${room}/gifts`, { giftId: 'vg', recipientUid: 'own4' }, 'gift-key-0001');
    expect(g.statusCode).toBe(403); // مستوى 1 < 2
  });

  it('hide_visits skips the visit record; styles + name color work', async () => {
    await makeVip('ghost');
    await call('ghost', 'GET', '/users/target/stats');
    expect((await pool.query(`SELECT 1 FROM profile_visits WHERE visitor_uid = 'ghost'`)).rowCount).toBe(0);
    await call('norm', 'GET', '/users/target/stats');
    expect((await pool.query(`SELECT 1 FROM profile_visits WHERE visitor_uid = 'norm'`)).rowCount).toBe(1);

    expect((await call('norm', 'PUT', '/me/vip-style', { nameColor: '#FF0000' })).statusCode).toBe(403);
    expect((await call('ghost', 'PUT', '/me/vip-style', { nameColor: '#FF0000' })).statusCode).toBe(204);
    expect((await call('ghost', 'PUT', '/me/vip-style', { nameColor: 'red' })).statusCode).toBe(400);
    const st = (await call('norm', 'GET', '/vip/styles?uids=ghost,norm')).json().styles;
    expect(st.ghost.nameColor).toBe('#FF0000');
    expect(st.ghost.perks).toContain('vip_icon');
    expect(st.norm).toBeUndefined();
  });
});
