import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { VoiceProvider } from '../src/voice.js';

const url = process.env.TEST_DATABASE_URL;
describe.skipIf(!url)('room reports on PostgreSQL', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  let room: string;
  const call = (uid: string, method: 'POST' | 'GET' | 'PUT', path: string, payload?: object) =>
    app.inject({ method, url: '/v1' + path, headers: {authorization: 'Bearer ' + uid}, payload });
  const submit = (who: string, note = 'Room incident') =>
    call(who, 'POST', '/rooms/' + room + '/reports', {reason: 'harassment', note});

  beforeAll(async () => {
    pool = new pg.Pool({connectionString: url});
    await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public');
    await migrate(url!);
    app = buildApp({ pool, voice: {} as VoiceProvider, verifier: {verify: async uid => ({uid})}, adminUids: ['reviewer', 'reviewer2'] });
  });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    room = (await pool.query("INSERT INTO rooms(owner_uid,title) VALUES ('owner','test room') RETURNING id")).rows[0].id;
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });

  it('accepts a single pending report across retries, keeps the review queue private and records a decision once', async () => {
    const pair = await Promise.all([submit('member'), submit('member')]);
    expect(pair.map(r => r.statusCode).sort()).toEqual([200, 201]);
    const id = pair[0].json().id;
    expect(pair[1].json().id).toBe(id);
    const queue = '/admin/room-reports';
    expect((await call('owner', 'GET', queue)).statusCode).toBe(403);
    expect((await call('member', 'PUT', queue + '/' + id, {status:'dismissed'})).statusCode).toBe(403);
    const pending = (await call('reviewer', 'GET', queue)).json().reports;
    expect(pending).toHaveLength(1);
    expect(pending[0]).toMatchObject({id, roomId:room, reason:'harassment', note:'Room incident'});
    expect(pending[0]).not.toHaveProperty('reporter_uid');
    for (const user of ['reviewer', 'reviewer']) expect((await call(user, 'PUT', queue + '/' + id, {status:'reviewed'})).statusCode).toBe(204);
    expect((await call('reviewer2', 'PUT', queue + '/' + id, {status:'dismissed'})).statusCode).toBe(409);
    expect((await call('reviewer', 'GET', queue)).json().reports).toEqual([]);
  });

  it('validates reasons, note length, room access and the daily limit before creating a report', async () => {
    expect((await call('member','POST','/rooms/' + room + '/reports',{reason:'wrong'})).statusCode).toBe(400);
    expect((await submit('member', 'a'.repeat(401))).statusCode).toBe(400);
    await pool.query("INSERT INTO room_bans (room_id,uid,banned_by) VALUES ($1,'blocked','owner')", [room]);
    expect((await submit('blocked')).statusCode).toBe(403);
    await pool.query(`INSERT INTO room_reports(room_id,reporter_uid,reason,status,decided_by,decided_at)
      SELECT $1,'member','spam','dismissed','reviewer',now() FROM generate_series(1,10)`, [room]);
    expect((await submit('member')).statusCode).toBe(429);
    expect((await call('reviewer','GET','/admin/room-reports')).json().reports).toEqual([]);
  });
});
