import type pg from 'pg';
import { badRequest, forbidden, tooManyRequests } from '../errors.js';

export interface DmMessage { id: number; senderUid: string; body: string; createdAt: string; kind: 'text' | 'image' | 'voice'; mediaUrl: string | null; durationMs: number | null }
export interface DmThread { peerUid: string; lastBody: string; lastSenderUid: string; lastAt: string; unread: number; friend: boolean }

const pair = (a: string, b: string): [string, string] => (a < b ? [a, b] : [b, a]);

/** رسائل خاصة نصية: حد 500 حرف، 8 رسائل/10 ثوانٍ لكل مرسل، وحظر من الطرف الآخر. */
export class DmService {
  constructor(private readonly pool: pg.Pool, private readonly urlOf: (path: string) => string | null = () => null) {}

  async send(me: string, peer: string, body: string): Promise<DmMessage> {
    if (me === peer) throw badRequest('cannot_message_self');
    const text = typeof body === 'string' ? body.trim() : '';
    if (text.length < 1 || text.length > 500) throw badRequest('invalid_body');
    const blocked = await this.pool.query(
      `SELECT 1 FROM dm_blocks WHERE (blocker_uid = $1 AND blocked_uid = $2) OR (blocker_uid = $2 AND blocked_uid = $1)`,
      [peer, me],
    );
    if (blocked.rowCount) throw forbidden('dm_blocked');
    const recent = await this.pool.query(
      `SELECT count(*)::int AS n FROM dm_messages WHERE sender_uid = $1 AND created_at > now() - interval '10 seconds'`,
      [me],
    );
    if (recent.rows[0].n >= 8) throw tooManyRequests('rate_limited');
    const [a, b] = pair(me, peer);
    const r = await this.pool.query(
      `INSERT INTO dm_messages(user_a, user_b, sender_uid, body) VALUES ($1,$2,$3,$4) RETURNING id, created_at`,
      [a, b, me, text],
    );
    return { id: Number(r.rows[0].id), senderUid: me, body: text, createdAt: r.rows[0].created_at.toISOString(), kind: 'text', mediaUrl: null, durationMs: null };
  }

  /** رسالة صورة: المسار مخزّن من الخدمة بعد التحقق من الصورة. */
  async sendImage(me: string, peer: string, path: string): Promise<DmMessage> {
    if (me === peer) throw badRequest('cannot_message_self');
    const blocked = await this.pool.query(
      `SELECT 1 FROM dm_blocks WHERE (blocker_uid = $1 AND blocked_uid = $2) OR (blocker_uid = $2 AND blocked_uid = $1)`,
      [peer, me],
    );
    if (blocked.rowCount) throw forbidden('dm_blocked');
    const [a, b] = pair(me, peer);
    const r = await this.pool.query(
      `INSERT INTO dm_messages(user_a, user_b, sender_uid, body, kind, media_path) VALUES ($1,$2,$3,'📷 صورة','image',$4) RETURNING id, created_at`,
      [a, b, me, path],
    );
    return { id: Number(r.rows[0].id), senderUid: me, body: '📷 صورة', createdAt: r.rows[0].created_at.toISOString(), kind: 'image', mediaUrl: this.urlOf(path), durationMs: null };
  }

  async sendVoice(me: string, peer: string, path: string, ms: number): Promise<DmMessage> {
    if (me === peer) throw badRequest('cannot_message_self');
    if (!Number.isInteger(ms) || ms < 300 || ms > 120000) throw badRequest('invalid_duration');
    const blocked = await this.pool.query(
      `SELECT 1 FROM dm_blocks WHERE (blocker_uid = $1 AND blocked_uid = $2) OR (blocker_uid = $2 AND blocked_uid = $1)`,
      [peer, me],
    );
    if (blocked.rowCount) throw forbidden('dm_blocked');
    const [a, b] = pair(me, peer);
    const r = await this.pool.query(
      `INSERT INTO dm_messages(user_a, user_b, sender_uid, body, kind, media_path, duration_ms) VALUES ($1,$2,$3,'🎤 رسالة صوتية','voice',$4,$5) RETURNING id, created_at`,
      [a, b, me, path, ms],
    );
    return { id: Number(r.rows[0].id), senderUid: me, body: '🎤 رسالة صوتية', createdAt: r.rows[0].created_at.toISOString(), kind: 'voice', mediaUrl: this.urlOf(path), durationMs: ms };
  }

