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
    verifier: { verify: async (uid) => ({ uid, name: 'Sample', mfa: uid !== 'weak', signedAt: 1234567890 }) },
    requireAdminMfa: true,
    adminUids: ['owner', 'weak', 'manager'],
    bannerAdminUid: 'owner',
    consoleRoles: {
      owner: 'owner',
      weak: 'owner',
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
  it('requires staff + second factor', async () => {
    for (const u of ['member', 'weak']) expect((await call(u, 'admin/session')).statusCode).toBe(403);
    expect((await call('owner', 'admin/grants', {}, 'POST')).statusCode).toBe(403);
  });
  it('maps mobile content management to existing staff roles and preserves owner and MFA checks', async () => {
    for (const route of ['admin/banners', 'admin/room-notices']) {
      expect((await call('owner', route)).statusCode).toBe(200);
      expect((await call('weak', route)).json().error).toBe('staff_access_denied');
      expect((await call('manager', route)).json().error).toBe('admin_only');
      expect((await call('moderator', route)).json().error).toBe('staff_access_denied');
    }
    expect((await call('owner', 'admin/store-sections/frames', {
      nameAr: 'الإطارات', kind: 'avatar', active: true, sortOrder: 10,
    })).statusCode).toBe(204);
    expect((await call('manager', 'admin/gift-sections/small', {
      nameAr: 'خفيفة', active: true, sortOrder: 10,
    })).statusCode).toBe(204);
    expect((await call('moderator', 'admin/gift-sections/small', {
      nameAr: 'خفيفة', active: true, sortOrder: 10,
    })).json().error).toBe('staff_access_denied');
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
      (await call('manager', put + 'banners/new', { title: 'Test', active: true, sortOrder: 1 })).statusCode,
    ).toBe(200);
    expect((await call('member', 'banners')).body).toContain('Test');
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
