import { deflateSync } from 'node:zlib';
import { beforeAll, afterAll, describe, expect, it } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import { CatTableService, CYCLE_MS } from '../src/games/cat-table.js';
import { recordWinNotice } from '../src/rooms/notices.js';

const url = process.env.TEST_DATABASE_URL;
describe.skipIf(!url)('cross-room SVGA notices', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  const stored: string[] = [];
  const admin = 'notice-admin';
  const uploader = '/admin/room-notices/upload';

  beforeAll(async () => {
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url });
    app = buildApp({
      pool,
      adminUids: [admin],
      assetsBaseUrl: 'https://media.example.test',
      verifier: { async verify(uid) { return {uid}; } },
      voice: {
        publicUrl: 'wss://fake', async issueToken() { return 'token'; },
        async setCanPublish() {}, async muteParticipant() {},
        async removeParticipant() {}, async closeRoom() {},
      },
      photoStore: {
        async put(path) { stored.push(path); },
        async remove() {},
        publicUrl(path) { return 'https://media.example.test/' + path; },
      },
    });
  });

  afterAll(async () => { await app?.close(); await pool?.end(); });

  let seq = 0;
  const call = (uid: string, method: 'GET' | 'PUT' | 'POST', path: string,
    payload?: object | Buffer, key = 'notice-key-' + ++seq) => app.inject({
    method, url: '/v1' + path, payload,
    headers: {
      authorization: 'Bearer ' + uid, 'idempotency-key': key,
      ...(Buffer.isBuffer(payload) ? {'content-type': 'application/octet-stream'} : {}),
    },
  });
  const open = async (uid: string, title: string) => {
    const response = await call(uid, 'POST', '/rooms', {title});
    expect(response.statusCode).toBe(201);
    return response.json().id as string;
  };

  it('restricts SVGA uploads to admins and validates the compressed format', async () => {
    const version = Buffer.from('custom-svga-2.0');
    const movie = deflateSync(Buffer.concat([Buffer.from([0x0a, version.length]), version]));
    expect((await call('notice-viewer', 'POST', uploader, movie)).statusCode).toBe(403);
    expect((await call(admin, 'POST', uploader, Buffer.from('This is not a valid SVGA file!'))).statusCode).toBe(400);
    const upload = await call(admin, 'POST', uploader, movie);
    expect(upload.statusCode).toBe(201);
    expect(upload.json().assetPath).toMatch(/^https:\/\/media\.example\.test\/room-notices\/.+\.svga$/);
    expect(stored).toHaveLength(1);
  });

  it('broadcasts only the selected gift, only once, and keeps private and closed rooms in the feed', async () => {
    const receiver = 'notice-receiver';
    const sender = 'notice-sender';
    const viewer = 'notice-viewer';
    const room = await open(receiver, 'غرفة الهدية');
    const remote = await open(viewer, 'غرفة المشاهدة');
    expect((await call(sender, 'POST', '/rooms/' + room + '/join')).statusCode).toBe(200);
    expect((await call(admin, 'POST', '/admin/grants', {uid: sender, amount: 2500, reason: 'notice test'})).statusCode).toBe(200);
    expect((await call(viewer, 'PUT', '/admin/room-notices/gifts/rose', {assetPath: 'notices/rose.svga'})).statusCode).toBe(403);
    expect((await call(admin, 'PUT', '/admin/room-notices/gifts/rose', {assetPath: 'notices/rose.svga'})).statusCode).toBe(204);

    const send = (giftId: string, key?: string) =>
      call(sender, 'POST', '/rooms/' + room + '/gifts', {giftId, recipientUid: receiver}, key);
    expect((await send('heart')).statusCode).toBe(200);
    expect((await send('rose', 'notice-replay-gift')).statusCode).toBe(200);
    expect((await send('rose', 'notice-replay-gift')).json().replayed).toBe(true);
    const feed = async () => (await call(viewer, 'GET', '/rooms/' + remote + '/messages')).json().notices;
    expect(await feed()).toEqual([expect.objectContaining({
      kind: 'gift', roomId: room, uid: sender, recipientUid: receiver, amount: 10, giftName: 'وردة',
    })]);
    expect((await call(viewer, 'GET', '/rooms/' + room + '/notice-destination')).statusCode).toBe(200);
    await pool.query('UPDATE rooms SET entry_locked=true WHERE id=$1', [room]);
    expect(await feed()).toContainEqual(expect.objectContaining({roomId: room, entryLocked: true}));
    expect((await call(viewer, 'GET', '/rooms/' + room + '/notice-destination')).json().error).toBe('room_closed_to_new');

    await pool.query('UPDATE rooms SET entry_locked=false WHERE id=$1', [room]);
    expect((await call(receiver, 'PUT', '/rooms/' + room + '/password', {password: '260917'})).statusCode).toBe(204);
    const target = '/rooms/' + room + '/notice-destination';
    expect((await call(viewer, 'GET', target)).json()).toMatchObject({id: room, requiresPassword: true});
    expect((await call(viewer, 'POST', target, {password: '000000'})).json().error).toBe('wrong_password');
    expect((await call(viewer, 'POST', target, {password: '260917'})).statusCode).toBe(200);
    expect((await call(viewer, 'GET', '/rooms/' + room)).statusCode).toBe(403);
    expect((await call(sender, 'POST', '/rooms/' + room + '/join', {password: '260917'})).statusCode).toBe(200);
    expect((await send('rose')).statusCode).toBe(200);
    expect(await feed()).toEqual([
      expect.objectContaining({roomId: room, privateRoom: true}),
      expect.objectContaining({roomId: room, privateRoom: true}),
    ]);

    expect((await call(receiver, 'POST', '/rooms/' + room + '/leave')).statusCode).toBe(200);
    expect(await feed()).toContainEqual(expect.objectContaining({roomId: room, roomStatus: 'closed'}));
    expect((await call(viewer, 'GET', target)).statusCode).toBe(404);
  });

  it('uses the net coin profit and the winner’s active public room', async () => {
    const winner = 'notice-winner';
    const witness = 'notice-witness';
    const room = await open(winner, 'غرفة الفوز');
    const remote = await open(witness, 'غرفة المتابعة');
    expect((await call(admin, 'POST', '/admin/grants', {uid: winner, amount: 2500, reason: 'coins test'})).statusCode).toBe(200);
    expect((await call(admin, 'PUT', '/admin/room-notices/win', {
      active: true, minWin: 250, assetPath: 'notices/coins.svga',
    })).statusCode).toBe(204);
    let time = 7000 * CYCLE_MS + 1000;
    const game = new CatTableService(pool, () => 100 / 926, () => time);
    await game.bet(winner, 1, 100); // Tomatoes pay 5×.
    await game.bet(winner, 4, 100); // A losing stake reduces the net win.
    time += 23000;
    await game.state(winner);
    await game.state(winner);
    const feed = (await call(witness, 'GET', '/rooms/' + remote + '/messages')).json().notices;
    expect(feed.filter((item: {roomId: string}) => item.roomId === room)).toEqual([expect.objectContaining({kind: 'win', uid: winner, roomId: room, amount: 300})]);
  });
  it('picks the highest qualifying win threshold and the highest-priority gift rule', async () => {
    const winner = 'notice-rules-winner';
    const viewer = 'notice-rules-viewer';
    const room = await open(winner, 'غرفة القواعد');
    const remote = await open(viewer, 'مراقبة القواعد');
    const route = '/admin/room-notices/rules';
    const low = {name: 'ربح ألف', kind: 'win', minWin: 1000, assetPath: 'notices/1000.svga', active: true, priority: 0};
    const high = {name: 'ربح خمسة آلاف', kind: 'win', minWin: 5000, assetPath: 'notices/5000.svga', active: true, priority: 0};
    expect((await call(viewer, 'POST', route, low)).statusCode).toBe(403);
    const a = await call(admin, 'POST', route, low, 'notice-rule-first');
    expect(a.statusCode).toBe(201);
    expect((await call(admin, 'POST', route, low, 'notice-rule-first')).json().id).toBe(a.json().id);
    const b = await call(admin, 'POST', route, high);
    expect(b.statusCode).toBe(201);
    expect((await call(admin, 'POST', route, {...high,minWin: 0})).statusCode).toBe(400);

    const record = async (key: string, amount: number) => {
      const client = await pool.connect();
      try {
        await recordWinNotice(client, { key, amount, roomId: room, uid: winner });
      } finally {
        client.release();
      }
    };
    await record('threshold-exact', 5000);
    await record('threshold-lower', 4999);
    expect((await call(admin, 'PUT', route + '/' + b.json().id, {...high,active:false})).statusCode).toBe(200);
    await record('threshold-disabled', 10000);
    const rules = (await call(admin, 'GET', '/admin/room-notices')).json().rules;
    expect(rules).toContainEqual(expect.objectContaining({minWin: 5000, active: false}));

    for (const priority of [3, -1]) {
      expect((await call(admin, 'POST', route, {
        name: 'هدية بقواعد متعددة', kind: 'gift', giftId: 'heart',
        assetPath: 'notices/heart-' + priority + '.svga', active: true, priority,
      })).statusCode).toBe(201);
    }
    expect((await call(admin, 'POST', '/admin/grants', {uid:viewer,amount:500,reason:'priority test'})).statusCode).toBe(200);
    expect((await call(viewer, 'POST', '/rooms/' + room + '/join')).statusCode).toBe(200);
    expect((await call(viewer, 'POST', '/rooms/' + room + '/gifts', {giftId:'heart',recipientUid:winner})).statusCode).toBe(200);
    const feed = (await call(viewer, 'GET', '/rooms/' + remote + '/messages')).json().notices
      .filter((item: {roomId: string}) => item.roomId === room);
    expect(feed).toEqual([
      expect.objectContaining({amount: 5000, assetUrl: expect.stringContaining('/5000.svga')}),
      expect.objectContaining({amount: 4999, assetUrl: expect.stringContaining('/1000.svga')}),
      expect.objectContaining({amount: 10000, assetUrl: expect.stringContaining('/1000.svga')}),
      expect.objectContaining({kind: 'gift', assetUrl: expect.stringContaining('/heart--1.svga')}),
    ]);
  });

});