  /** رسائل المحادثة (الأحدث 50 أو ما بعد after). القراءة تعلّم المحادثة مقروءة. */
  async list(me: string, peer: string, after: number | null): Promise<DmMessage[]> {
    const [a, b] = pair(me, peer);
    const r = after === null
      ? await this.pool.query(
          `SELECT * FROM (SELECT id, sender_uid, body, created_at, kind, media_path, duration_ms FROM dm_messages WHERE user_a=$1 AND user_b=$2 ORDER BY id DESC LIMIT 50) t ORDER BY id`,
          [a, b],
        )
      : await this.pool.query(
          `SELECT id, sender_uid, body, created_at, kind, media_path, duration_ms FROM dm_messages WHERE user_a=$1 AND user_b=$2 AND id > $3 ORDER BY id LIMIT 100`,
          [a, b, after],
        );
    const msgs = r.rows.map((x) => ({
      id: Number(x.id), senderUid: x.sender_uid as string, body: x.body as string, createdAt: (x.created_at as Date).toISOString(),
      kind: (x.kind as 'text' | 'image' | 'voice'), mediaUrl: x.media_path ? this.urlOf(x.media_path as string) : null,
      durationMs: (x.duration_ms as number | null) ?? null,
    }));
    if (msgs.length) {
      await this.pool.query(
        `INSERT INTO dm_reads(uid, peer_uid, last_read_id) VALUES ($1,$2,$3)
         ON CONFLICT (uid, peer_uid) DO UPDATE SET last_read_id = GREATEST(dm_reads.last_read_id, EXCLUDED.last_read_id)`,
        [me, peer, msgs[msgs.length - 1]!.id],
      );
    }
    return msgs;
  }

  async threads(me: string): Promise<DmThread[]> {
    const r = await this.pool.query(
      `WITH mine AS (
         SELECT CASE WHEN user_a = $1 THEN user_b ELSE user_a END AS peer, id, sender_uid, body, created_at
           FROM dm_messages WHERE user_a = $1 OR user_b = $1
       ), last AS (
         SELECT DISTINCT ON (peer) peer, id, sender_uid, body, created_at FROM mine ORDER BY peer, id DESC
       )
       SELECT l.peer, l.sender_uid, l.body, l.created_at,
              EXISTS (SELECT 1 FROM follows a JOIN follows b ON b.follower_uid = a.followee_uid AND b.followee_uid = a.follower_uid
                       WHERE a.follower_uid = $1 AND a.followee_uid = l.peer) AS friend,
              (SELECT count(*)::int FROM mine m WHERE m.peer = l.peer AND m.sender_uid <> $1
                  AND m.id > COALESCE((SELECT last_read_id FROM dm_reads WHERE uid = $1 AND peer_uid = l.peer), 0)) AS unread
         FROM last l ORDER BY l.id DESC LIMIT 100`,
      [me],
    );
    return r.rows.map((x) => ({
      peerUid: x.peer as string, lastBody: x.body as string, lastSenderUid: x.sender_uid as string,
      lastAt: (x.created_at as Date).toISOString(), unread: x.unread as number, friend: x.friend as boolean,
    }));
  }

  async unreadTotal(me: string): Promise<number> {
    return (await this.threads(me)).reduce((n, t) => n + t.unread, 0);
  }

  async block(me: string, peer: string): Promise<void> {
    if (me === peer) throw badRequest('cannot_block_self');
    await this.pool.query(`INSERT INTO dm_blocks(blocker_uid, blocked_uid) VALUES ($1,$2) ON CONFLICT DO NOTHING`, [me, peer]);
  }

  async unblock(me: string, peer: string): Promise<void> {
    await this.pool.query(`DELETE FROM dm_blocks WHERE blocker_uid = $1 AND blocked_uid = $2`, [me, peer]);
  }
}
