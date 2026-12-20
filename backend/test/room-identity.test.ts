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
  calls: string[] = [];
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {}
  async muteParticipant(_r: string, uid: string) { this.calls.push(`mute:${uid}`); }
  async removeParticipant(_r: string, uid: string) { this.calls.push(`remove:${uid}`); }
  async closeRoom(r: string) { this.calls.push(`close:${r}`); }
}

class FakeStore {
  files = new Map<string, number>();
  async put(path: string, bytes: Buffer) { this.files.set(path, bytes.length); }
  async remove(path: string) { this.files.delete(path); }
  publicUrl(path: string) { return `https://store.example/${path}`; }
}
const jpeg = () => { const b = Buffer.alloc(5000, 7); b[0] = 0xff; b[1] = 0xd8; b[2] = 0xff; return b; };

d('room identity: title, image, moderators (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>; let store: FakeStore;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    store = new FakeStore();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice(), photoStore: store as any });
  });
  const call = (uid: string, method: 'GET' | 'POST' | 'PUT' | 'DELETE', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const mk = async () => (await call('o', 'POST', '/rooms', { title: 'غرفة الاختبار' })).json().id as string;

  it('only the owner renames; title is validated', async () => {
    const id = await mk();
    await call('g', 'POST', `/rooms/${id}/join`);
    expect((await call('g', 'PUT', `/rooms/${id}/title`, { title: 'اسم جديد' })).statusCode).toBe(403);
    expect((await call('o', 'PUT', `/rooms/${id}/title`, { title: 'ab' })).statusCode).toBe(400);
    expect((await call('o', 'PUT', `/rooms/${id}/title`, { title: '  اسم جديد  ' })).json().title).toBe('اسم جديد');
    expect((await call('g', 'GET', `/rooms/${id}`)).json().title).toBe('اسم جديد');
  });

  it('owner uploads a room image; the old file is removed; others cannot; bad bytes rejected', async () => {
    const id = await mk();
    await call('g', 'POST', `/rooms/${id}/join`);
    const up = (uid: string, bytes: Buffer) => app.inject({ method: 'POST', url: `/v1/rooms/${id}/image`, headers: { authorization: `Bearer ${uid}`, 'content-type': 'image/jpeg' }, payload: bytes });
    expect((await up('g', jpeg())).statusCode).toBe(403);
    expect((await up('o', Buffer.alloc(5000, 1))).statusCode).toBe(400);
    const r1 = await up('o', jpeg());
    expect(r1.statusCode).toBe(201);
    expect((await call('g', 'GET', `/rooms/${id}`)).json().imageUrl).toBe(r1.json().url);
    await new Promise((r) => setTimeout(r, 5));
    await up('o', jpeg());
    expect(store.files.size).toBe(1);
    const list = (await call('g', 'GET', '/rooms')).json().rooms.find((x: any) => x.id === id);
    expect(list.imageUrl).toMatch(/^https:\/\/store\.example\/rooms\//);
  });

  it('moderators appear in state and are capped at 12', async () => {
    const id = await mk();
    for (let i = 1; i <= 13; i++) await call(`m${i}`, 'POST', `/rooms/${id}/join`);
    for (let i = 1; i <= 12; i++) expect((await call('o', 'PUT', `/rooms/${id}/moderators/m${i}`)).statusCode).toBe(204);
    expect((await call('o', 'PUT', `/rooms/${id}/moderators/m13`)).statusCode).toBe(409);
    expect((await call('o', 'PUT', `/rooms/${id}/moderators/m1`)).statusCode).toBe(204); // إعادة تعيين نفسه لا تُحسب
    expect(((await call('o', 'GET', `/rooms/${id}`)).json().moderators as string[]).length).toBe(12);
    await call('o', 'DELETE', `/rooms/${id}/moderators/m2`);
    expect((await call('o', 'PUT', `/rooms/${id}/moderators/m13`)).statusCode).toBe(204);
  });

  it('room settings persist per owner across close and re-create', async () => {
    const id = await mk();
    await call('m1', 'POST', `/rooms/${id}/join`);
    await call('m2', 'POST', `/rooms/${id}/join`);
    await call('o', 'PUT', `/rooms/${id}/moderators/m1`);
    await call('o', 'PUT', `/rooms/${id}/moderators/m2`);
    await call('o', 'DELETE', `/rooms/${id}/moderators/m2`);
    await call('o', 'PUT', `/rooms/${id}/seat-mode`, { maxSeats: 12 });
    await call('o', 'PUT', `/rooms/${id}/lock`, { approval: true });
    await call('o', 'PUT', `/rooms/${id}/lock`, { chat: true });
    const img = await app.inject({ method: 'POST', url: `/v1/rooms/${id}/image`, headers: { authorization: 'Bearer o', 'content-type': 'image/jpeg' }, payload: jpeg() });
    const theme = (await call('o', 'GET', `/rooms/${id}`)).json().themeId as string | null;
    expect((await call('o', 'GET', '/me/room-profile')).json().profile).toBeNull();
    expect((await call('o', 'GET', '/me/room')).json().room).toMatchObject({ id });
    expect((await call('o', 'POST', `/rooms/${id}/leave`)).statusCode).toBeLessThan(300);
    expect((await call('o', 'GET', '/me/room')).json().room).toBeNull();
    const prof = (await call('o', 'GET', '/me/room-profile')).json().profile;
    expect(prof).toMatchObject({ title: 'غرفة الاختبار', maxSeats: 12, seatApproval: true, chatLocked: true, imageUrl: img.json().url });
    const id2 = (await call('o', 'POST', '/rooms', { title: 'اسم آخر للغرفة' })).json().id as string;
    const st = (await call('o', 'GET', `/rooms/${id2}`)).json();
    expect(st.moderators).toEqual(['m1']);
    expect(st.isPrivate).toBe(false);
    expect(st).toMatchObject({ title: 'اسم آخر للغرفة', maxSeats: 12, seatApproval: true, chatLocked: true, entryLocked: false, imageUrl: img.json().url, themeId: theme });
    // اختيار صريح للوضع عند الإنشاء يغلب المحفوظ
    await call('o', 'POST', `/rooms/${id2}/leave`);
    const id3 = (await call('o', 'POST', '/rooms', { title: 'غرفة ثالثة', maxSeats: 5 })).json();
    expect(id3.maxSeats).toBe(5);
  });
});
