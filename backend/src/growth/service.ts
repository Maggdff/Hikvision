import type pg from 'pg';
import { badRequest, notFound } from '../errors.js';

export interface Badge { id: string; title: string; hint: string; earned: boolean }
export interface EventRow { id: number; title: string; description: string; startsAt: string; endsAt: string; roomId: string | null; live: boolean }
export interface HostCenter {
  rooms: number; followers: number; supporters7d: number; gifts7d: number; coins7d: number; coinsTotal: number;
  daily: { day: string; coins: number }[];
}

/** شارات الإنجاز (تُحسب من البيانات الفعلية)، مركز المضيف، والفعاليات. */
export class GrowthService {
  constructor(private readonly pool: pg.Pool) {}

  async badges(uid: string): Promise<Badge[]> {
    const q = async (sql: string): Promise<number> => Number((await this.pool.query(sql, [uid])).rows[0]?.n ?? 0);
    const [sent, followers, friends, rooms, fam, invited, vip, received] = await Promise.all([
      q('SELECT COALESCE(SUM(price_coins),0) AS n FROM room_gifts WHERE sender_uid = $1'),
      q('SELECT count(*) AS n FROM follows WHERE followee_uid = $1'),
      q('SELECT count(*) AS n FROM follows a JOIN follows b ON b.follower_uid = a.followee_uid AND b.followee_uid = a.follower_uid WHERE a.follower_uid = $1'),
      q('SELECT count(*) AS n FROM rooms WHERE owner_uid = $1'),
      q('SELECT count(*) AS n FROM family_members WHERE uid = $1'),
      q('SELECT count(*) AS n FROM invites WHERE inviter_uid = $1'),
      q('SELECT count(*) AS n FROM user_vip WHERE uid = $1 AND expires_at > now()'),
      q('SELECT COALESCE(SUM(price_coins),0) AS n FROM room_gifts WHERE recipient_uid = $1'),
    ]);
    const b = (id: string, title: string, hint: string, earned: boolean): Badge => ({ id, title, hint, earned });
    return [
      b('first_gift', 'أول هدية', 'أرسل أي هدية', sent > 0),
      b('supporter', 'الداعم', 'أرسل هدايا بقيمة 10,000 عملة', sent >= 10000),
      b('star', 'نجم', 'استلم هدايا بقيمة 10,000 عملة', received >= 10000),
      b('popular', 'محبوب', '10 متابعين', followers >= 10),
      b('social', 'اجتماعي', '5 أصدقاء', friends >= 5),
      b('host', 'مضيف', 'أنشئ غرفة', rooms > 0),
      b('family', 'ابن العائلة', 'انضم إلى عائلة', fam > 0),
      b('inviter', 'سفير', 'ادعُ صديقًا', invited > 0),
      b('vip', 'VIP', 'اشترك في VIP', vip > 0),
    ];
  }

  async hostCenter(uid: string): Promise<HostCenter> {
    const one = async (sql: string): Promise<Record<string, unknown>> => (await this.pool.query(sql, [uid])).rows[0] ?? {};
    const a = await one(`SELECT (SELECT count(*) FROM rooms WHERE owner_uid = $1) AS rooms,
                                (SELECT count(*) FROM follows WHERE followee_uid = $1) AS followers`);
    const w = await one(`SELECT count(DISTINCT sender_uid) AS sup, count(*) AS gifts, COALESCE(SUM(price_coins),0) AS coins
                           FROM room_gifts WHERE recipient_uid = $1 AND created_at > now() - interval '7 days'`);
    const t = await one('SELECT COALESCE(SUM(price_coins),0) AS coins FROM room_gifts WHERE recipient_uid = $1');
    const d = await this.pool.query(
      `SELECT to_char(g.day, 'YYYY-MM-DD') AS day, COALESCE(SUM(x.price_coins),0)::int AS coins
         FROM generate_series(current_date - 6, current_date, interval '1 day') AS g(day)
         LEFT JOIN room_gifts x ON x.recipient_uid = $1 AND x.created_at >= g.day AND x.created_at < g.day + interval '1 day'
        GROUP BY g.day ORDER BY g.day`,
      [uid],
    );
    return {
      rooms: Number(a.rooms), followers: Number(a.followers), supporters7d: Number(w.sup), gifts7d: Number(w.gifts),
      coins7d: Number(w.coins), coinsTotal: Number(t.coins), daily: d.rows.map((x) => ({ day: x.day as string, coins: x.coins as number })),
    };
  }

  private row(x: Record<string, unknown>): EventRow {
    const s = x.starts_at as Date, e = x.ends_at as Date, n = Date.now();
    return { id: Number(x.id), title: x.title as string, description: x.description as string, startsAt: s.toISOString(), endsAt: e.toISOString(), roomId: (x.room_id as string | null) ?? null, live: s.getTime() <= n && e.getTime() > n };
  }

  /** الفعاليات الحالية والقادمة (لم تنتهِ بعد). */
  async events(): Promise<EventRow[]> {
    const r = await this.pool.query('SELECT * FROM events WHERE ends_at > now() ORDER BY starts_at LIMIT 50');
    return r.rows.map((x) => this.row(x));
  }

  async createEvent(admin: string, b: { title?: unknown; description?: unknown; startsAt?: unknown; endsAt?: unknown; roomId?: unknown }): Promise<EventRow> {
    const title = typeof b.title === 'string' ? b.title.trim() : '';
    const desc = typeof b.description === 'string' ? b.description.trim() : '';
    const s = new Date(String(b.startsAt)), e = new Date(String(b.endsAt));
    if (title.length < 2 || title.length > 60 || desc.length > 400 || isNaN(+s) || isNaN(+e) || e <= s) throw badRequest('invalid_event');
    const room = typeof b.roomId === 'string' && /^[0-9a-f-]{36}$/i.test(b.roomId) ? b.roomId : null;
    const r = await this.pool.query(
      'INSERT INTO events(title, description, starts_at, ends_at, room_id, created_by) VALUES ($1,$2,$3,$4,$5,$6) RETURNING *',
      [title, desc, s, e, room, admin],
    );
    return this.row(r.rows[0]);
  }

  async deleteEvent(id: number): Promise<void> {
    if (!(await this.pool.query('DELETE FROM events WHERE id = $1', [id])).rowCount) throw notFound('event_not_found');
  }
}
