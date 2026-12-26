import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';

const url = process.env.TEST_DATABASE_URL;
describe.skipIf(!url)('store sections and equipped effects', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  let request = 0;
  const admin = 'uid-admin';
  const buyer = 'uid-buyer';

  beforeAll(async () => {
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url });
    app = buildApp({
      pool,
      adminUids: [admin],
      assetsBaseUrl: 'https://media.example.test',
      verifier: { async verify(uid) { return { uid }; } },
      voice: {
        publicUrl: 'wss://fake',
        async issueToken({ uid }) { return uid; },
        async setCanPublish() {},
        async muteParticipant() {},
        async removeParticipant() {},
        async closeRoom() {},
      },
    });
  });
  afterAll(async () => {
    await app?.close();
    await pool?.end();
  });

  const api = (uid: string, method: 'GET' | 'PUT' | 'POST', path: string, body?: object, key?: string) =>
    app.inject({
      method, url: '/v1' + path,
      headers: { authorization: 'Bearer ' + uid, 'idempotency-key': key ?? 'store-key-' + ++request },
      payload: body,
    });

  it('lets admins create, order, edit and hide sections and associate their products', async () => {
    const setup = { nameAr: 'زينة المايك', kind: 'mic', iconPath: 'icons/mics.webp', sortOrder: -1, active: true, createOnly: true };
    const endpoint = '/admin/store-sections/mic_collection';
    expect((await api(buyer, 'PUT', endpoint, setup)).statusCode).toBe(403);
    expect((await api(admin, 'PUT', endpoint, setup)).statusCode).toBe(204);
    expect((await api(admin, 'PUT', endpoint, setup)).statusCode).toBe(400);
    let catalog = (await api(buyer, 'GET', '/store/catalog')).json();
    expect(catalog.sections[0]).toMatchObject({ id: 'mic_collection', kind: 'mic' });
    expect(catalog.sections[0].iconUrl).toMatch(/^https:\/\/media\.example\.test\/icons\/mics\.webp\?v=/);
    expect(catalog.items.some((item: { kind: string }) => item.kind === 'avatar')).toBe(true);

    const product = { nameAr: 'زينة المايك', nameEn: 'Mic Trim', priceCoins: 100, assetPath: 'effects/mic.svga', sectionId: 'mic_collection' };
    expect((await api(admin, 'PUT', '/admin/frames/custom_mic', product)).statusCode).toBe(204);
    expect((await api(admin, 'PUT', '/admin/frames/custom_mic', { ...product, createOnly: true, priceCoins: 999 })).statusCode).toBe(409);
    expect((await api(admin, 'PUT', '/admin/frames/custom_mic', { minVip: 13, priceCoins: 999 })).statusCode).toBe(400);
    expect((await api(admin, 'PUT', '/admin/frames/custom_mic', { sectionId: 'frames' })).statusCode).toBe(400);
    expect((await api(buyer, 'GET', '/store/catalog')).json().items).toContainEqual(expect.objectContaining({
      id: 'custom_mic', sectionId: 'mic_collection', kind: 'mic', priceCoins: 100, listed: true,
    }));
    expect((await api(admin, 'PUT', endpoint, { ...setup, nameAr: 'مايك مميز', active: false, iconPath: '', createOnly: false })).statusCode).toBe(204);
    catalog = (await api(buyer, 'GET', '/store/catalog')).json();
    expect(catalog.sections.some((section: { id: string }) => section.id === 'mic_collection')).toBe(false);
    expect(catalog.items.some((item: { id: string }) => item.id === 'custom_mic')).toBe(false);
    expect((await api(buyer, 'POST', '/store/frames/custom_mic/buy')).statusCode).toBe(404);
    expect((await api(admin, 'GET', '/admin/catalog')).json().storeSections).toContainEqual(expect.objectContaining({
      id: 'mic_collection', nameAr: 'مايك مميز', active: false, iconPath: null,
    }));
  });

  it('charges once, keeps type slots independent, and delivers effects to room and profile views', async () => {
    const entries = { mic: 'microphones', wave: 'waves', entry: 'entries', card: 'cards', ring: 'rings', title: 'titles' };
    expect((await api(admin, 'POST', '/admin/grants', { uid: buyer, amount: 2000, reason: 'Store test' })).statusCode).toBe(200);
    for (const [kind, sectionId] of Object.entries(entries)) {
      const itemId = 'test_' + kind;
      const assetPath = 'effects/' + kind + '.svga';
      expect((await api(admin, 'PUT', '/admin/frames/' + itemId, {
        nameAr: 'تأثير ' + kind, nameEn: kind, priceCoins: 100, assetPath, sectionId,
      })).statusCode).toBe(204);
      expect((await api(buyer, 'PUT', '/me/store-effects/' + kind, { itemId })).statusCode).toBe(400);
      const key = 'buy-test-' + kind;
      const first = await api(buyer, 'POST', '/store/frames/' + itemId + '/buy', undefined, key);
      const replay = await api(buyer, 'POST', '/store/frames/' + itemId + '/buy', undefined, key);
      expect(first.statusCode).toBe(200);
      expect(replay.json()).toMatchObject({ replayed: true, balance: first.json().balance });
      if (kind === 'ring') {
        expect((await api(buyer, 'PUT', '/me/store-effects/ring', { itemId })).statusCode).toBe(400);
        await pool.query(`INSERT INTO private_connections(sender_uid,receiver_uid,kind,status,accepted_at)
                          VALUES ($1,'uid-peer','bond','active',now())`, [buyer]);
      }
      expect((await api(buyer, 'PUT', '/me/store-effects/' + kind, { itemId })).statusCode).toBe(204);
    }

    expect((await api(buyer, 'GET', '/wallet')).json().balance).toBe(1400);
    expect((await api(buyer, 'PUT', '/me/frame', { frameId: 'test_mic' })).statusCode).toBe(403);
    expect((await api(buyer, 'PUT', '/me/store-effects/card', { itemId: 'test_mic' })).statusCode).toBe(400);
    expect((await api(buyer, 'GET', '/store/frames')).json().frames).not.toContainEqual(expect.objectContaining({ id: 'test_mic' }));
    const account = (await api('uid-viewer', 'GET', '/users/' + buyer + '/social')).json();
    expect(account.effects.map((effect: { kind: string }) => effect.kind).sort()).toEqual(Object.keys(entries).sort());
    expect(account.effects.find((effect: { kind: string }) => effect.kind === 'ring')).not.toHaveProperty('peerUid');

    const host = 'uid-host';
    const opened = await api(host, 'POST', '/rooms', { title: 'متجر الاختبار' });
    expect(opened.statusCode).toBe(201);
    const room = opened.json().id;
    const entered = await api(buyer, 'POST', '/rooms/' + room + '/join');
    expect(entered.statusCode).toBe(200);
    expect(entered.json().entryMessageId).toBeGreaterThan(0);
    const seat = await api(buyer, 'POST', '/rooms/' + room + '/seat-requests');
    expect(seat.statusCode).toBe(201);
    if (seat.json().status === 'pending') {
      expect((await api(host, 'POST', '/rooms/' + room + '/seat-requests/' + seat.json().id + '/approve')).statusCode).toBe(200);
    }
    const state = (await api(buyer, 'GET', '/rooms/' + room)).json();
    expect(state.effects.map((effect: { kind: string }) => effect.kind).sort()).toEqual(['mic', 'title', 'wave']);
    expect((await api(buyer, 'POST', '/rooms/' + room + '/messages', { body: 'مرحبا' })).statusCode).toBe(201);
    const messages = (await api(buyer, 'GET', '/rooms/' + room + '/messages')).json().messages;
    expect(messages.find((m: { kind: string }) => m.kind === 'entry').meta.entryEffectUrl)
      .toMatch(/^https:\/\/media\.example\.test\/effects\/entry\.svga\?v=/);

    expect(messages.find((m: { kind: string }) => m.kind === 'text').meta.storeTitle).toBe('تأثير title');

    expect((await api(buyer, 'PUT', '/me/store-effects/wave', { itemId: null })).statusCode).toBe(204);
    await pool.query("UPDATE private_connections SET status='closed', closed_at=now() WHERE sender_uid=$1", [buyer]);
    const effects = (await api(buyer, 'GET', '/users/' + buyer + '/social')).json().effects;
    expect(effects.map((effect: { kind: string }) => effect.kind).sort()).toEqual(['card', 'entry', 'mic', 'title']);
  });
  it('keeps gift categories independent of tier and rejects hidden gifts at send time', async () => {
    const section = { nameAr: 'الهدايا الملكية', sortOrder: -1, iconPath: 'icons/royal.webp', active: true, createOnly: true };
    const endpoint = '/admin/gift-sections/royal_gifts';
    expect((await api(buyer, 'PUT', endpoint, section)).statusCode).toBe(403);
    expect((await api(admin, 'PUT', endpoint, section)).statusCode).toBe(204);
    expect((await api(admin, 'PUT', endpoint, section)).statusCode).toBe(400);
    const gift = { nameAr: 'هدية ملكية', nameEn: 'Royal gift', tier: 'large', priceCoins: 200, sectionId: 'royal_gifts' };
    expect((await api(admin, 'PUT', '/admin/gifts/royal_test', { ...gift, sectionId: 'missing' })).statusCode).toBe(400);
    expect((await api(admin, 'PUT', '/admin/gifts/royal_test', gift)).statusCode).toBe(204);
    let catalog = (await api(buyer, 'GET', '/gifts')).json();
    expect(catalog.sections[0]).toMatchObject({ id: 'royal_gifts', nameAr: section.nameAr });
    expect(catalog.sections[0].iconUrl).toContain('/icons/royal.webp?v=');
    expect(catalog.gifts).toContainEqual(expect.objectContaining({ id: 'royal_test', tier: 'large', sectionId: 'royal_gifts' }));

    const sender = 'uid-royal-sender';
    const host = 'uid-royal-host';
    expect((await api(admin, 'POST', '/admin/grants', { uid: sender, amount: 500, reason: 'Gift test' })).statusCode).toBe(200);
    const room = (await api(host, 'POST', '/rooms', { title: 'اختبار الهدايا' })).json().id;
    expect((await api(sender, 'POST', '/rooms/' + room + '/join')).statusCode).toBe(200);
    const send = () => api(sender, 'POST', '/rooms/' + room + '/gifts', { giftId: 'royal_test', recipientUid: host });
    expect((await send()).statusCode).toBe(200);
    expect((await api(admin, 'PUT', endpoint, { ...section, createOnly: false, active: false })).statusCode).toBe(204);
    catalog = (await api(buyer, 'GET', '/gifts')).json();
    expect(catalog.sections).not.toContainEqual(expect.objectContaining({ id: 'royal_gifts' }));
    expect(catalog.gifts).not.toContainEqual(expect.objectContaining({ id: 'royal_test' }));
    expect((await send()).statusCode).toBe(404);
    expect((await api(sender, 'GET', '/wallet')).json().balance).toBe(300);
    expect((await api(admin, 'GET', '/admin/catalog')).json().giftSections).toContainEqual(
      expect.objectContaining({ id: 'royal_gifts', active: false }));
  });

});
