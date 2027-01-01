import { beforeAll, afterAll, it, expect, describe } from 'vitest';
import { randomUUID } from 'node:crypto';
import { parseRoles } from '../src/console.js';
import pg from 'pg';
import { migrate } from '../src/db/migrate.js';
import { buildApp } from '../src/create-app.js';
import type { VoiceProvider } from '../src/voice.js';
const url = process.env.TEST_DATABASE_URL;
it('rejects malformed console roles', () => {
  for (const invalid of ['null', 'false', '[]', '{"user":"admin"}'])
    expect(() => parseRoles(invalid)).toThrow();
  expect(parseRoles('{"u":"owner"}')).toEqual({ u: 'owner' });
});
describe.skipIf(!url)('console', () => {
  const pool = new pg.Pool({ connectionString: url });
  const app = buildApp({
    pool,
    voice: { closeRoom: async () => {} } as unknown as VoiceProvider,
    verifier: {
      verify: async (uid) => ({
        uid: uid === 'owner-password' ? 'owner' : uid,
        signInProvider: uid === 'owner-password' ? 'password' : 'google.com',
        name: 'Sample',
        signedAt: 1234567890,
      }),
    },
    consoleRoles: {
      owner: 'owner',
      manager: 'manager',
      accountant: 'accountant',
      moderator: 'moderator',
      support: 'support',
    },
  });
  const call = (
    uid: string,
    path: string,
    payload?: object,
    method: 'POST' | 'GET' | 'PUT' = payload ? 'PUT' : 'GET',
  ) =>
    app.inject({
      url: '/v1/' + path,
      method,
      payload,
      headers: { authorization: 'Bearer ' + uid },
    });
  beforeAll(async () => {
    await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public');
    await migrate(url!);
    expect((await call('member', 'me')).statusCode).toBe(200);
  });
  afterAll(async () => {
    await app.close();
    await pool.end();
  });
  it('accepts verified staff and rejects members and direct grants', async () => {
    expect((await call('member', 'admin/session')).statusCode).toBe(403);
    expect((await call('owner-password', 'admin/session')).statusCode).toBe(403);
    const session = await call('owner', 'admin/session');
    expect(session.statusCode).toBe(200);
    expect(session.json().sections).toEqual(expect.arrayContaining(['banners', 'notices', 'giftSections', 'storeSections']));
    for (const path of ['banners', 'room-notices']) {
      expect((await call('manager', 'admin/' + path)).statusCode).toBe(200);
      expect((await call('support', 'admin/' + path)).statusCode).toBe(403);
    }
    expect((await call('owner', 'admin/grants', {}, 'POST')).statusCode).toBe(403);
  });
  const all =
    'rooms pk sanctions ledger packages purchases giftsLog rounds audit requests agencies contracts tickets banners analytics users games words deletions activity usage popular revenue sessions alerts monthly hosts online'.split(
      ' ',
    );
  const manager =
    'rooms pk sanctions rounds agencies contracts tickets banners analytics users games words deletions activity usage popular hosts online'.split(
      ' ',
    );
  for (const [role, allowed] of Object.entries({
    owner: all,
    manager,
    accountant: ['ledger', 'packages', 'purchases', 'requests', 'giftsLog', 'revenue','monthly'],
    moderator: ['rooms', 'pk', 'sanctions', 'words'],
    support: ['tickets'],
    member: [],
  } as Record<string, string[]>)) {
    it('checks read permissions for ' + role, async () => {
      for (const section of all) {
        const r = await call(role, 'admin/console/' + section);
        expect(r.statusCode, section + r.body).toBe(allowed.includes(section) ? 200 : 403);
      }
    });
  }
  it('publishes launch destinations and navigation and restricts Play package changes to the owner', async () => {
    const ui = 'admin/appearance/';
    const launch = { enabled:true, title:'Welcome', bannerId:null };
    expect((await call('manager',ui+'launch',launch)).statusCode).toBe(403);
    expect((await call('owner',ui+'launch',{...launch,image:'javascript:alert(1)'})).statusCode).toBe(400);
    expect((await call('owner',ui+'launch',launch)).statusCode).toBe(200);
    const ad = (await call('member','banners')).json().banners[0];
    expect((await call('owner',ui+'launch',{ enabled:true,bannerId:ad.id })).statusCode).toBe(200);
    const nav={ color:'#FADE00',live:'https://example.org/icon.png' };
    expect((await call('owner',ui+'navigation',nav)).statusCode).toBe(200);
    expect((await call('member','appearance')).json()).toMatchObject({launch:{bannerId:ad.id},navigation:nav});
    const window={title:'Player',target:'message',mode:'sheet',color:'#127699',blocks:[{kind:'member',size:16}]};
    const patch={giftFade:24,windows:[window],revision:0,labels:['','','','',''],items:[{tab:2,title:'Game',url:'https://example.org/play'}]};
    expect((await call('manager',ui+'patch',patch)).statusCode).toBe(403);
    expect((await call('owner',ui+'patch',{...patch,items:[{tab:0,title:'a',url:'javascript:bad'}]})).statusCode).toBe(400);
    for(const windows of [[window,window],[{...window,target:'tab0'}],
      [{...window,blocks:[{kind:'transfer',size:14,text:'a'}]}],
      [{...window,blocks:[{kind:'link',text:'a',size:14,url:'javascript:bad'}]}]]) {
      expect((await call('owner',ui+'patch',{...patch,windows})).statusCode).toBe(400);
    }
    expect((await call('owner',ui+'patch',patch)).statusCode).toBe(200);
    expect((await call('owner',ui+'patch',patch)).statusCode).toBe(409);
    await call('owner',ui+'navigation',nav);
    const current=(await call('member','appearance')).json().navigation;
    expect(current.patch.giftFade).toBe(24);
    expect((await call('owner',ui+'patch',{...patch,revision:1,giftFade:41})).statusCode).toBe(400);
    expect(current.patch.windows[0]).toMatchObject(window);
    expect(current.patch.items[0].title).toBe('Game');
    expect(current.previousPatch).toBeUndefined();
    expect((await call('owner',ui+'patch',{revision:1,rollback:true})).statusCode).toBe(200);
    expect((await call('member','appearance')).json().navigation.patch.items).toEqual([]);
    const pack = {product_id:'coins_test',coins:54321,usd_cents:120,sort_order:5,active:true};
    for(const who of ['member','accountant','manager']) expect((await call(who,'admin/packages/new',pack)).statusCode).toBe(403);
    expect((await call('owner','admin/packages/new',{...pack,coins:-1})).statusCode).toBe(400);
    expect((await call('owner','admin/packages/new',pack)).statusCode).toBe(200);
    expect((await call('owner','admin/packages/new',pack)).statusCode).toBe(409);
    const list=async()=> (await call('member','recharge/packages')).json().packages as {id:string;productId:string;coins:number}[];
    const item=(await list()).find(p=>p.productId===pack.product_id)!;
    expect(item.coins).toBe(pack.coins);
    expect((await call('owner','admin/packages/'+item.id,{...pack,active:false})).statusCode).toBe(200);
    expect((await list()).some(p=>p.id===item.id)).toBe(false);
  });
  it('reports database readiness without exposing identities', async () => {
    const result = await app.inject({ method: 'GET', url: '/health/public-ids' });
    expect(result.statusCode).toBe(200);
    expect(result.json()).toEqual({ status: 'ok' });
  });
  it('only the owner can assign a free ID, with immediate profile refresh and an audit trail', async () => {
    const path = 'admin/console/users/member';
    const { publicId: current, roomPublicId } = (await call('member', 'me')).json();
    const other = (await call('other', 'me')).json();
    const free = (await pool.query('SELECT n FROM generate_series(111111,111150) n EXCEPT SELECT public_id FROM public_ids LIMIT 1')).rows[0].n;
    const data = { action: 'assignPublicId', current, publicId: free };
    for (const role of ['member', 'manager', 'support', 'accountant', 'moderator'])
      expect((await call(role, path, data)).statusCode).toBe(403);
    for (const publicId of [0, 99999, 1000000, 111111.5, current])
      expect((await call('owner', path, { ...data, publicId })).statusCode).toBe(400);
    for (const publicId of [roomPublicId, other.publicId, other.roomPublicId])
      expect((await call('owner', path, { ...data, publicId })).statusCode).toBe(409);
    const saved = await call('owner', path, data);
    expect(saved.statusCode, saved.body).toBe(200);
    expect((await call('member', 'me')).json()).toMatchObject({ publicId: free, roomPublicId });
    expect((await call('other', 'users/member/social')).json().publicId).toBe(free);
    expect((await call('owner', 'admin/console/users?q=' + free)).json().rows).toContainEqual(
      expect.objectContaining({ uid: 'member', public_id: free }));
    expect((await call('owner', path, data)).statusCode).toBe(409);
    expect((await pool.query("SELECT target FROM console_audit WHERE action='assignPublicId'")).rowCount).toBe(1);
  });
  it('posts once under competing approvals', async () => {
    const path = 'admin/console/requests/' + randomUUID();
    const body = { action: 'request', recipient: 'member', amount: 77, reason: 'test promotion' };
    expect((await call('manager', path, body)).statusCode).toBe(403);
    expect((await call('accountant', path, body)).statusCode).toBe(200);
    expect((await call('accountant', path, { action: 'approved' })).statusCode).toBe(403);
    const pair = await Promise.all([1, 2].map(() => call('owner', path, { action: 'approved' })));
    expect(pair.map((r) => r.statusCode).sort()).toEqual([200, 409]);
    expect(
      Number(
        (await pool.query("SELECT sum(amount) n FROM ledger_entries WHERE direction='credit'")).rows[0].n,
      ),
    ).toBe(77);
  });
  it('moderates words, deletion requests and manager-only room changes', async () => {
    const put = 'admin/console/';
    expect((await call('moderator', put + 'words/new', { action: 'add', word: 'spam' })).statusCode).toBe(
      200,
    );
    expect((await call('member', 'dm/test', { body: 'Spam' }, 'POST')).statusCode).toBe(403);
    expect((await call('member', 'me/deletion-request', {}, 'POST')).statusCode).toBe(200);
    expect(
      (await call('manager', put + 'deletions/member', { action: 'reviewed', reason: 'checking' }))
        .statusCode,
    ).toBe(200);
    const room = (await pool.query("INSERT INTO rooms(owner_uid,title) VALUES('host','room') RETURNING id"))
      .rows[0].id;
    await pool.query("INSERT INTO room_roles(room_id,uid,role) VALUES($1,'host','owner')", [room]);
    const path = put + 'rooms/' + room;
    expect((await call('moderator', path, { action: 'promote', uid: 'member' })).statusCode).toBe(403);
    expect((await call('manager', path, { action: 'promote', uid: 'member' })).statusCode).toBe(200);
    expect((await call('manager', path, { action: 'rank', rank: 3 })).statusCode).toBe(200);
    expect((await call('manager', path, { action: 'close' })).statusCode).toBe(200);
  });
  it('requires explicit agency contract terms and handles banners', async () => {
    const put = 'admin/console/';
    expect(
      (await call('manager', put + 'agencies/new', { name: 'test', manager: 'manager' })).statusCode,
    ).toBe(200);
    const agency = (await call('manager', put + 'agencies')).json().rows[0].id;
    const body = { agency, host: 'member', starts: '2026-01-01', ends: '2026-01-31', hours: 50 };
    expect((await call('manager', put + 'contracts/new', body)).statusCode).toBe(400);
    expect((await call('manager', put + 'contracts/new', { ...body, pct: 12.75 })).statusCode).toBe(200);
    expect(
      (await call('manager', put + 'banners/new', {
        title: 'Test', subtitle: 'Banner details', active: true, sortOrder: 1,
      })).statusCode,
    ).toBe(200);
    const banner = (await call('member', 'banners')).json().banners
      .find((entry: { title: string }) => entry.title === 'Test');
    expect(banner).toMatchObject({ id: expect.any(Number), subtitle: 'Banner details' });
    expect((await call('member', 'banners/' + banner.id)).json()).toMatchObject({
      pageTitle: 'Test',
      pageBody: 'Banner details',
    });
  });
  it('enforces and revokes account ban', async () => {
    const base = 'admin/console/sanctions/';
    expect(
      (await call('moderator', base + 'member', { action: 'ban', hours: 2, reason: 'spam' })).statusCode,
    ).toBe(200);
    expect((await call('member', 'me')).statusCode).toBe(403);
    const id = (await call('moderator', 'admin/console/sanctions')).json().rows[0].id;
    expect((await call('manager', base + id, { action: 'revoke' })).statusCode).toBe(200);
    expect((await call('member', 'me')).statusCode).toBe(200);
  });
  it('blocks new game and keeps support decisions assigned', async () => {
    expect((await call('manager', 'admin/console/games/uno', { enabled: false })).statusCode).toBe(200);
    expect((await call('member', 'games', { kind: 'uno' }, 'POST')).statusCode).toBe(403);
    const id = (await call('member', 'support', { subject: 'help', details: 'test' }, 'POST')).json().id;
    const path = 'admin/console/tickets/' + id;
    expect((await call('support', path, { action: 'assign' })).statusCode).toBe(200);
    expect((await call('manager', path, { resolution: 'bad' })).statusCode).toBe(409);
    expect((await call('support', path, { resolution: 'done' })).statusCode).toBe(200);
  });
  it('grants, extends, replaces and revokes VIP with owner and snapshot checks', async () => {
    const path = 'admin/console/users/royal';
    const {publicId:current} = (await call('royal','me')).json();
    const body = {action:'grantVip', current, level:12, durationDays:30, reason:'event',
      expectedLevel:null, expectedUntil:null};
    for (const who of ['royal','manager','accountant','owner-password'])
      expect((await call(who,path,body)).statusCode).toBe(403);
    for (const durationDays of [0, 1.1, 366])
      expect((await call('owner',path,{...body,durationDays})).statusCode).toBe(400);
    const requests = await Promise.all([1,2].map(()=>call('owner',path,body)));
    expect(requests.map(r=>r.statusCode).sort()).toEqual([200,409]);
    const first = requests.find(r=>r.statusCode===200)!.json().membership;
    const extend = {...body,expectedLevel:12,expectedUntil:first.expiresAt};
    const second = (await call('owner',path,extend)).json().membership;
    expect(Date.parse(second.expiresAt)-Date.parse(first.expiresAt)).toBe(30*86400000);
    const third = (await call('owner',path,{...extend,expectedUntil:second.expiresAt,level:2})).json().membership;
    expect(third.level).toBe(2);
    expect(Date.parse(third.expiresAt)).toBeLessThan(Date.parse(second.expiresAt));
    const cancel = {...body,action:'revokeVip',expectedLevel:2,expectedUntil:third.expiresAt};
    expect((await call('manager',path,cancel)).statusCode).toBe(403);
    expect((await call('owner',path,cancel)).statusCode).toBe(200);
    expect((await call('royal','vip')).json().mine).toBeNull();
    expect((await call('royal','wallet')).json().balance).toBe(0);
    expect((await pool.query("SELECT 1 FROM console_audit WHERE action IN ('grantVip','revokeVip')")).rowCount).toBe(4);
  });
  it('credits the selected wallet once, only for owner, with an immutable receipt', async () => {
    const path = 'admin/console/users/customer';
    const {publicId:current,roomPublicId} = (await call('customer','me')).json();
    const body = {action:'ownerCredit', current, amount:349, reason:'manual recharge', requestId:randomUUID()};
    for (const role of ['manager','accountant','customer','owner-password'])
      expect((await call(role,path,body)).statusCode).toBe(403);
    for (const amount of [-1,0,1.2,1000001])
      expect((await call('owner',path,{...body,amount})).statusCode).toBe(400);
    expect((await call('owner',path,{...body,current:roomPublicId})).statusCode).toBe(409);
    const pair = await Promise.all([1,2].map(()=>call('owner',path,body)));
    expect(pair.map(r=>r.statusCode).sort()).toEqual([200,409]);
    expect((await call('customer','wallet')).json().balance).toBe(349);
    const audit = await pool.query("SELECT target FROM console_audit WHERE action='ownerCredit'");
    expect(audit.rowCount).toBe(1);
    expect(JSON.parse(audit.rows[0].target)).toMatchObject({recipient:'customer',amount:349,reason:body.reason});
  });
  it('blocks a revoked staff session', async () => {
    expect(
      (await call('owner', 'admin/console/sessions/support', { action: 'revoke', signedAt: 1234567890 }))
        .statusCode,
    ).toBe(200);
    expect((await call('support', 'admin/session')).statusCode).toBe(403);
  });
  it('measures host seat presence and excludes heartbeat gaps',async()=>{
    const room=(await pool.query("INSERT INTO rooms(owner_uid,title) VALUES('meter','measured') RETURNING id")).rows[0].id;
    await pool.query("INSERT INTO room_seats(room_id,seat_no,uid) VALUES($1,0,'meter')",[room]);
    await pool.query("INSERT INTO room_presence(room_id,uid) VALUES($1,'meter')",[room]);
    for(const seconds of [15,90])await pool.query("UPDATE room_presence SET last_seen=last_seen+make_interval(secs=>$2) WHERE room_id=$1",[room,seconds]);
    expect(Number((await pool.query("SELECT seconds FROM host_attendance WHERE uid='meter'")).rows[0].seconds)).toBe(15);
  });
});
