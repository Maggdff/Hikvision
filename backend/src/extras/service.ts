import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { EconomyService } from '../economy/service.js';
import type { PhotoService } from '../photos/service.js';

export interface GiftLogRow { id: number; senderUid: string; recipientUid: string; giftId: string; nameAr: string; priceCoins: number; createdAt: string }
export interface Moment { id: number; uid: string; body: string; imageUrl: string | null; createdAt: string }
export interface DailyTask { id: string; title: string; reward: number; progress: number; target: number; done: boolean; claimed: boolean }

const TASKS = [
  { id: 'checkin', title: 'تسجيل الدخول اليومي', reward: 50, target: 1 },
  { id: 'chat', title: 'أرسل 3 رسائل في غرفة', reward: 30, target: 3 },
  { id: 'gift', title: 'أرسل هدية في غرفة', reward: 80, target: 1 },
] as const;

/** سجل هدايا الغرفة، لحظات المستخدم، والمهام اليومية (المكافأة تمرّ عبر دفتر الأستاذ فقط). */
export class ExtrasService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly economy: EconomyService,
    private readonly photos: PhotoService,
    private readonly urlOf: (path: string) => string | null,
  ) {}

  async giftLog(roomId: string): Promise<GiftLogRow[]> {
    const r = await this.pool.query(
      `SELECT g.id, g.sender_uid, g.recipient_uid, g.gift_id, COALESCE(x.name_ar, g.gift_id) AS name_ar, g.price_coins, g.created_at
         FROM room_gifts g LEFT JOIN gifts x ON x.id = g.gift_id
        WHERE g.room_id = $1 ORDER BY g.id DESC LIMIT 40`,
      [roomId],
    );
    return r.rows.map((x) => ({
      id: Number(x.id), senderUid: x.sender_uid, recipientUid: x.recipient_uid, giftId: x.gift_id,
      nameAr: x.name_ar, priceCoins: x.price_coins, createdAt: (x.created_at as Date).toISOString(),
    }));
  }

  /** المساهمات الماسية: أعلى المرسلين للغرفة، خلال 24 ساعة أو الإجمالي. */
  async contributors(roomId: string, day: boolean): Promise<{ total: number; rows: { uid: string; coins: number }[] }> {
    const since = day ? `AND created_at > now() - interval '24 hours'` : '';
    const r = await this.pool.query(
      `SELECT sender_uid, sum(price_coins)::bigint AS coins FROM room_gifts WHERE room_id = $1 ${since} GROUP BY sender_uid ORDER BY coins DESC LIMIT 50`,
      [roomId],
    );
    const t = await this.pool.query(`SELECT COALESCE(sum(price_coins), 0)::bigint AS coins FROM room_gifts WHERE room_id = $1 ${since}`, [roomId]);
    return { total: Number(t.rows[0].coins), rows: r.rows.map((x) => ({ uid: x.sender_uid as string, coins: Number(x.coins) })) };
  }

  // ---- لحظات ----
  async addMoment(uid: string, body: unknown, image: unknown): Promise<Moment> {
    const text = typeof body === 'string' ? body.trim() : '';
    if (text.length > 500) throw badRequest('invalid_body');
    let path: string | null = null;
    if (image !== undefined && image !== null) path = (await this.photos.putObject(`moments/${uid}`, image)).path;
    if (!text && !path) throw badRequest('empty_moment');
    const n = await this.pool.query(`SELECT count(*)::int AS n FROM moments WHERE uid = $1 AND created_at > now() - interval '1 minute'`, [uid]);
    if (n.rows[0].n >= 5) throw conflict('rate_limited');
    const r = await this.pool.query(`INSERT INTO moments(uid, body, image_path) VALUES ($1,$2,$3) RETURNING id, created_at`, [uid, text, path]);
    return { id: Number(r.rows[0].id), uid, body: text, imageUrl: path ? this.urlOf(path) : null, createdAt: (r.rows[0].created_at as Date).toISOString() };
  }

  async moments(uid: string): Promise<Moment[]> {
    const r = await this.pool.query(`SELECT id, body, image_path, created_at FROM moments WHERE uid = $1 ORDER BY id DESC LIMIT 50`, [uid]);
    return r.rows.map((x) => ({
      id: Number(x.id), uid, body: x.body, imageUrl: x.image_path ? this.urlOf(x.image_path) : null, createdAt: (x.created_at as Date).toISOString(),
    }));
  }

  async removeMoment(uid: string, id: number): Promise<void> {
    const r = await this.pool.query(`DELETE FROM moments WHERE id = $1 AND uid = $2 RETURNING image_path`, [id, uid]);
    if (!r.rows[0]) throw notFound('moment_not_found');
    if (r.rows[0].image_path) await this.photos.removeObject(r.rows[0].image_path);
  }

  // ---- مهام يومية (اليوم بتوقيت UTC) ----
  private async progress(uid: string, id: string): Promise<number> {
    if (id === 'checkin') return 1;
    if (id === 'chat') {
      const r = await this.pool.query(`SELECT count(*)::int AS n FROM room_messages WHERE uid = $1 AND kind = 'text' AND created_at >= date_trunc('day', now())`, [uid]);
      return r.rows[0].n;
    }
    const r = await this.pool.query(`SELECT count(*)::int AS n FROM room_gifts WHERE sender_uid = $1 AND created_at >= date_trunc('day', now())`, [uid]);
    return r.rows[0].n;
  }

  async tasks(uid: string): Promise<DailyTask[]> {
    const claimed = await this.pool.query(`SELECT task_id FROM daily_task_claims WHERE uid = $1 AND day = (now() AT TIME ZONE 'UTC')::date`, [uid]);
    const got = new Set(claimed.rows.map((x) => x.task_id as string));
    const out: DailyTask[] = [];
    for (const t of TASKS) {
      const p = Math.min(await this.progress(uid, t.id), t.target);
      out.push({ id: t.id, title: t.title, reward: t.reward, progress: p, target: t.target, done: p >= t.target, claimed: got.has(t.id) });
    }
    return out;
  }

  async claim(uid: string, taskId: string): Promise<{ balance: number; reward: number }> {
    const t = TASKS.find((x) => x.id === taskId);
    if (!t) throw notFound('task_not_found');
    if ((await this.progress(uid, t.id)) < t.target) throw forbidden('task_not_done');
    const ins = await this.pool.query(
      `INSERT INTO daily_task_claims(uid, task_id, day) VALUES ($1,$2,(now() AT TIME ZONE 'UTC')::date) ON CONFLICT DO NOTHING RETURNING day`,
      [uid, t.id],
    );
    if (!ins.rows[0]) throw conflict('already_claimed');
    const day = (ins.rows[0].day as Date).toISOString().slice(0, 10).replace(/-/g, '');
    const g = await this.economy.grant('system', uid, t.reward, `مكافأة مهمة يومية: ${t.title}`, `task_${t.id}_${uid.slice(0, 20)}_${day}`);
    return { balance: g.balance, reward: t.reward };
  }
}
