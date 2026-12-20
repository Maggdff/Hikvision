import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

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

d('room themes and synchronized music (Postgres)', () => {
  let pool: pg.Pool;
  let app: ReturnType<typeof buildApp>;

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
    await pool.query('TRUNCATE rooms, room_themes, music_tracks CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), adminUids: ['uid-admin'], assetsBaseUrl: 'https://cdn.example/a' });
  });

  const call = (uid: string, method: 'GET' | 'POST' | 'PUT' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  async function seedCatalog() {
    expect((await call('uid-admin', 'PUT', '/admin/themes/night', { nameAr: 'ليل', nameEn: 'Night', imagePath: 'themes/night.webp' })).statusCode).toBe(204);
    expect((await call('uid-admin', 'PUT', '/admin/tracks/song1', { title: 'أغنية', artist: 'فنان', path: 'music/song1.mp3' })).statusCode).toBe(204);
  }
  async function room() {
    const id = (await call('uid-o', 'POST', '/rooms', { title: 'غرفة الموسيقى' })).json().id as string;
    await call('uid-o', 'POST', `/rooms/${id}/join`);
    await call('uid-m', 'POST', `/rooms/${id}/join`);
    return id;
  }

  it('admin manages themes and tracks; public catalog exposes URLs; others are forbidden', async () => {
    expect((await call('uid-m', 'PUT', '/admin/themes/night', { nameAr: 'ليل', nameEn: 'Night' })).statusCode).toBe(403);
    expect((await call('uid-admin', 'PUT', '/admin/tracks/x', { title: 'بلا مسار' })).statusCode).toBe(400);
    expect((await call('uid-admin', 'PUT', '/admin/themes/Bad-Id', { nameAr: 'ا', nameEn: 'a' })).statusCode).toBe(400);
    await seedCatalog();
    const cat = (await call('uid-m', 'GET', '/catalog')).json();
    expect(cat.themes[0].imageUrl).toMatch(/^https:\/\/cdn\.example\/a\/themes\/night\.webp\?v=\d+$/);
    expect(cat.tracks[0]).toMatchObject({ id: 'song1', title: 'أغنية', artist: 'فنان' });
    expect(cat.tracks[0].url).toMatch(/music\/song1\.mp3\?v=/);
    await call('uid-admin', 'PUT', '/admin/tracks/song1', { active: false });
    expect((await call('uid-m', 'GET', '/catalog')).json().tracks).toHaveLength(0);
  });

  it('only the owner sets the theme; unknown themes are rejected; state exposes it', async () => {
    await seedCatalog();
    const id = await room();
    expect((await call('uid-m', 'PUT', `/rooms/${id}/theme`, { themeId: 'night' })).statusCode).toBe(403);
    expect((await call('uid-o', 'PUT', `/rooms/${id}/theme`, { themeId: 'nope' })).statusCode).toBe(404);
    expect((await call('uid-o', 'PUT', `/rooms/${id}/theme`, { themeId: 'night' })).statusCode).toBe(204);
    expect((await call('uid-m', 'GET', `/rooms/${id}`)).json().themeId).toBe('night');
    expect((await call('uid-o', 'PUT', `/rooms/${id}/theme`, { themeId: null })).statusCode).toBe(204);
    expect((await call('uid-m', 'GET', `/rooms/${id}`)).json().themeId).toBeNull();
  });

  it('music: staff controls play/pause/resume/stop; everyone sees the same server-timed state', async () => {
    await seedCatalog();
    const id = await room();
    expect((await call('uid-m', 'GET', `/rooms/${id}`)).json().music).toBeNull();
    const denied = await call('uid-m', 'POST', `/rooms/${id}/music`, { action: 'play', trackId: 'song1' });
    expect(denied.statusCode).toBe(403);
    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'play', trackId: 'nope' })).statusCode).toBe(404);
    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'play', trackId: 'song1' })).statusCode).toBe(204);

    const a = (await call('uid-m', 'GET', `/rooms/${id}`)).json().music;
    expect(a).toMatchObject({ trackId: 'song1', playing: true });
    expect(a.positionMs).toBeGreaterThanOrEqual(0);
    expect(a.positionMs).toBeLessThan(5000);
    expect(a.serverTimeMs).toBeGreaterThan(1_600_000_000_000);

    await new Promise((r) => setTimeout(r, 300));
    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'pause' })).statusCode).toBe(204);
    const p1 = (await call('uid-m', 'GET', `/rooms/${id}`)).json().music;
    expect(p1.playing).toBe(false);
    expect(p1.positionMs).toBeGreaterThanOrEqual(250);
    await new Promise((r) => setTimeout(r, 200));
    const p2 = (await call('uid-m', 'GET', `/rooms/${id}`)).json().music;
    expect(p2.positionMs).toBe(p1.positionMs); // متوقفة: الموضع ثابت

    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'pause' })).statusCode).toBe(409);
    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'resume' })).statusCode).toBe(204);
    const r1 = (await call('uid-m', 'GET', `/rooms/${id}`)).json().music;
    expect(r1.playing).toBe(true);
    expect(r1.positionMs).toBeGreaterThanOrEqual(p1.positionMs);

    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'bogus' })).statusCode).toBe(400);
    expect((await call('uid-o', 'POST', `/rooms/${id}/music`, { action: 'stop' })).statusCode).toBe(204);
    expect((await call('uid-m', 'GET', `/rooms/${id}`)).json().music).toBeNull();
  });
});
