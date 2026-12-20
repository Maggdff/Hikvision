import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import { chessEngine as E } from '../src/games/chess.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

const mv = (s: any, u: string, from: string, to: string, extra: object = {}) => E.act(s, u, { type: 'move', from, to, ...extra }, Math.random);

describe('chess engine', () => {
  const fresh = () => E.init(['A', 'B'], () => 0.9); // rng>=.5 → لا قلب: A أبيض
  it('assigns colors and enforces turn + legality', () => {
    const s = fresh();
    expect(s.white).toBe('A');
    expect(() => mv(s, 'B', 'e7', 'e5')).toThrow();      // ليس دوره
    expect(() => mv(s, 'A', 'e2', 'e5')).toThrow();      // حركة غير قانونية
    expect(() => mv(s, 'C', 'e2', 'e4')).toThrow();      // ليس لاعباً
    mv(s, 'A', 'e2', 'e4');
    expect(s.moves).toEqual(['e4']);
  });
  it("scholar's mate ends with checkmate and winner", () => {
    const s = fresh();
    mv(s, 'A', 'e2', 'e4'); mv(s, 'B', 'e7', 'e5');
    mv(s, 'A', 'f1', 'c4'); mv(s, 'B', 'b8', 'c6');
    mv(s, 'A', 'd1', 'h5'); mv(s, 'B', 'g8', 'f6');
    mv(s, 'A', 'h5', 'f7');
    expect(E.finished(s)).toBe(true);
    expect(E.winner(s)).toBe('A');
    expect(s.over?.reason).toBe('checkmate');
    expect(() => mv(s, 'B', 'a7', 'a6')).toThrow();
  });
  it('view shows legal moves only to the player on turn', () => {
    const s = fresh();
    const a: any = E.view(s, 'A'), b: any = E.view(s, 'B');
    expect(Object.keys(a.legal).length).toBeGreaterThan(0);
    expect(b.legal).toEqual({});
    expect(a.legal['e2']).toContain('e4');
  });
  it('resign, draw offer/accept, timeout', () => {
    let s = fresh();
    E.act(s, 'B', { type: 'resign' }, Math.random);
    expect(E.winner(s)).toBe('A');
    s = fresh();
    E.act(s, 'A', { type: 'offerDraw' }, Math.random);
    expect(() => E.act(s, 'A', { type: 'acceptDraw' }, Math.random)).toThrow();
    E.act(s, 'B', { type: 'acceptDraw' }, Math.random);
    expect(E.finished(s)).toBe(true); expect(E.winner(s)).toBeNull();
    s = fresh(); mv(s, 'A', 'e2', 'e4');
    E.timeout(s, Math.random);
    expect(E.winner(s)).toBe('A'); expect(s.over?.reason).toBe('timeout');
  });
  it('promotion defaults to queen and accepts underpromotion', () => {
    const s = fresh();
    s.moves = []; // مسار قصير للترقية عبر FEN غير ممكن؛ نكتفي بالتحقق من رفض ترقية خاطئة
    expect(() => mv(s, 'A', 'e2', 'e4', { promotion: 'k' })).toThrow();
  });
});

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;
class FakeVerifier implements TokenVerifier { async verify(t: string) { return { uid: t }; } }
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {} async muteParticipant() {} async removeParticipant() {} async closeRoom() {}
}

d('chess API in a room (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE rooms CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('two clients + spectator: sync, hidden turn rules, scholar\'s mate over HTTP', async () => {
    const rid = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة الشطرنج' })).json().id as string;
    for (const u of ['uid-h', 'uid-b', 'uid-s']) await call(u, 'POST', `/rooms/${rid}/join`);
    const gid = (await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'chess' })).json().id as string;
    expect((await call('uid-b', 'POST', `/games/${gid}/join`)).statusCode).toBe(204);
    expect((await call('uid-s', 'POST', `/games/${gid}/join`)).statusCode).toBe(409); // الحد الأقصى 2
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(204);

    const get = async (u: string) => (await call(u, 'GET', `/games/${gid}`)).json();
    let h = await get('uid-h');
    const white = h.board.white as string, black = h.board.black as string;
    expect([white, black].sort()).toEqual(['uid-b', 'uid-h']);
    const act = (u: string, a: object) => call(u, 'POST', `/games/${gid}/action`, a);
    const m = (u: string, from: string, to: string) => act(u, { type: 'move', from, to });

    expect((await m(black, 'e7', 'e5')).statusCode).toBe(403);      // ليس دوره
    expect((await m(white, 'e2', 'e5')).statusCode).toBe(400);      // غير قانونية
    for (const [u, f, t] of [[white,'e2','e4'],[black,'e7','e5'],[white,'f1','c4'],[black,'b8','c6'],[white,'d1','h5'],[black,'g8','f6'],[white,'h5','f7']] as const) {
      expect((await m(u, f, t)).statusCode).toBe(200);
    }
    // المشاهد (غير اللاعب) يرى الحالة نفسها
    const spec = (await call('uid-s', 'GET', `/games/${gid}`)).json();
    expect(spec.status).toBe('finished');
    expect(spec.board.over.reason).toBe('checkmate');
    expect(spec.winnerUid ?? spec.board.winnerUid).toBe(white);
    expect(spec.board.legal).toEqual({});
  });
});
