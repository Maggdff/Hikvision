import pg from 'pg';
import { badRequest, conflict } from '../errors.js';

export interface FollowCounts {
  followers: number;
  following: number;
}

export interface Banner {
  id: number;
  title: string;
  subtitle: string | null;
}

/** المتابعة: علاقة بسيطة وآمنة للتكرار (متابعة موجودة ← لا شيء يتغير). */
export class SocialService {
  constructor(private readonly pool: pg.Pool) {}

  /** نسبة امتياز VIP (مثل 1.4)؛ تُضبط من التطبيق. */
  multiplier: (uid: string, key: string) => Promise<number> = async () => 1;

  private async limit(uid: string, setting: string, perk: string): Promise<number> {
    const r = await this.pool.query('SELECT value FROM app_settings WHERE key = $1', [setting]);
    const base = (r.rows[0]?.value as number | undefined) ?? 1000000;
    return Math.floor(base * (await this.multiplier(uid, perk)));
  }

  private async friendsOf(uid: string): Promise<number> {
    const r = await this.pool.query(
      `SELECT count(*)::int AS n FROM follows a JOIN follows b ON b.follower_uid = a.followee_uid AND b.followee_uid = a.follower_uid WHERE a.follower_uid = $1`,
      [uid],
    );
    return r.rows[0].n;
  }

  async follow(me: string, target: string): Promise<void> {
    if (me === target) throw badRequest('cannot_follow_self');
    if (!(await this.isFollowing(me, target))) {
      const n = await this.pool.query('SELECT count(*)::int AS n FROM follows WHERE follower_uid = $1', [me]);
      if (n.rows[0].n >= (await this.limit(me, 'follow_limit', 'follow_bonus'))) throw conflict('follow_limit_reached');
      if (await this.isFollowing(target, me)) {
        if ((await this.friendsOf(me)) >= (await this.limit(me, 'friend_limit', 'more_friends'))) throw conflict('friend_limit_reached');
        if ((await this.friendsOf(target)) >= (await this.limit(target, 'friend_limit', 'more_friends'))) throw conflict('target_friend_limit_reached');
      }
    }
    await this.pool.query(
      `INSERT INTO follows(follower_uid, followee_uid) VALUES ($1, $2) ON CONFLICT DO NOTHING`,
      [me, target],
    );
  }

  async unfollow(me: string, target: string): Promise<void> {
    await this.pool.query(`DELETE FROM follows WHERE follower_uid = $1 AND followee_uid = $2`, [me, target]);
  }

  async isFollowing(me: string, target: string): Promise<boolean> {
    const r = await this.pool.query(`SELECT 1 FROM follows WHERE follower_uid = $1 AND followee_uid = $2`, [me, target]);
    return r.rowCount === 1;
  }

  async counts(uid: string): Promise<FollowCounts> {
    const r = await this.pool.query(
      `SELECT (SELECT count(*) FROM follows WHERE followee_uid = $1)::int AS followers,
              (SELECT count(*) FROM follows WHERE follower_uid = $1)::int AS following`,
      [uid],
    );
    return { followers: r.rows[0].followers, following: r.rows[0].following };
  }

  /** اللافتات الفعالة الآن فقط (ضمن نافذة البدء والانتهاء إن وُجدت). */
  async activeBanners(): Promise<Banner[]> {
    const r = await this.pool.query(
      `SELECT id, title, subtitle FROM banners
        WHERE active AND (starts_at IS NULL OR starts_at <= now()) AND (ends_at IS NULL OR ends_at > now())
        ORDER BY sort_order, id LIMIT 10`,
    );
    return r.rows.map((x) => ({ id: Number(x.id), title: x.title, subtitle: x.subtitle ?? null }));
  }
}
