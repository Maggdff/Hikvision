import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';
import { RoomService } from '../src/rooms/service.js';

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

d('presence, ghost cleanup, self-mute (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>; let voice: FakeVoice; let svc: RoomService;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); await (async () => { const z = new pg.Client({ connectionString: url }); await z.connect(); await z.query('ALTER TABLE rooms ALTER COLUMN seat_approval SET DEFAULT true'); await z.end(); })(); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    voice = new FakeVoice();
    app = buildApp({ pool, verifier: new FakeVerifier(), voice });
    svc = new RoomService(pool, voice);
  });
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });
  const age = (roomId: string, uid: string, secs: number) =>
    pool.query(`UPDATE room_presence SET last_seen = now() - make_interval(secs => $3) WHERE room_id=$1 AND uid=$2`, [roomId, uid, secs]);

  async function seated(owner: string, guest: string) {
    const id = (await call(owner, 'POST', '/rooms', { title: 'غرفة الاختبار' })).json().id as string;
    await call(guest, 'POST', `/rooms/${id}/join`);
    const rq = (await call(guest, 'POST', `/rooms/${id}/seat-requests`)).json();
    await call(owner, 'POST', `/rooms/${id}/seat-requests/${rq.id}/approve`);
    return id;
  }

  it('heartbeat reports the current seat and requires prior join', async () => {
    const id = await seated('uid-o', 'uid-g');
    expect((await call('uid-x', 'POST', `/rooms/${id}/presence`)).statusCode).toBe(403);
    const r = (await call('uid-g', 'POST', `/rooms/${id}/presence`)).json();
    expect(r.seat).toBe(1);
  });

  it('sweep frees the seat of a user whose heartbeat stopped and removes them from voice', async () => {
    const id = await seated('uid-o', 'uid-g');
    await age(id, 'uid-g', 120);
    await pool.query(`UPDATE room_seats SET seated_at = now() - interval '5 minutes' WHERE room_id=$1`, [id]);
    const r = await svc.sweepPresence(45);
    expect(r.releasedSeats).toBe(1);
    expect(voice.calls).toContain('remove:uid-g');
    const st = (await call('uid-o', 'GET', `/rooms/${id}`)).json();
    expect(st.seats.map((x: any) => x.uid)).toEqual(['uid-o']);
    // العميل العائد يكتشف أنه أُزيل من المقعد
    expect((await call('uid-g', 'POST', `/rooms/${id}/presence`)).json().seat).toBeNull();
  });

  it('a user with fresh heartbeats keeps the seat', async () => {
    const id = await seated('uid-o', 'uid-g');
    await pool.query(`UPDATE room_seats SET seated_at = now() - interval '5 minutes' WHERE room_id=$1`, [id]);
    await age(id, 'uid-g', 10);
    expect((await svc.sweepPresence(45)).releasedSeats).toBe(0);
  });

  it('closes a room whose owner disappeared, and the list no longer shows it', async () => {
    const id = await seated('uid-o', 'uid-g');
    await pool.query(`UPDATE rooms SET created_at = now() - interval '10 minutes' WHERE id=$1`, [id]);
    await age(id, 'uid-o', 300);
    // القائمة نفسها تخفي الغرفة الميتة حتى قبل التنظيف
    const list = (await call('uid-g', 'GET', '/rooms')).json().rooms as any[];
    expect(list.find((x) => x.id === id)).toBeUndefined();
    await svc.sweepPresence(45); // قد يكون التنظيف الكسول أغلقها فعلاً؛ المهم النتيجة
    expect(voice.calls).toContain(`close:${id}`);
    expect((await call('uid-g', 'GET', `/rooms/${id}`)).statusCode).toBe(404);
    // يستطيع المالك فتح غرفة جديدة
    expect((await call('uid-o', 'POST', '/rooms', { title: 'غرفة جديدة' })).statusCode).toBe(201);
  });

  it('new rooms are listed during the grace period and dead seats are not counted', async () => {
    const id = await seated('uid-o', 'uid-g');
    await age(id, 'uid-g', 300);
    await pool.query(`UPDATE room_seats SET seated_at = now() - interval '5 minutes' WHERE room_id=$1`, [id]);
    const row = ((await call('uid-x', 'GET', '/rooms')).json().rooms as any[]).find((x) => x.id === id);
    expect(row).toBeDefined();
    expect(row.seatedCount).toBe(1);
    expect(row.seated.map((x: any) => x.uid)).toEqual(['uid-o']);
  });

  it('explicit leave frees the seat; the owner leaving closes the room; leaving twice is fine', async () => {
    const id = await seated('uid-o', 'uid-g');
    const l = (await call('uid-g', 'POST', `/rooms/${id}/leave`)).json();
    expect(l.closed).toBe(false);
    expect(voice.calls).toContain('remove:uid-g');
    expect((await call('uid-o', 'GET', `/rooms/${id}`)).json().seats).toHaveLength(1);
    expect((await call('uid-g', 'POST', `/rooms/${id}/leave`)).statusCode).toBe(200);
    const o = (await call('uid-o', 'POST', `/rooms/${id}/leave`)).json();
    expect(o.closed).toBe(true);
    expect((await call('uid-o', 'GET', `/rooms/${id}`)).statusCode).toBe(404);
    expect((await call('uid-o', 'POST', `/rooms/${id}/leave`)).statusCode).toBe(200);
  });

  it('seated users, including the owner, can mute themselves; non-seated cannot', async () => {
    const id = await seated('uid-o', 'uid-g');
    expect((await call('uid-o', 'POST', `/rooms/${id}/seat/mute`)).json().ok).toBe(true);
    expect((await call('uid-g', 'POST', `/rooms/${id}/seat/mute`)).json().ok).toBe(true);
    expect(voice.calls).toEqual(expect.arrayContaining(['mute:uid-o', 'mute:uid-g']));
    await call('uid-x', 'POST', `/rooms/${id}/join`);
    expect((await call('uid-x', 'POST', `/rooms/${id}/seat/mute`)).statusCode).toBe(409);
  });
});
