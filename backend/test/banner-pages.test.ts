import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';

const databaseUrl = process.env.TEST_DATABASE_URL;
describe.skipIf(!databaseUrl)('admin-managed home advertisements', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;

  beforeAll(async () => {
    pool = new pg.Pool({ connectionString: databaseUrl });
    // Other suites truncate banners. Rebuild the test fixture before checking migration seeds.
    await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public');
    await migrate(databaseUrl!);
    app = buildApp({
      pool,
      adminUids: ['uid-admin', 'uid-other-admin'],
      bannerAdminUid: 'uid-admin',
      assetsBaseUrl: 'https://assets.example.test',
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

  const request = (uid: string, method: 'GET' | 'POST' | 'PUT', path: string, payload?: object,
    key = 'create-banner-test') => app.inject({
    method, url: '/v1' + path,
    headers: { authorization: 'Bearer ' + uid, 'idempotency-key': key },
    payload,
  });

  it('gates edits, serves custom pages, honors schedules, and hides the page when unpublished', async () => {
    const admin = 'uid-admin';
    const viewer = 'uid-viewer';
    const fields = {
      title: 'إعلان الموسم',
      subtitle: 'تفاصيل المسابقة',
      pageTitle: 'مسابقة الموسم',
      pageBody: 'التسجيل مفتوح لجميع الأعضاء.',
      imagePath: 'banners/season.webp',
      pageImagePath: 'https://cdn.example.test/season-rules.webp',
      art: 'events',
      sortOrder: -100,
      active: false,
    };

    const seeded = (await request(viewer, 'GET', '/banners')).json().banners;
    expect(seeded.map((banner: { art: string }) => banner.art)).toEqual(expect.arrayContaining(['games', 'leaders', 'events']));
    expect((await request(viewer, 'GET', '/admin/banners')).statusCode).toBe(403);
    expect((await request('uid-other-admin', 'GET', '/admin/banners')).statusCode).toBe(403);
    expect((await request('uid-other-admin', 'GET', '/me')).json().canManageBanners).toBe(false);
    expect((await request(admin, 'GET', '/me')).json().canManageBanners).toBe(true);
    expect((await request(viewer, 'POST', '/admin/banners', fields)).statusCode).toBe(403);
    expect((await request(admin, 'POST', '/admin/banners', { ...fields, imagePath: 'file:///test.png' })).statusCode).toBe(400);
    const created = await request(admin, 'POST', '/admin/banners', fields);
    expect(created.statusCode).toBe(201);
    const id = created.json().id;
    const replay = await request(admin, 'POST', '/admin/banners', fields);
    expect(replay.json().id).toBe(id);

    const page = '/banners/' + id;
    const edit = '/admin' + page;
    expect((await request(viewer, 'GET', page)).statusCode).toBe(404);
    expect((await request(viewer, 'PUT', edit, { ...fields, active: true })).statusCode).toBe(403);
    const startsAt = new Date(Date.now() + 3600_000).toISOString();
    expect((await request(admin, 'PUT', edit, { ...fields, active: true, startsAt })).statusCode).toBe(200);
    expect((await request(viewer, 'GET', page)).statusCode).toBe(404);

    expect((await request(admin, 'PUT', edit, { ...fields, active: true })).statusCode).toBe(200);
    const list = (await request(viewer, 'GET', '/banners')).json().banners;
    expect(list[0]).toMatchObject({ id, title: fields.title });
    expect(list[0].imageUrl).toMatch(/^https:\/\/assets\.example\.test\/banners\/season\.webp\?v=/);
    expect(list[0]).not.toHaveProperty('pageBody');
    expect((await request(viewer, 'GET', page)).json()).toMatchObject({
      pageTitle: fields.pageTitle, pageBody: fields.pageBody, pageImageUrl: fields.pageImagePath,
    });
    expect((await request(admin, 'PUT', edit, fields)).statusCode).toBe(200);
    expect((await request(viewer, 'GET', page)).statusCode).toBe(404);
    expect((await request(viewer, 'GET', '/banners')).json().banners).not.toContainEqual(expect.objectContaining({ id }));
  });
  it('opens external HTTPS links and renders published hosted pages without an app login', async () => {
    const admin = 'uid-admin';
    const viewer = 'uid-viewer';
    const common = {
      title: 'إعلان الويب',
      art: 'leaders',
      sortOrder: -200,
      active: true,
    };
    const targetUrl = 'https://promo.example.test/week?event=4';
    for (const url of ['javascript:alert(1)', 'http://promo.example.test', 'https://name:secret@promo.example.test']) {
      const invalid = await request(admin, 'POST', '/admin/banners', { ...common, targetUrl: url }, 'invalid-web-test');
      expect(invalid.statusCode).toBe(400);
      expect(invalid.json().error).toBe('invalid_banner_target');
    }
    const linked = await request(admin, 'POST', '/admin/banners', { ...common, targetUrl }, 'external-web-test');
    expect(linked.statusCode).toBe(201);
    expect(linked.json().targetUrl).toBe(targetUrl);
    const catalog = (await request(viewer, 'GET', '/banners')).json().banners;
    expect(catalog).toContainEqual(expect.objectContaining({ id: linked.json().id, targetUrl }));
    expect((await app.inject({ method: 'GET', url: '/ads/' + linked.json().id })).statusCode).toBe(404);

    const hosted = {
      ...common,
      pageTitle: 'تحدي <strong>الموسم</strong>',
      pageBody: 'مرحبا <script>alert(1)</script>',
      pageImagePath: 'https://assets.example.test/cover.webp',
    };
    const saved = await request(admin, 'POST', '/admin/banners', hosted, 'hosted-web-test');
    expect(saved.statusCode).toBe(201);
    const id = saved.json().id;
    const page = await app.inject({ method: 'GET', url: '/ads/' + id });
    expect(page.statusCode).toBe(200);
    expect(page.headers['content-type']).toContain('text/html');
    expect(page.headers['cache-control']).toBe('no-store');
    expect(page.headers['content-security-policy']).toContain("default-src 'none'");
    expect(page.body).toContain('lang="ar" dir="rtl"');
    expect(page.body).toContain('&lt;strong&gt;الموسم&lt;/strong&gt;');
    expect(page.body).toContain('&lt;script&gt;alert(1)&lt;/script&gt;');
    expect(page.body).not.toContain('<script>');
    expect(page.body).toContain('src="https://assets.example.test/cover.webp"');

    expect((await request(admin, 'PUT', '/admin/banners/' + id, { ...hosted, active: false })).statusCode).toBe(200);
    expect((await app.inject({ method: 'GET', url: '/ads/' + id })).statusCode).toBe(404);
  });

});
