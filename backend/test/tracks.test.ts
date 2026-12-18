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
  files = new Map<string, string>();
  async put(path: string, bytes: Buffer, type: string) { this.files.set(path, `${type}:${bytes.length}`); }
  async remove(path: string) { this.files.delete(path); }
  publicUrl(path: string) { return `https://store.example/avatars/${path}`; }
}

const mp3 = (n = 50_000) => { const b = Buffer.alloc(n, 5); Buffer.from('ID3').copy(b); return b; };

d('room-uploaded music (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;
  let store: FakeStore;

  beforeAll(async () => {
    const admin = new pg.Client({ connectionString: url });
    await admin.connect();
    await admin.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');
    await admin.end();
    await migrate(url!);
    pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    store = new FakeStore();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), photoStore: store });
  });

  const call = (uid: string, method: 'GET' | 'POST' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const upload = (uid: string, rid: string, payload: Buffer, title = 'أغنيتي', type = 'audio/mpeg') =>
    app.inject({ method: 'POST', url: `/v1/rooms/${rid}/tracks?title=${encodeURIComponent(title)}`, headers: { authorization: `Bearer ${uid}`, 'content-type': type }, payload });

  async function room() {
    const id = (await call('uid-o', 'POST', '/rooms', { title: 'غرفة' })).json().id as string;
    await call('uid-o', 'POST', `/rooms/${id}/join`);
    await call('uid-m', 'POST', `/rooms/${id}/join`);
    return id;
  }

  it('host uploads from the device, everyone gets the same URL, playback is synchronized', async () => {
    const rid = await room();
    const up = await upload('uid-o', rid, mp3(), '  أغنية   جميلة ');
    expect(up.statusCode).toBe(201);
    expect(up.json()).toMatchObject({ title: 'أغنية جميلة', uploaderUid: 'uid-o' });
    expect(up.json().url).toMatch(new RegExp(`^https://store\\.example/avatars/music/${rid}/[0-9a-f]{16}\\.mp3$`));
    const id = up.json().id as string;
    expect((await call('uid-o', 'GET', `/rooms/${rid}/tracks`)).json().tracks).toHaveLength(1);

    expect((await call('uid-o', 'POST', `/rooms/${rid}/music`, { action: 'play', roomTrackId: id })).statusCode).toBe(204);
    const m = (await call('uid-m', 'GET', `/rooms/${rid}`)).json().music;
    expect(m).toMatchObject({ trackId: id, source: 'room', title: 'أغنية جميلة', playing: true });
    expect(m.url).toBe(up.json().url);
    expect(m.roomPath).toBeUndefined();
    expect(m.positionMs).toBeLessThan(5000);

    // الإيقاف المؤقت والاستئناف يعملان لمقاطع الغرفة كما للمكتبة
    expect((await call('uid-o', 'POST', `/rooms/${rid}/music`, { action: 'pause' })).statusCode).toBe(204);
    expect((await call('uid-m', 'GET', `/rooms/${rid}`)).json().music.playing).toBe(false);
  });

  it('an ordinary member cannot upload, list, play or delete', async () => {
    const rid = await room();
    const r = await upload('uid-m', rid, mp3());
    expect(r.statusCode).toBe(403);
    expect(r.json().error).toBe('staff_only');
    const t = (await upload('uid-o', rid, mp3())).json().id as string;
    expect((await call('uid-m', 'GET', `/rooms/${rid}/tracks`)).statusCode).toBe(403);
    expect((await call('uid-m', 'POST', `/rooms/${rid}/music`, { action: 'play', roomTrackId: t })).statusCode).toBe(403);
    expect((await call('uid-m', 'DELETE', `/rooms/${rid}/tracks/${t}`)).statusCode).toBe(403);
    expect(store.files.size).toBe(1);
  });

  it('validates audio by its real bytes: type, size, title and per-room limit', async () => {
    const rid = await room();
    expect((await upload('uid-o', rid, Buffer.alloc(50_000, 1))).statusCode).toBe(400);   // ليس صوتاً
    expect((await upload('uid-o', rid, mp3(100))).statusCode).toBe(400);                   // صغير جداً
    expect((await upload('uid-o', rid, mp3(21_500_000))).statusCode).toBe(413);            // كبير جداً
    expect((await upload('uid-o', rid, mp3(), '   ')).statusCode).toBe(400);               // عنوان فارغ
    const m4a = Buffer.alloc(50_000, 2); Buffer.from('ftypM4A ').copy(m4a, 4);
    expect((await upload('uid-o', rid, m4a, 'م4أ', 'audio/mp4')).statusCode).toBe(201);
    expect([...store.files.values()][0]).toMatch(/^audio\/mp4:/);
    for (let i = 0; i < 14; i++) expect((await upload('uid-o', rid, mp3(), `t${i}`)).statusCode).toBe(201);
    const over = await upload('uid-o', rid, mp3(), 'زائد');
    expect(over.statusCode).toBe(409);
    expect(over.json().error).toBe('tracks_limit');
  });

  it("a room's track cannot be played in another room; deleting the playing track stops the music", async () => {
    const r1 = await room();
    const r2 = (await call('uid-x', 'POST', '/rooms', { title: 'أخرى' })).json().id as string;
    const t = (await upload('uid-o', r1, mp3())).json().id as string;
    expect((await call('uid-x', 'POST', `/rooms/${r2}/music`, { action: 'play', roomTrackId: t })).statusCode).toBe(404);
    await call('uid-o', 'POST', `/rooms/${r1}/music`, { action: 'play', roomTrackId: t });
    expect((await call('uid-o', 'DELETE', `/rooms/${r1}/tracks/${t}`)).statusCode).toBe(204);
    expect(store.files.size).toBe(0);
    expect((await call('uid-m', 'GET', `/rooms/${r1}`)).json().music).toBeNull();
  });

  it('closing the room removes its uploaded files', async () => {
    const rid = await room();
    await upload('uid-o', rid, mp3());
    await upload('uid-o', rid, mp3());
    expect(store.files.size).toBe(2);
    expect((await call('uid-o', 'POST', `/rooms/${rid}/close`)).statusCode).toBe(200);
    await new Promise((r) => setTimeout(r, 100));
    expect(store.files.size).toBe(0);
  });

  it('without storage configured uploading answers 503', async () => {
    const bare = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
    const rid = (await bare.inject({ method: 'POST', url: '/v1/rooms', headers: { authorization: 'Bearer uid-o' }, payload: { title: 'غرفة بلا تخزين' } })).json().id as string;
    const r = await bare.inject({ method: 'POST', url: `/v1/rooms/${rid}/tracks?title=x`, headers: { authorization: 'Bearer uid-o', 'content-type': 'audio/mpeg' }, payload: mp3() });
    expect(r.statusCode).toBe(503);
    await bare.close();
  });
});
