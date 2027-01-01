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

  it('protects against moderators and members but leaves room owners in control', async () => {
    const room = await mk('host');
    await makeVip('protected');
    await makeVip('member');
    await call('protected','POST',`/rooms/${room}/join`);
    await call('member','POST',`/rooms/${room}/join`);
    expect((await call('host','PUT',`/rooms/${room}/moderators/mod`)).statusCode).toBe(204);
    const kick = (who:string, ban:boolean) => call(who,'POST',`/rooms/${room}/members/protected/kick`,{ban});
    for (const who of ['mod','member']) {
      expect((await kick(who,false)).statusCode).toBe(403);
      expect((await kick(who,true)).statusCode).toBe(403);
    }
    expect((await kick('host',true)).statusCode).toBe(200);
  });
  it('applies media, frame and stealth permissions only while enabled', async () => {
    const update = (perks:object[])=>call('admin','PUT','/admin/vip/11/perks',{perks});
    const style = async () => (await call('u','GET','/vip/styles?uids=eleven')).json().styles.eleven;
    await makeVip('eleven',11);
    const animation='https://example.org/effect.svga?v=2';
    expect((await update([{key:'colored_name',value:'a.svga'}])).statusCode).toBe(400);
    expect((await update([{key:'colored_nick',value:'https://example.org/theme.js'}])).statusCode).toBe(400);
    expect((await update([{key:'colored_name',value:animation},{key:'profile_decor',value:animation}])).statusCode).toBe(204);
    expect((await style()).media).toEqual({colored_name:animation,profile_decor:animation});
    const image='https://example.org/royal/gold-bubble.webp';
    expect((await update([{key:'exclusive_bubble',value:'http://example.org/a.webp'}])).statusCode).toBe(400);
    expect((await update([{key:'exclusive_bubble',value:image},{key:'invisible'},{key:'premium_profile'}])).statusCode).toBe(204);
    await call('eleven','PUT','/me/vip-style',{entryMode:'invisible'});
    expect(await style()).toMatchObject({media:{exclusive_bubble:image},entryMode:'invisible',framePreset:11});
    await update([]);
    expect(await style()).toMatchObject({media:{},entryMode:null,framePreset:null,perks:[]});
  });

  it('owner moderation overrides social VIP immunity', async () => {
    const room = await mk('own');
    await makeVip('vipguy');
    await call('vipguy', 'POST', `/rooms/${room}/join`);
    await call('plain', 'POST', `/rooms/${room}/join`);
    expect((await call('own', 'POST', `/rooms/${room}/members/vipguy/kick`)).statusCode).toBe(200);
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
    const joins = await Promise.all([1, 2].map(() => call('elite', 'POST', `/rooms/${room}/join`)));
    const ids = joins.map(result => result.json().entryMessageId);
    expect(ids).toEqual(expect.arrayContaining([null, expect.any(Number)]));
    await call('plain2', 'POST', `/rooms/${room}/join`);
    let msgs = (await call('own3', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string; uid: string; meta: { mystery?: boolean } }[];
    let entries = msgs.filter((m) => m.kind === 'entry');
    expect(entries).toHaveLength(1); // الافتراضي: إعلان باسمه (مؤثرات الدخول)
    expect(entries[0]!.uid).toBe('elite');
    expect(entries[0]!.meta).toMatchObject({carPreset: 1, carUrl: null,bannerLevel:1});
    expect((await call('plain2', 'PUT', '/me/vip-style', { entryMode: 'mystery' })).statusCode).toBe(403);
    expect((await call('elite', 'PUT', '/me/vip-style', { entryMode: 'mystery' })).statusCode).toBe(204);
    await pool.query(`DELETE FROM room_presence WHERE uid = 'elite'`);
    await call('elite', 'POST', `/rooms/${room}/join`);
    msgs = (await call('own3', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string; uid: string; meta: { mystery?: boolean } }[];
    entries = msgs.filter((m) => m.kind === 'entry');
    expect(entries.at(-1)!.meta.mystery).toBe(true);
    expect(entries.at(-1)!.uid).toBe('mystery');
    expect(entries.at(-1)!.meta).toMatchObject({carPreset: null, carUrl: null});
    expect(entries.at(-1)!.meta).not.toHaveProperty('bannerLevel');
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

  it('follow limit: base for regular users, scaled by VIP follow_bonus %', async () => {
    await pool.query(`UPDATE app_settings SET value = 2 WHERE key = 'follow_limit'`);
    for (const t of ['t1', 't2']) expect((await call('reg', 'PUT', `/follows/${t}`)).statusCode).toBe(204);
    expect((await call('reg', 'PUT', '/follows/t3')).statusCode).toBe(409);
    await makeVip('vf'); // VIP1 = 140% → 2 × 1.4 = 2 (floor 2.8)
    await pool.query(`UPDATE vip_level_perks SET value = '200%' WHERE level = 1 AND perk_key = 'follow_bonus'`);
    for (const t of ['t1', 't2', 't3', 't4']) expect((await call('vf', 'PUT', `/follows/${t}`)).statusCode).toBe(204);
    expect((await call('vf', 'PUT', '/follows/t5')).statusCode).toBe(409);
    await pool.query(`UPDATE app_settings SET value = 200 WHERE key = 'follow_limit'`);
  });

  it('friend limit: mutual follows capped, raised by more_friends %', async () => {
    await pool.query(`UPDATE app_settings SET value = 1 WHERE key = 'friend_limit'`);
    await call('f1', 'PUT', '/follows/me1'); await call('f2', 'PUT', '/follows/me1');
    expect((await call('me1', 'PUT', '/follows/f1')).statusCode).toBe(204); // أول صديق
    expect((await call('me1', 'PUT', '/follows/f2')).statusCode).toBe(409); // الحد 1
    await makeVip('me1');
    await pool.query(`UPDATE vip_level_perks SET value = '200%' WHERE level = 1 AND perk_key = 'more_friends'`);
    await pool.query(`UPDATE app_settings SET value = 2 WHERE key = 'friend_limit'`);
    // me1 صار حدّه 4، لكن f2 حدّه 2 وليس عنده أصدقاء بعد
    expect((await call('me1', 'PUT', '/follows/f2')).statusCode).toBe(204);
    await pool.query(`UPDATE app_settings SET value = 100 WHERE key = 'friend_limit'`);
  });

  it('invisible skips entry; car + noHide ride on the entry message; no_follow hides room face', async () => {
    const room = await mk('own5');
    await pool.query(`UPDATE vip_levels SET car_path = 'cars/c1.png' WHERE level = 1`);
    await pool.query(`INSERT INTO vip_level_perks(level, perk_key) VALUES (1,'invisible'),(1,'no_follow'),(1,'no_hide_entry') ON CONFLICT DO NOTHING`);
    await makeVip('ghost2');
    expect((await call('ghost2', 'PUT', '/me/vip-style', { entryMode: 'invisible' })).statusCode).toBe(204);
    await call('ghost2', 'POST', `/rooms/${room}/join`);
    let msgs = (await call('own5', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string }[];
    expect(msgs.filter((m) => m.kind === 'entry')).toHaveLength(0);
    await makeVip('shown');
    await call('shown', 'POST', `/rooms/${room}/join`);
    msgs = (await call('own5', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string; meta: { carUrl: string | null; noHide: boolean } }[];
    const e = msgs.find((m) => m.kind === 'entry') as unknown as { meta: { carUrl: string | null; noHide: boolean } };
    expect(e.meta.noHide).toBe(true);
    expect(e.meta.carUrl === null || e.meta.carUrl.includes('cars/c1.png')).toBe(true);
  });

  it('admin can set SVGA frame/car paths per level (validated)', async () => {
    expect((await call('admin', 'PUT', '/admin/vip/1', { priceCoins: 40000, active: true, carPath: 'cars/vip1.svga', framePath: 'frames/vip1.svga' })).statusCode).toBe(204);
    expect((await call('admin', 'PUT', '/admin/vip/1', { priceCoins: 40000, active: true, framePath: '../etc/passwd x' })).statusCode).toBe(400);
    const l1 = (await call('u1', 'GET', '/vip')).json().levels[0];
    expect(l1.carPath).toBe('cars/vip1.svga');
    expect(l1.framePath).toBe('frames/vip1.svga');
  });
  it('grants the default frame for a current membership and omits expired members from group styles', async () => {
    await pool.query("INSERT INTO vip_level_perks(level,perk_key) VALUES(3,'premium_profile') ON CONFLICT DO NOTHING");
    await makeVip('current', 3);
    await makeVip('expired', 3);
    await pool.query("UPDATE user_vip SET expires_at=now() - interval '1 second' WHERE uid='expired'");
    const result = await call('regular', 'GET', '/vip/styles?uids=current,expired,regular');
    expect(result.json().styles).toEqual({current: expect.objectContaining({level: 3, framePreset: 3, frameUrl: null})});
    const levels = (await call('regular','GET','/vip')).json().levels as {level: number; framePath: string | null; framePreset: number | null}[];
    expect(levels.map(l => l.framePreset)).toEqual(levels.map(l => l.framePath ? null : l.level));
  });

  it('lists all twelve rides and gates room playback on an unexpired car perk', async () => {
    const levels = (await call('regular', 'GET', '/vip')).json().levels;
    expect(levels).toHaveLength(12);
    for (const level of levels) expect(level.carPreset).toBe(level.carPath ? null : level.level);
    const room = await mk('ride-owner');
    expect(levels[11].perks).toContainEqual(expect.objectContaining({key: 'car'}));
    expect(levels[11].active).toBe(false);
    expect((await call('admin', 'PUT', '/admin/vip/11/perks', {perks: []})).statusCode).toBe(204);
    await makeVip('rider', 12);
    await makeVip('second-rider', 12);
    await makeVip('expired-rider', 12);
    await makeVip('no-ride', 11);
    await pool.query("UPDATE user_vip SET expires_at = now() WHERE uid = 'expired-rider'");
    for (const uid of ['rider', 'second-rider', 'expired-rider', 'no-ride']) {
      expect((await call(uid, 'POST', '/rooms/' + room + '/join')).statusCode).toBe(200);
    }
    const entries = (await call('ride-owner', 'GET', '/rooms/' + room + '/messages')).json().messages;
    const arrivals = entries.filter((m: {kind: string}) => m.kind === 'entry');
    expect(arrivals).toEqual([
      expect.objectContaining({uid: 'rider', meta: expect.objectContaining({carPreset: 12})}),
      expect.objectContaining({uid: 'second-rider', meta: expect.objectContaining({carPreset: 12})}),
    ]);
    expect(arrivals[0].id).not.toBe(arrivals[1].id);
  });

  it('with ASSETS_BASE_URL: frame+car urls reach /vip, /vip/styles and the entry message', async () => {
    await app.close();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['admin'], assetsBaseUrl: 'https://cdn.example/assets' });
    await call('admin', 'PUT', '/admin/vip/1', { priceCoins: 40000, active: true, carPath: 'cars/vip1.svga', framePath: 'frames/vip1.svga' });
    await makeVip('vv');
    const lv = (await call('vv', 'GET', '/vip')).json().levels[0];
    expect(lv.carUrl).toContain('https://cdn.example/assets/cars/vip1.svga');
    expect(lv.frameUrl).toContain('https://cdn.example/assets/frames/vip1.svga');
    const st = (await call('x', 'GET', '/vip/styles?uids=vv')).json().styles.vv;
    expect(st.frameUrl).toContain('frames/vip1.svga');
    const room = await mk('own9');
    await call('vv', 'POST', `/rooms/${room}/join`);
    const msgs = (await call('own9', 'GET', `/rooms/${room}/messages`)).json().messages as { kind: string; meta: { carUrl: string } }[];
    expect(msgs.find((m) => m.kind === 'entry')!.meta.carUrl).toContain('cars/vip1.svga');
  });
});
