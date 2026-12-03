import pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';

export const PK_MINUTES = [3, 5, 10];
const INVITE_TTL_S = 60; // الدعوة تنتهي بعد دقيقة
const RESULT_SHOW_S = 120; // تبقى النتيجة ظاهرة دقيقتين

export interface PkView {
  id: string;
  status: 'pending' | 'active' | 'ended';
  side: 'a' | 'b'; // موقع هذه الغرفة (a = المُرسِل)
  other: { roomId: string; title: string; ownerUid: string };
  mine: number;
  theirs: number;
  durationS: number;
  endsAt: string | null;
  expiresAt: string | null; // لدعوة معلّقة
  result: 'win' | 'lose' | 'draw' | null;
}

/** تحدّي PK بين غرفتين. الحَكَم الخادم: النقاط من سجل الهدايا الفعلي ضمن نافذة التحدي. */
export class PkService {
  constructor(private readonly pool: pg.Pool) {}

  /** ينهي التحديات المنتهية والدعوات القديمة (كسول، عند أي قراءة/كتابة). */
  private async settle(c: pg.Pool | pg.PoolClient) {
    await c.query(`UPDATE room_pk SET status = 'ended' WHERE status = 'active' AND ends_at <= now()`);
    await c.query(`UPDATE room_pk SET status = 'cancelled' WHERE status = 'pending' AND created_at < now() - make_interval(secs => $1)`, [INVITE_TTL_S]);
    await c.query(
      `UPDATE room_pk SET status = 'ended'
        WHERE status IN ('pending','active') AND (
          EXISTS (SELECT 1 FROM rooms r WHERE r.id = room_a AND r.status <> 'open') OR
          EXISTS (SELECT 1 FROM rooms r WHERE r.id = room_b AND r.status <> 'open'))`,
    );
  }

  private async owner(c: pg.Pool | pg.PoolClient, roomId: string) {
    const r = await c.query(`SELECT owner_uid, title, (password_hash IS NOT NULL) AS priv FROM rooms WHERE id = $1 AND status = 'open'`, [roomId]);
    if (!r.rows[0]) throw notFound('room_not_found');
    return r.rows[0] as { owner_uid: string; title: string; priv: boolean };
  }

  private async score(c: pg.Pool | pg.PoolClient, roomId: string, from: Date, to: Date): Promise<number> {
    const r = await c.query(
      `SELECT COALESCE(SUM(price_coins),0)::bigint AS s FROM room_gifts WHERE room_id = $1 AND created_at >= $2 AND created_at < $3`,
      [roomId, from, to],
    );
    return Number(r.rows[0].s);
  }

  async start(actor: string, roomId: string, targetRoomId: string, minutes: number): Promise<{ id: string }> {
    if (!PK_MINUTES.includes(minutes)) throw badRequest('invalid_duration');
    if (roomId === targetRoomId) throw badRequest('invalid_target');
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await this.settle(c);
      const me = await this.owner(c, roomId);
      if (me.owner_uid !== actor) throw forbidden('owner_only');
      const other = await this.owner(c, targetRoomId);
      if (other.priv) throw forbidden('target_private');
      if (other.owner_uid === actor) throw badRequest('invalid_target');
      const busy = await c.query(
        `SELECT 1 FROM room_pk WHERE status IN ('pending','active') AND (room_a = ANY($1::uuid[]) OR room_b = ANY($1::uuid[])) LIMIT 1`,
        [[roomId, targetRoomId]],
      );
      if (busy.rowCount) throw conflict('pk_busy');
      const r = await c.query(
        `INSERT INTO room_pk(room_a, room_b, status, duration_s) VALUES ($1,$2,'pending',$3) RETURNING id`,
        [roomId, targetRoomId, minutes * 60],
      );
      await c.query('COMMIT');
      return { id: r.rows[0].id as string };
    } catch (e) {
      await c.query('ROLLBACK').catch(() => {});
      throw e;
    } finally {
      c.release();
    }
  }

  /** رد المدعوّ (مالك الغرفة ب) أو إلغاء المرسِل (مالك أ) أو إنهاء مبكر. */
  async respond(actor: string, roomId: string, pkId: string, action: 'accept' | 'decline' | 'cancel'): Promise<{ ok: true }> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await this.settle(c);
      const p = (await c.query('SELECT * FROM room_pk WHERE id = $1 FOR UPDATE', [pkId])).rows[0];
      if (!p || (p.room_a !== roomId && p.room_b !== roomId)) throw notFound('pk_not_found');
      const me = await this.owner(c, roomId);
      if (me.owner_uid !== actor) throw forbidden('owner_only');
      const isB = p.room_b === roomId;
      if (action === 'accept' || action === 'decline') {
        if (!isB || p.status !== 'pending') throw conflict('pk_not_pending');
        if (action === 'accept') {
          await c.query(`UPDATE room_pk SET status = 'active', started_at = now(), ends_at = now() + make_interval(secs => duration_s) WHERE id = $1`, [pkId]);
        } else {
          await c.query(`UPDATE room_pk SET status = 'declined' WHERE id = $1`, [pkId]);
        }
      } else {
        if (p.status !== 'pending' && p.status !== 'active') throw conflict('pk_not_open');
        await c.query(`UPDATE room_pk SET status = $2, ends_at = CASE WHEN status = 'active' THEN now() ELSE ends_at END WHERE id = $1`, [pkId, p.status === 'active' ? 'ended' : 'cancelled']);
      }
      await c.query('COMMIT');
      return { ok: true };
    } catch (e) {
      await c.query('ROLLBACK').catch(() => {});
      throw e;
    } finally {
      c.release();
    }
  }

  /** حالة PK لهذه الغرفة: الدعوة/التحدي الجاري، أو النتيجة الأخيرة قبل دقيقتين. */
  async forRoom(roomId: string): Promise<PkView | null> {
    await this.settle(this.pool);
    const r = await this.pool.query(
      `SELECT p.*, now() AS now FROM room_pk p
        WHERE (p.room_a = $1 OR p.room_b = $1)
          AND (p.status IN ('pending','active') OR (p.status = 'ended' AND p.ends_at > now() - make_interval(secs => $2)))
        ORDER BY p.created_at DESC LIMIT 1`,
      [roomId, RESULT_SHOW_S],
    );
    const p = r.rows[0];
    if (!p) return null;
    const side: 'a' | 'b' = p.room_a === roomId ? 'a' : 'b';
    const otherId = side === 'a' ? p.room_b : p.room_a;
    const o = await this.pool.query('SELECT id, title, owner_uid FROM rooms WHERE id = $1', [otherId]);
    let mine = 0, theirs = 0;
    if (p.started_at) {
      const to = p.status === 'ended' ? (p.ends_at as Date) : new Date(Math.min((p.ends_at as Date).getTime(), (p.now as Date).getTime()));
      mine = await this.score(this.pool, roomId, p.started_at, to);
      theirs = await this.score(this.pool, otherId, p.started_at, to);
    }
    const ended = p.status === 'ended';
    return {
      id: p.id,
      status: p.status,
      side,
      other: { roomId: otherId, title: (o.rows[0]?.title as string) ?? '', ownerUid: (o.rows[0]?.owner_uid as string) ?? '' },
      mine,
      theirs,
      durationS: p.duration_s,
      endsAt: p.ends_at ? (p.ends_at as Date).toISOString() : null,
      expiresAt: p.status === 'pending' ? new Date((p.created_at as Date).getTime() + INVITE_TTL_S * 1000).toISOString() : null,
      result: ended ? (mine > theirs ? 'win' : mine < theirs ? 'lose' : 'draw') : null,
    };
  }
}
