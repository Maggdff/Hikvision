import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';
import type { ObjectStore } from '../src/photos/service.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;

class FakeVerifier implements TokenVerifier {
  async verify(t: string) { return { uid: t }; }
}
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant() {}
  async removeParticipant() {}
  async closeRoom() {}
}
class FakeStore implements ObjectStore {
  files = new Map<string, number>();
  async put(path: string, bytes: Buffer) { this.files.set(path, bytes.length); }
  async remove(path: string) { this.files.delete(path); }
  publicUrl(path: string) { return `https://store.example/avatars/${path}`; }
}

const jpeg = (n = 5000) => { const b = Buffer.alloc(n, 7); b[0] = 0xff; b[1] = 0xd8; b[2] = 0xff; return b; };

d('profile photos (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  let store: FakeStore;

  beforeAll(async () => {
    const admin = new pg.Client({ connectionString: url });
    await admin.connect();
    await admin.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
    await admin.end();
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url, max: 5 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE user_photos');
    store = new FakeStore();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), photoStore: store });
  });

  const up = (uid: string, slot: number | string, payload: Buffer, type = 'image/jpeg') =>
    app.inject({ method: 'POST', url: `/v1/me/photos/${slot}`, headers: { authorization: `Bearer ${uid}`, 'content-type': type }, payload });
  const get = (uid: string, target: string) =>
    app.inject({ method: 'GET', url: `/v1/users/${target}/photos`, headers: { authorization: `Bearer ${uid}` } });

  it('uploads, lists for anyone, replaces (old file removed) and deletes', async () => {
    const a = await up('uid-a', 0, jpeg());
    expect(a.statusCode).toBe(201);
    expect(a.json().url).toMatch(/^https:\/\/store\.example\/avatars\/uid-a\/0-[a-z0-9]+\.jpg$/);
    expect((await up('uid-a', 2, jpeg())).statusCode).toBe(201);
    expect((await get('uid-b', 'uid-a')).json().photos.map((p: { slot: number }) => p.slot)).toEqual([0, 2]);
    expect(store.files.size).toBe(2);
    await new Promise((r) => setTimeout(r, 5));
    expect((await up('uid-a', 0, jpeg(6000))).statusCode).toBe(201);
    expect(store.files.size).toBe(2); // القديم حُذف
    expect((await app.inject({ method: 'DELETE', url: '/v1/me/photos/0', headers: { authorization: 'Bearer uid-a' } })).statusCode).toBe(204);
    expect((await get('uid-b', 'uid-a')).json().photos).toHaveLength(1);
    expect(store.files.size).toBe(1);
  });

  it('rejects bad slots, non-JPEG bytes, tiny/huge files and wrong content type', async () => {
    expect((await up('uid-a', 4, jpeg())).statusCode).toBe(400);
    expect((await up('uid-a', 'x', jpeg())).statusCode).toBe(400);
    expect((await up('uid-a', 0, Buffer.alloc(5000, 1))).statusCode).toBe(400);
    expect((await up('uid-a', 0, jpeg(100))).statusCode).toBe(400);
    expect((await up('uid-a', 0, jpeg(1_600_000))).statusCode).toBe(413);
    expect((await up('uid-a', 0, jpeg(), 'text/plain')).statusCode).toBeGreaterThanOrEqual(400);
    // الترويسة png لكن البايتات JPEG: يُقبل حسب التوقيع الفعلي فقط
    const png = Buffer.alloc(5000, 3); Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]).copy(png);
    expect((await up('uid-a', 3, png, 'image/png')).statusCode).toBe(201);
    expect([...store.files.keys()].some((k) => k.endsWith('.png'))).toBe(true);
    await app.inject({ method: 'DELETE', url: '/v1/me/photos/3', headers: { authorization: 'Bearer uid-a' } });
    expect(store.files.size).toBe(0);
  });

  it('keeps small valid PNG avatars available across profile reads',async()=>{
    const bytes=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAusB9Wl2nWsAAAAASUVORK5CYII=','base64');
    const result=await up('uid-a',0,bytes,'image/png');
    expect(result.statusCode).toBe(201);
    expect((await get('uid-b','uid-a')).json()).toMatchObject({storageEnabled:true,photos:[result.json()]});
    await app.inject({method:'DELETE',url:'/v1/me/photos/0',headers:{authorization:'Bearer uid-a'}});
  });

  it('users only touch their own photos; storage missing gives 503', async () => {
    await up('uid-a', 0, jpeg());
    await app.inject({ method: 'DELETE', url: '/v1/me/photos/0', headers: { authorization: 'Bearer uid-b' } });
    expect((await get('uid-b', 'uid-a')).json().photos).toHaveLength(1);
    const bare = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
    const r = await bare.inject({ method: 'POST', url: '/v1/me/photos/0', headers: { authorization: 'Bearer uid-a', 'content-type': 'image/jpeg' }, payload: jpeg() });
    expect(r.statusCode).toBe(503);
    expect(r.json().error).toBe('storage_not_configured');
    await bare.close();
  });
});
