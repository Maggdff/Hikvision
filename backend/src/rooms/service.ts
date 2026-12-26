import pg from 'pg';
import { badRequest, conflict, forbidden, notFound, tooManyRequests } from '../errors.js';
import type { VoiceProvider } from '../voice.js';
import { PkService } from './pk.js';
import { isSupportedCountry } from './countries.js';
import { hashRoomPassword, isValidRoomPassword, verifyRoomPassword } from './password.js';

export type Role = 'owner' | 'moderator' | 'member';
const RANK: Record<Role, number> = { owner: 3, moderator: 2, member: 1 };

/** مقعد حي: مالك الغرفة، أو من نبضته حديثة، أو جلس للتو (فترة سماح). يُستعمل بالاسم المستعار s. */
const LIVE_SEAT = `(s.uid = (SELECT owner_uid FROM rooms WHERE id = s.room_id)
  OR s.seated_at > now() - make_interval(secs => ${'$4'})
  OR EXISTS (SELECT 1 FROM room_presence p WHERE p.room_id = s.room_id AND p.uid = s.uid AND p.last_seen > now() - make_interval(secs => ${'$4'})))`;

/** مهلة الحضور: من لم تصل نبضته خلال هذه المدة يُعتبر منقطعاً (النبضة كل ~15ث من العميل). */
export const PRESENCE_TTL_S = Number(process.env.PRESENCE_TTL_SECONDS ?? 45);

/** أوضاع الميكروفون المتاحة (عدد المقاعد شاملاً مقعد المضيف). */
export const MAX_MODERATORS = 12;
export const SEAT_MODES = [2, 5, 8, 9, 12, 15, 20];

export interface RoomSummary {
  publicId: number;
  id: string;
  title: string;
  topic: string | null;
  ownerUid: string;
  seatedCount: number;
  maxSeats: number;
  country: string | null;
  isPrivate: boolean;
  createdAt: string;
  themeId?: string | null;
  imageUrl?: string | null;
  gameKind?: string | null;
  seated?: { uid: string; frame: string | null }[];
}

export interface ChatMessage {
  id: number;
  uid: string;
  body: string;
  kind: 'text' | 'gift' | 'entry';
  meta: Record<string, unknown>;
  createdAt: string;
}

export interface SeatRequest {
  id: string;
  roomId: string;
  uid: string;
  status: string;
  createdAt: string;
  seat?: number;
}

/** نتيجة إجراء يغيّر حالة الصوت: voiceSynced=false تعني أن قاعدة البيانات تغيّرت وتعذّرت مزامنة LiveKit. */
export interface ActionResult {
  ok: true;
  voiceSynced: boolean;
}

/** إيموجي حصرية لعضوية VIP (يجب أن تطابق kVipEmojis في التطبيق). */
export const VIP_EMOJIS = ['👑', '💎', '🦄', '🚀', '🏆', '🐉', '🌟', '🔱'];

export class RoomService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly voice: VoiceProvider,
    private readonly onVoiceError: (e: unknown) => void = () => {},
  ) {}

  /** يحوّل مسار صورة محفوظ إلى رابط عام (يُضبط من التطبيق إن وُجد تخزين). */
  publicUrl?: (path: string) => string;

  /** يُضبط من التطبيق: هل للمستخدم امتياز VIP فعّال بهذا المفتاح؟ */
  perk: (uid: string, key: string) => Promise<boolean> = async () => false;
  entryCar: (uid: string) => Promise<{ carUrl: string | null; carPreset: number | null } | null> = async () => null;
  entryStyle: (uid: string) => Promise<{ level:number; perks:string[]; media: Record<string,string>; entryMode: 'mystery' | 'invisible' | null } | null> = async () => null;

  // ---------- أدوات داخلية ----------

  private async tx<T>(fn: (c: pg.PoolClient) => Promise<T>): Promise<T> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      const r = await fn(c);
      await c.query('COMMIT');
      return r;
    } catch (e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {
      c.release();
    }
  }

  private async sync(fn: () => Promise<void>): Promise<boolean> {
    try {
      await fn();
      return true;
    } catch (e) {
      this.onVoiceError(e);
      return false;
    }
  }

  private async roleOf(q: pg.Pool | pg.PoolClient, roomId: string, uid: string): Promise<Role> {
    const r = await q.query('SELECT role FROM room_roles WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    return (r.rows[0]?.role as Role | undefined) ?? 'member';
  }

  private async openRoom(q: pg.Pool | pg.PoolClient, roomId: string, lock = false) {
    const r = await q.query(
      `SELECT id, owner_uid, title, max_seats, entry_locked, (password_hash IS NOT NULL) AS is_private FROM rooms WHERE id = $1 AND status = 'open' ${lock ? 'FOR UPDATE' : ''}`,
      [roomId],
    );
    if (!r.rows[0]) throw notFound('room_not_found');
    return r.rows[0] as { id: string; owner_uid: string; title: string; max_seats: number; entry_locked: boolean; is_private: boolean };
  }

  private async assertNotBanned(q: pg.Pool | pg.PoolClient, roomId: string, uid: string) {
    const r = await q.query('SELECT 1 FROM room_bans WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    if (r.rowCount) throw forbidden('banned_from_room');
  }

  private async hasAccess(q: pg.Pool | pg.PoolClient, roomId: string, uid: string): Promise<boolean> {
    if ((await this.roleOf(q, roomId, uid)) === 'owner') return true;
    const r = await q.query('SELECT 1 FROM room_access WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    return (r.rowCount ?? 0) > 0;
  }

  /** الغرف الخاصة لا يطّلع عليها إلا من دخلها بكلمة السر (أو مالكها). */
  private async assertPrivateAccess(q: pg.Pool | pg.PoolClient, room: { id: string; is_private: boolean }, uid: string) {
    if (room.is_private && !(await this.hasAccess(q, room.id, uid))) throw forbidden('password_required');
  }

  private async requireStaff(q: pg.Pool | pg.PoolClient, roomId: string, uid: string): Promise<Role> {
    const role = await this.roleOf(q, roomId, uid);
    if (role === 'member') throw forbidden('staff_only');
    return role;
  }

  /** المنفِّذ يجب أن تكون رتبته أعلى من رتبة الهدف، ولا يستهدف نفسه. */
  private async assertCanActOn(q: pg.Pool | pg.PoolClient, roomId: string, actor: string, target: string) {
    if (actor === target) throw badRequest('cannot_target_self');
    const a = await this.requireStaff(q, roomId, actor);
    const t = await this.roleOf(q, roomId, target);
    if (RANK[a] <= RANK[t]) throw forbidden('insufficient_role');
  }

  // ---------- الغرف ----------

  async createRoom(
    uid: string,
    title: string,
    topic: string | null,
    country: string | null = null,
    password: string | null = null,
    maxSeatsArg?: number,
  ): Promise<RoomSummary> {
    const cleanTitle = title.trim();
    if (cleanTitle.length < 3 || cleanTitle.length > 60) throw badRequest('invalid_title');
    const cleanTopic = topic?.trim() || null;
    if (cleanTopic && cleanTopic.length > 30) throw badRequest('invalid_topic');
    const cleanCountry = country ? country.trim().toUpperCase() : null;
    if (cleanCountry && !isSupportedCountry(cleanCountry)) throw badRequest('invalid_country');
    if (password !== null && !isValidRoomPassword(password)) throw badRequest('invalid_password');
    const passwordHash = password === null ? null : hashRoomPassword(password);
    if (maxSeatsArg !== undefined && !SEAT_MODES.includes(maxSeatsArg)) throw badRequest('invalid_seat_mode');

    try {
      return await this.tx(async (c) => {
        // إعدادات غرفته السابقة (الوضع، الصورة، الخلفية، الأقفال) تُستعاد تلقائياً
        const prev = (await c.query('SELECT * FROM room_profiles WHERE owner_uid = $1', [uid])).rows[0];
        const maxSeats = maxSeatsArg ?? (prev && SEAT_MODES.includes(prev.max_seats as number) ? (prev.max_seats as number) : 9);
        const r = await c.query(
          `INSERT INTO rooms(owner_uid, title, topic, max_seats, country, password_hash, theme_id)
           VALUES ($1,$2,$3,$4,$5,$6, COALESCE((SELECT id FROM room_themes WHERE id = $7 AND active), (SELECT id FROM room_themes WHERE id LIKE 'bg\\_%' AND active ORDER BY random() LIMIT 1)))
           RETURNING id, created_at, theme_id, reserve_public_id(owner_uid, 'room') AS public_id`,
          [uid, cleanTitle, cleanTopic, maxSeats, cleanCountry, passwordHash, prev?.theme_id ?? null],
        );
        if (prev) {
          await c.query(
            'UPDATE rooms SET image_path = $2, seat_approval = $3, chat_locked = $4, entry_locked = $5 WHERE id = $1',
            [r.rows[0].id, prev.image_path, prev.seat_approval, prev.chat_locked, prev.entry_locked],
          );
          await c.query(
            `INSERT INTO room_roles(room_id, uid, role)
             SELECT $1, uid, 'moderator' FROM room_profile_mods WHERE owner_uid = $2 AND uid <> $2
             ON CONFLICT DO NOTHING`,
            [r.rows[0].id, uid],
          );
        }
        const id = r.rows[0].id as string;
        await c.query(`INSERT INTO room_roles(room_id, uid, role) VALUES ($1,$2,'owner')`, [id, uid]);
        await c.query(`INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,0,$2)`, [id, uid]);
        await c.query(`INSERT INTO room_presence(room_id, uid) VALUES ($1,$2) ON CONFLICT (room_id, uid) DO UPDATE SET last_seen = now()`, [id, uid]);
        return {
          id,
          publicId: r.rows[0].public_id,
          title: cleanTitle,
          topic: cleanTopic,
          ownerUid: uid,
          seatedCount: 1,
          maxSeats,
          country: cleanCountry,
          isPrivate: passwordHash !== null,
          createdAt: (r.rows[0].created_at as Date).toISOString(),
          themeId: (r.rows[0].theme_id as string | null) ?? null,
          seated: [{ uid, frame: null }],
        };
      });
    } catch (e) {
      if ((e as { code?: string }).code === '23505') throw conflict('active_room_exists');
      throw e;
    }
  }

  /** غرفة هذا المستخدم المفتوحة الآن إن وُجدت (غرفة واحدة مفتوحة لكل مالك). */
  async myOpenRoom(uid: string): Promise<{ id: string; publicId: number; title: string; isPrivate: boolean } | null> {
    await this.maybeSweep();
    const r = await this.pool.query(`SELECT id, room_public_id(owner_uid) AS public_id, title, (password_hash IS NOT NULL) AS is_private FROM rooms WHERE owner_uid = $1 AND status = 'open' LIMIT 1`, [uid]);
    const x = r.rows[0];
    return x ? { id: x.id as string, publicId: x.public_id, title: x.title as string, isPrivate: x.is_private as boolean } : null;
  }

  /** آخر إعدادات محفوظة لغرفة هذا المالك (لتعبئة نافذة الإنشاء). */
  async myRoomProfile(uid: string) {
    const r = (await this.pool.query('SELECT *, room_public_id(owner_uid) AS public_id FROM room_profiles WHERE owner_uid = $1', [uid])).rows[0];
    if (!r) return null;
    return {
      publicId: r.public_id,
      title: r.title as string,
      topic: (r.topic as string | null) ?? null,
      country: (r.country as string | null) ?? null,
      maxSeats: r.max_seats as number,
      themeId: (r.theme_id as string | null) ?? null,
      imageUrl: r.image_path && this.publicUrl ? this.publicUrl(r.image_path as string) : null,
      seatApproval: r.seat_approval as boolean,
      chatLocked: r.chat_locked as boolean,
      entryLocked: r.entry_locked as boolean,
    };
  }

  /** followedBy: يقتصر على غرف من يتابعهم هذا المستخدم. */
  async listOpenRooms(limit = 50, country: string | null = null, followedBy: string | null = null): Promise<RoomSummary[]> {
    const cc = country ? country.trim().toUpperCase() : null;
    if (cc && !isSupportedCountry(cc)) throw badRequest('invalid_country');
    await this.maybeSweep();
    // لا تُعرض غرفة مالكها منقطع (بعد فترة سماح من إنشائها) ولا مقاعد أصحابها منقطعون
    const r = await this.pool.query(
      `SELECT r.id, room_public_id(r.owner_uid) AS public_id, r.title, r.topic, r.owner_uid, r.max_seats, r.country, r.created_at, r.theme_id, r.image_path, (r.password_hash IS NOT NULL) AS is_private,
              (SELECT g.kind FROM games g WHERE g.room_id = r.id AND g.status IN ('lobby','playing') LIMIT 1) AS game_kind,
              (SELECT count(*) FROM room_seats s WHERE s.room_id = r.id AND ${LIVE_SEAT})::int AS seated,
              COALESCE((SELECT json_agg(t.uid ORDER BY t.seat_no) FROM (SELECT s2.uid, s2.seat_no FROM room_seats s2 WHERE s2.room_id = r.id AND ${LIVE_SEAT.replaceAll('s.', 's2.')}
                 AND NOT EXISTS (SELECT 1 FROM user_vip uv JOIN vip_level_perks lp ON lp.level = uv.level AND lp.perk_key = 'no_follow' WHERE uv.uid = s2.uid AND uv.expires_at > now())
                 ORDER BY s2.seat_no LIMIT 8) t), '[]'::json) AS seated_uids
         FROM rooms r WHERE r.status = 'open' AND ($2::text IS NULL OR r.country = $2)
          AND (r.created_at > now() - make_interval(secs => $4)
               OR EXISTS (SELECT 1 FROM room_presence p WHERE p.room_id = r.id AND p.uid = r.owner_uid AND p.last_seen > now() - make_interval(secs => $4)))
          AND ($3::text IS NULL OR EXISTS (SELECT 1 FROM follows f WHERE f.follower_uid = $3 AND f.followee_uid = r.owner_uid))
         ORDER BY r.featured_rank DESC, r.created_at DESC LIMIT $1`,
      [Math.min(Math.max(limit, 1), 100), cc, followedBy, PRESENCE_TTL_S],
    );
    return r.rows.map((x) => ({
      id: x.id,
      publicId: x.public_id,
      title: x.title,
      topic: x.topic,
      ownerUid: x.owner_uid,
      seatedCount: x.seated,
      maxSeats: x.max_seats,
      country: x.country,
      isPrivate: x.is_private as boolean,
      createdAt: (x.created_at as Date).toISOString(),
      themeId: (x.theme_id as string | null) ?? null,
      imageUrl: x.image_path && this.publicUrl ? this.publicUrl(x.image_path as string) : null,
      gameKind: (x.game_kind as string | null) ?? null,
      seated: (x.seated_uids as string[]).map((uid) => ({ uid, frame: null })),
    }));
  }

  /** حالة الغرفة للعرض: المقاعد وأدوار أصحابها، مع دور المستدعي. لا تكشف أي بيانات خاصة. */
  async getRoomState(uid: string, roomId: string) {
    await this.maybeSweep();
    const room = await this.pool.query(
      `SELECT id, room_public_id(owner_uid) AS public_id, title, topic, owner_uid, max_seats, created_at, theme_id, chat_locked, entry_locked, seat_approval, image_path, (password_hash IS NOT NULL) AS is_private
         FROM rooms WHERE id = $1 AND status = 'open'`,
      [roomId],
    );
    if (!room.rows[0]) throw notFound('room_not_found');
    await this.assertNotBanned(this.pool, roomId, uid);
    await this.assertPrivateAccess(this.pool, { id: roomId, is_private: room.rows[0].is_private as boolean }, uid);
    const seats = await this.pool.query(
      `SELECT s.seat_no, s.uid, COALESCE(r.role, 'member') AS role
         FROM room_seats s LEFT JOIN room_roles r ON r.room_id = s.room_id AND r.uid = s.uid
        WHERE s.room_id = $1 ORDER BY s.seat_no`,
      [roomId],
    );
    // قيمة الهدايا المستلمة داخل هذه الغرفة لكل مستلم (من سجل الهدايا الفعلي)
    const pts = await this.pool.query(
      `SELECT recipient_uid, SUM(price_coins)::bigint AS pts FROM room_gifts WHERE room_id = $1 GROUP BY recipient_uid`,
      [roomId],
    );
    const points = new Map<string, number>(pts.rows.map((x) => [x.recipient_uid as string, Number(x.pts)]));
    const fr = await this.pool.query(
      `SELECT uid, frame_id FROM user_equipped_frame WHERE uid = ANY($1::text[])`,
      [[...new Set<string>([room.rows[0].owner_uid as string, ...seats.rows.map((x) => x.uid as string)])]],
    );
    const frames = new Map<string, string>(fr.rows.map((x) => [x.uid as string, x.frame_id as string]));
    const giftTotal = [...points.values()].reduce((a, b) => a + b, 0);
    const myRole = await this.roleOf(this.pool, roomId, uid);
    const mine = seats.rows.find((x) => x.uid === uid);
    return {
      id: room.rows[0].id as string,
      publicId: room.rows[0].public_id,
      title: room.rows[0].title as string,
      topic: (room.rows[0].topic as string | null) ?? null,
      ownerUid: room.rows[0].owner_uid as string,
      maxSeats: room.rows[0].max_seats as number,
      chatLocked: room.rows[0].chat_locked as boolean,
      entryLocked: room.rows[0].entry_locked as boolean,
      seatApproval: room.rows[0].seat_approval as boolean,
      isPrivate: room.rows[0].is_private as boolean,
      imageUrl: room.rows[0].image_path && this.publicUrl ? this.publicUrl(room.rows[0].image_path as string) : null,
      moderators: (await this.pool.query(`SELECT uid FROM room_roles WHERE room_id = $1 AND role = 'moderator' ORDER BY uid`, [roomId])).rows.map((x) => x.uid as string),
      myRole,
      mySeat: (mine?.seat_no as number | undefined) ?? null,
      createdAt: (room.rows[0].created_at as Date).toISOString(),
      giftTotal,
      seats: seats.rows.map((x) => ({
        seat: x.seat_no as number, uid: x.uid as string, role: x.role as Role, points: points.get(x.uid as string) ?? 0,
        frame: frames.get(x.uid as string) ?? null,
      })),
      ownerFrame: frames.get(room.rows[0].owner_uid as string) ?? null,
      themeId: (room.rows[0].theme_id as string | null) ?? null,
      lockedSeats: (await this.pool.query('SELECT seat_no FROM room_seat_locks WHERE room_id = $1 ORDER BY seat_no', [roomId])).rows.map((x) => x.seat_no as number),
      music: await this.getMusic(roomId),
      pk: await new PkService(this.pool).forRoom(roomId),
    };
  }

  /** حالة الموسيقى المتزامنة: الموضع محسوب على ساعة الخادم، ويضبط كل جهاز نفسه عليها. */
  async getMusic(roomId: string) {
    const r = await this.pool.query(
      `SELECT m.track_id, m.room_track_id, m.paused_ms,
              (EXTRACT(EPOCH FROM (now() - m.started_at)) * 1000)::bigint AS pos_ms,
              (EXTRACT(EPOCH FROM now()) * 1000)::bigint AS server_ms,
              COALESCE(t.title, rt.title) AS title, t.path AS cat_path,
              (EXTRACT(EPOCH FROM t.updated_at) * 1000)::bigint AS cat_updated_ms, rt.path AS room_path
         FROM room_music m
         LEFT JOIN music_tracks t ON t.id = m.track_id AND t.active
         LEFT JOIN room_tracks rt ON rt.id = m.room_track_id
        WHERE m.room_id = $1 AND (t.id IS NOT NULL OR rt.id IS NOT NULL)`,
      [roomId],
    );
    const x = r.rows[0];
    if (!x) return null;
    const playing = x.paused_ms === null;
    return {
      trackId: (x.track_id ?? x.room_track_id) as string,
      source: (x.room_track_id ? 'room' : 'catalog') as 'room' | 'catalog',
      title: x.title as string,
      catPath: (x.cat_path as string | null) ?? null,
      catUpdatedMs: x.cat_updated_ms === null ? null : Number(x.cat_updated_ms),
      roomPath: (x.room_path as string | null) ?? null,
      playing,
      positionMs: playing ? Number(x.pos_ms) : (x.paused_ms as number),
      serverTimeMs: Number(x.server_ms),
    };
  }

  /** سمة الغرفة: للمضيف فقط. null يزيل السمة. */
  async setTheme(actor: string, roomId: string, themeId: string | null): Promise<void> {
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      if ((await this.roleOf(c, roomId, actor)) !== 'owner') throw forbidden('owner_only');
      if (themeId !== null) {
        const t = await c.query('SELECT 1 FROM room_themes WHERE id = $1 AND active', [themeId]);
        if (!t.rowCount) throw notFound('theme_not_found');
      }
      await c.query('UPDATE rooms SET theme_id = $2 WHERE id = $1', [roomId, themeId]);
    });
  }

  /** تحكم الموسيقى للمضيف والمشرفين: play(trackId) | pause | resume | stop. */
  async music(actor: string, roomId: string, action: string, trackId: string | null, roomTrackId: string | null = null) {
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      await this.requireStaff(c, roomId, actor);
      if (action === 'play') {
        if ((trackId === null) === (roomTrackId === null)) throw badRequest('invalid_track');
        if (trackId !== null) {
          const t = await c.query('SELECT 1 FROM music_tracks WHERE id = $1 AND active', [trackId]);
          if (!t.rowCount) throw notFound('track_not_found');
        } else {
          const t = await c.query('SELECT 1 FROM room_tracks WHERE id = $1 AND room_id = $2', [roomTrackId, roomId]);
          if (!t.rowCount) throw notFound('track_not_found');
        }
        await c.query(
          `INSERT INTO room_music(room_id, track_id, room_track_id, started_at, paused_ms, updated_by) VALUES ($1,$2,$3,now(),NULL,$4)
           ON CONFLICT (room_id) DO UPDATE SET track_id = $2, room_track_id = $3, started_at = now(), paused_ms = NULL, updated_by = $4, updated_at = now()`,
          [roomId, trackId, roomTrackId, actor]);
      } else if (action === 'pause') {
        const r = await c.query(
          `UPDATE room_music SET paused_ms = (EXTRACT(EPOCH FROM (now() - started_at)) * 1000)::int, started_at = NULL,
                  updated_by = $2, updated_at = now() WHERE room_id = $1 AND started_at IS NOT NULL`, [roomId, actor]);
        if (!r.rowCount) throw conflict('not_playing');
      } else if (action === 'resume') {
        const r = await c.query(
          `UPDATE room_music SET started_at = now() - (paused_ms || ' milliseconds')::interval, paused_ms = NULL,
                  updated_by = $2, updated_at = now() WHERE room_id = $1 AND paused_ms IS NOT NULL`, [roomId, actor]);
        if (!r.rowCount) throw conflict('not_paused');
      } else if (action === 'stop') {
        await c.query('DELETE FROM room_music WHERE room_id = $1', [roomId]);
      } else {
        throw badRequest('invalid_action');
      }
    });
  }

  async closeRoom(actor: string, roomId: string): Promise<ActionResult> {
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      if ((await this.roleOf(c, roomId, actor)) !== 'owner') throw forbidden('owner_only');
      await c.query(`UPDATE rooms SET status = 'closed', closed_at = now() WHERE id = $1`, [roomId]);
      await c.query(`UPDATE seat_requests SET status = 'rejected', decided_at = now() WHERE room_id = $1 AND status = 'pending'`, [roomId]);
      await c.query('DELETE FROM room_seats WHERE room_id = $1', [roomId]);
    });
    return { ok: true, voiceSynced: await this.sync(() => this.voice.closeRoom(roomId)) };
  }

  /** هل يستطيع المستخدم دخول هذه الغرفة الآن (مفتوحة، غير محظور، وإذن الغرفة الخاصة)؟ يُستخدم للألعاب. */
  async assertCanEnter(uid: string, roomId: string, q: pg.Pool | pg.PoolClient = this.pool): Promise<void> {
    const room = await this.openRoom(q, roomId);
    await this.assertNotBanned(q, roomId, uid);
    await this.assertPrivateAccess(q, room, uid);
  }

  async staffRole(roomId: string, uid: string): Promise<boolean> {
    const r = await this.roleOf(this.pool, roomId, uid);
    return r === 'owner' || r === 'moderator';
  }

  /** مسح الدردشة: للمضيف والمشرفين. تُحذف رسائل النص فقط، وتبقى إشعارات الهدايا في الدفتر. */
  async clearChat(actor: string, roomId: string): Promise<{ ok: true; message: ChatMessage }> {
    const message = await this.tx(async (c): Promise<ChatMessage> => {
      await this.openRoom(c, roomId, true);
      const role = await this.requireStaff(c, roomId, actor);
      await c.query(`DELETE FROM room_messages WHERE room_id = $1 AND kind = 'text'`, [roomId]);
      const body = role === 'owner' ? 'قام المضيف بمسح الدردشة' : 'قام المشرف بمسح الدردشة';
      const meta = { chatCleared: true, actorRole: role };
      const result = await c.query(
        'INSERT INTO room_messages(room_id, uid, body, meta) VALUES ($1,$2,$3,$4) RETURNING id, created_at',
        [roomId, actor, body, meta],
      );
      return { id: Number(result.rows[0].id), uid: actor, body, kind: 'text', meta,
        createdAt: (result.rows[0].created_at as Date).toISOString() };
    });
    const notify = this.voice.notifyChatCleared;
    if (notify) await this.sync(() => notify.call(this.voice, roomId, message));
    return { ok: true, message };
  }

  /** قفل/فتح الغرفة بكلمة سر من 6 أرقام (المضيف فقط). تغيير الكلمة يُبطل إذن من دخلوا قبلها. */
  async setPassword(actor: string, roomId: string, password: string | null): Promise<void> {
    if (password !== null && !isValidRoomPassword(password)) throw badRequest('invalid_password');
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      if ((await this.roleOf(c, roomId, actor)) !== 'owner') throw forbidden('owner_only');
      await c.query('UPDATE rooms SET password_hash = $2 WHERE id = $1', [roomId, password === null ? null : hashRoomPassword(password)]);
      await c.query('DELETE FROM room_access WHERE room_id = $1', [roomId]);
    });
  }

  /** قفل الدردشة (للمشرفين فقط يكتبون) أو إغلاق الدخول على الجدد. المضيف والمشرفون. */
  async setRoomLock(actor: string, roomId: string, what: 'chat' | 'entry' | 'approval', on: boolean): Promise<{ chatLocked: boolean; entryLocked: boolean; seatApproval: boolean }> {
    await this.openRoom(this.pool, roomId);
    await this.requireStaff(this.pool, roomId, actor);
    const col = what === 'chat' ? 'chat_locked' : what === 'entry' ? 'entry_locked' : 'seat_approval';
    const r = await this.pool.query(`UPDATE rooms SET ${col} = $2 WHERE id = $1 RETURNING chat_locked, entry_locked, seat_approval`, [roomId, on]);
    return { chatLocked: r.rows[0].chat_locked as boolean, entryLocked: r.rows[0].entry_locked as boolean, seatApproval: r.rows[0].seat_approval as boolean };
  }

  /** تغيير وضع الميكروفون (عدد المقاعد). المضيف فقط. المقاعد الزائدة يُنزَّل أصحابها ويُفتح لهم المستمع. */
  async setSeatMode(actor: string, roomId: string, n: number): Promise<{ maxSeats: number; demoted: string[] }> {
    if (!SEAT_MODES.includes(n)) throw badRequest('invalid_seat_mode');
    const demoted = await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      if ((await this.roleOf(c, roomId, actor)) !== 'owner') throw forbidden('owner_only');
      const gone = await c.query('DELETE FROM room_seats WHERE room_id = $1 AND seat_no >= $2 AND uid <> $3 RETURNING uid', [roomId, n, actor]);
      await c.query('DELETE FROM room_seat_locks WHERE room_id = $1 AND seat_no >= $2', [roomId, n]);
      const out = gone.rows.map((x) => x.uid as string);
      // المالك يبقى في مقعده؛ في وضع 9 يثبت في الأعلى (0)، وإن خرج مقعده عن النطاق ينتقل إلى 0
      const os = (await c.query('SELECT seat_no FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, actor])).rows[0]?.seat_no as number | undefined;
      if (os !== undefined && (n === 9 ? os !== 0 : os >= n)) {
        const occ = await c.query('DELETE FROM room_seats WHERE room_id = $1 AND seat_no = 0 AND uid <> $2 RETURNING uid', [roomId, actor]);
        for (const x of occ.rows) out.push(x.uid as string);
        await c.query('DELETE FROM room_seat_locks WHERE room_id = $1 AND seat_no = 0', [roomId]);
        await c.query('UPDATE room_seats SET seat_no = 0 WHERE room_id = $1 AND uid = $2', [roomId, actor]);
      }
      await c.query('UPDATE rooms SET max_seats = $2 WHERE id = $1', [roomId, n]);
      return out;
    });
    for (const u of demoted) await this.sync(() => this.voice.setCanPublish(roomId, u, false));
    return { maxSeats: n, demoted };
  }

  // ---------- الانضمام ----------

  private async admit(uid: string, roomId: string, password?: string | null) {
    const room = await this.openRoom(this.pool, roomId);
    await this.assertNotBanned(this.pool, roomId, uid);
    const role = await this.roleOf(this.pool, roomId, uid);
    if (room.entry_locked && role === 'member' && !(await this.hasAccess(this.pool, roomId, uid))) {
      throw forbidden('room_closed_to_new');
    }
    const requiresPassword = room.is_private && role !== 'owner';
    if (requiresPassword && password !== undefined) await this.checkPassword(roomId, uid, password);
    return { room, role, requiresPassword };
  }

  async noticeDestination(uid: string, roomId: string, password?: string | null) {
    const { room, requiresPassword } = await this.admit(uid, roomId, password);
    return { id: room.id, title: room.title, requiresPassword };
  }

  async join(uid: string, roomId: string, password: string | null = null) {
    const { role } = await this.admit(uid, roomId, password);
    await this.pool.query(
      'INSERT INTO room_access(room_id, uid) VALUES ($1,$2) ON CONFLICT DO NOTHING',
      [roomId, uid],
    );
    const arrived = await this.pool.query(
      `INSERT INTO room_presence(room_id, uid) VALUES ($1,$2)
         ON CONFLICT (room_id, uid) DO UPDATE SET last_seen = now()
         WHERE room_presence.last_seen <= now() - interval '2 minutes' RETURNING uid`,
      [roomId, uid],
    );
    let entryMessageId: number | null = null;
    if (!arrived.rowCount) {
      await this.pool.query('UPDATE room_presence SET last_seen = now() WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    } else {
      // دخول VIP: «رجل غامض» بلا هوية للنخبة، أو إعلان دخول باسمه لصاحب مؤثرات الدخول
      // «مخفي» لا يُعلن دخوله إطلاقاً
      const style = await this.entryStyle(uid);
      const mode = style?.entryMode;
      const mystery = mode === 'mystery';
      const banner = !mystery && style?.perks.includes('entry_effects') ? {
        bannerLevel:style.level, bannerUrl:style.media.entry_effects
      } : null;
      const car = mystery || mode === 'invisible' ? null : await this.entryCar(uid);
      const custom = mystery || mode === 'invisible' ? null : (await this.pool.query(
        `SELECT f.asset_path, f.updated_at FROM user_store_effects e JOIN frames f ON f.id=e.item_id
         WHERE e.uid=$1 AND e.kind='entry' AND f.active AND f.asset_path IS NOT NULL`, [uid])).rows[0];
      if (mode !== 'invisible' && (mystery || car || custom || banner)) {
        const noHide = style?.perks.includes('no_hide_entry') ?? false;
        const entry = await this.pool.query(
          `INSERT INTO room_messages(room_id, uid, body, kind, meta) VALUES ($1,$2,$3,'entry',$4) RETURNING id`,
          [roomId, mystery ? 'mystery' : uid, mystery ? 'دخل رجل غامض الغرفة للتو' : 'دخل الغرفة', JSON.stringify({ ...banner, mystery, noHide, carUrl: car?.carUrl ?? null, carPreset: car?.carPreset ?? null, entryAssetPath: custom?.asset_path, entryUpdatedAt: custom?.updated_at })],
        );
        entryMessageId = Number(entry.rows[0].id);
      }
    }
    const seat = await this.pool.query('SELECT seat_no FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    const seatNo: number | null = seat.rows[0]?.seat_no ?? null;
    const token = await this.voice.issueToken({ roomId, uid, canPublish: seatNo !== null });
    return { token, url: this.voice.publicUrl, role, seat: seatNo, entryMessageId };
  }

  /** يتحقق من كلمة السر مع حدّ للمحاولات: 5 فاشلة/15 دقيقة لكل مستخدم، و50 فاشلة/ساعة لكل غرفة. */
  private async checkPassword(roomId: string, uid: string, password: string | null) {
    const lim = await this.pool.query(
      `SELECT count(*) FILTER (WHERE uid = $2 AND at > now() - interval '15 minutes')::int AS by_user,
              count(*) FILTER (WHERE at > now() - interval '1 hour')::int AS by_room
         FROM room_password_failures WHERE room_id = $1`,
      [roomId, uid],
    );
    if (lim.rows[0].by_user >= 5 || lim.rows[0].by_room >= 50) throw tooManyRequests('too_many_attempts');

    const row = await this.pool.query('SELECT password_hash FROM rooms WHERE id = $1', [roomId]);
    const ok = password !== null && isValidRoomPassword(password) && verifyRoomPassword(password, row.rows[0].password_hash as string);
    if (!ok) {
      await this.pool.query('INSERT INTO room_password_failures(room_id, uid) VALUES ($1,$2)', [roomId, uid]);
      throw forbidden('wrong_password');
    }
    await this.pool.query('DELETE FROM room_password_failures WHERE room_id = $1 AND uid = $2', [roomId, uid]);
  }

  // ---------- الدردشة ----------

  async postMessage(uid: string, roomId: string, body: string): Promise<ChatMessage> {
    const text = body.trim();
    if (text.length < 1 || text.length > 300) throw badRequest('invalid_message');
    await this.openRoom(this.pool, roomId);
    await this.assertNotBanned(this.pool, roomId, uid);
    if (!(await this.hasAccess(this.pool, roomId, uid))) throw forbidden('join_required');
    if (VIP_EMOJIS.includes(text) && !(await this.perk(uid, 'exclusive_emoji'))) throw forbidden('vip_required');
    const cl = await this.pool.query('SELECT chat_locked FROM rooms WHERE id = $1', [roomId]);
    if (cl.rows[0]?.chat_locked && (await this.roleOf(this.pool, roomId, uid)) === 'member') throw forbidden('chat_locked');
    const recent = await this.pool.query(
      `SELECT count(*)::int AS n FROM room_messages
        WHERE room_id = $1 AND uid = $2 AND kind = 'text' AND created_at > now() - interval '10 seconds'`,
      [roomId, uid],
    );
    if (recent.rows[0].n >= 5) throw tooManyRequests('rate_limited');
    return this.tx(async (c): Promise<ChatMessage> => {
      await this.openRoom(c, roomId, true);
      const r = await c.query(
        'INSERT INTO room_messages(room_id, uid, body) VALUES ($1,$2,$3) RETURNING id, created_at',
        [roomId, uid, text],
      );
      return { id: Number(r.rows[0].id), uid, body: text, kind: 'text', meta: {}, createdAt: (r.rows[0].created_at as Date).toISOString() };
    });
  }

  /** after=null: آخر 50 رسالة. after=n: ما بعد المعرّف n بترتيب تصاعدي (حتى 100). */
  async listMessages(uid: string, roomId: string, after: number | null): Promise<ChatMessage[]> {
    await this.openRoom(this.pool, roomId);
    await this.assertNotBanned(this.pool, roomId, uid);
    if (!(await this.hasAccess(this.pool, roomId, uid))) throw forbidden('join_required');
    const r = after === null
      ? await this.pool.query(
          `SELECT id, uid, body, kind, meta, created_at FROM (
             SELECT id, uid, body, kind, meta, created_at FROM room_messages WHERE room_id = $1 ORDER BY id DESC LIMIT 50
           ) t ORDER BY id`,
          [roomId],
        )
      : await this.pool.query(
          `SELECT id, uid, body, kind, meta, created_at FROM room_messages WHERE room_id = $1 AND id > $2 ORDER BY id LIMIT 100`,
          [roomId, after],
        );
    return r.rows.map((x) => ({
      id: Number(x.id), uid: x.uid as string, body: x.body as string,
      kind: x.kind as 'text' | 'gift' | 'entry', meta: x.meta as Record<string, unknown>, createdAt: (x.created_at as Date).toISOString(),
    }));
  }

  // ---------- المقاعد ----------

  async requestSeat(uid: string, roomId: string): Promise<SeatRequest> {
    const room = await this.openRoom(this.pool, roomId);
    await this.assertNotBanned(this.pool, roomId, uid);
    await this.assertPrivateAccess(this.pool, room, uid);
    const seated = await this.pool.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    if (seated.rowCount) throw conflict('already_seated');

    // بلا اشتراط موافقة: الصعود مباشر للجميع. مع الاشتراط: المشرفون والمالك مباشرة، والعضو العادي طلب معلّق
    const approval = (await this.pool.query('SELECT seat_approval FROM rooms WHERE id = $1', [roomId])).rows[0]?.seat_approval as boolean;
    if (!approval || (await this.roleOf(this.pool, roomId, uid)) !== 'member') {
      const out = await this.tx(async (c) => {
        const rm = await this.openRoom(c, roomId, true);
        const free = await c.query(
          `SELECT s AS seat_no FROM generate_series(0, $2::int - 1) s
            WHERE s NOT IN (SELECT seat_no FROM room_seats WHERE room_id = $1)
              AND s NOT IN (SELECT seat_no FROM room_seat_locks WHERE room_id = $1)
            ORDER BY s LIMIT 1`,
          [roomId, rm.max_seats],
        );
        if (!free.rows[0]) throw conflict('no_free_seat');
        const seatNo = free.rows[0].seat_no as number;
        await c.query('INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,$2,$3)', [roomId, seatNo, uid]);
        return seatNo;
      });
      await this.sync(() => this.voice.setCanPublish(roomId, uid, true));
      return { id: '', roomId, uid, status: 'approved', createdAt: new Date().toISOString(), seat: out } as SeatRequest;
    }

    // idempotent: طلب معلّق واحد لكل مستخدم
    const r = await this.pool.query(
      `INSERT INTO seat_requests(room_id, uid) VALUES ($1,$2)
       ON CONFLICT (room_id, uid) WHERE status = 'pending' DO UPDATE SET uid = EXCLUDED.uid
       RETURNING id, room_id, uid, status, created_at`,
      [roomId, uid],
    );
    return this.mapReq(r.rows[0]);
  }

  async listSeatRequests(actor: string, roomId: string): Promise<SeatRequest[]> {
    await this.openRoom(this.pool, roomId);
    await this.requireStaff(this.pool, roomId, actor);
    const r = await this.pool.query(
      `SELECT id, room_id, uid, status, created_at FROM seat_requests
        WHERE room_id = $1 AND status = 'pending' ORDER BY created_at`,
      [roomId],
    );
    return r.rows.map((x) => this.mapReq(x));
  }

  async decideSeatRequest(actor: string, roomId: string, requestId: string, approve: boolean): Promise<ActionResult & { seat?: number }> {
    const out = await this.tx(async (c) => {
      // قفل الغرفة يسلسل الموافقات المتزامنة فلا يُمنح مقعدان لنفس الرقم
      const room = await this.openRoom(c, roomId, true);
      await this.requireStaff(c, roomId, actor);

      const rq = await c.query(
        `SELECT id, uid FROM seat_requests WHERE id = $1 AND room_id = $2 AND status = 'pending' FOR UPDATE`,
        [requestId, roomId],
      );
      if (!rq.rows[0]) throw notFound('request_not_found');
      const targetUid = rq.rows[0].uid as string;

      if (!approve) {
        await c.query(
          `UPDATE seat_requests SET status='rejected', decided_by=$2, decided_at=now() WHERE id=$1`,
          [requestId, actor],
        );
        return { seat: undefined as number | undefined, targetUid };
      }

      await this.assertNotBanned(c, roomId, targetUid);
      const free = await c.query(
        `SELECT s AS seat_no FROM generate_series(0, $2::int - 1) s
          WHERE s NOT IN (SELECT seat_no FROM room_seats WHERE room_id = $1)
            AND s NOT IN (SELECT seat_no FROM room_seat_locks WHERE room_id = $1)
          ORDER BY s LIMIT 1`,
        [roomId, room.max_seats],
      );
      if (!free.rows[0]) throw conflict('no_free_seat');
      const seatNo = free.rows[0].seat_no as number;
      await c.query('INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,$2,$3)', [roomId, seatNo, targetUid]);
      await c.query(
        `UPDATE seat_requests SET status='approved', decided_by=$2, decided_at=now() WHERE id=$1`,
        [requestId, actor],
      );
      return { seat: seatNo, targetUid };
    });

    const voiceSynced = out.seat === undefined ? true : await this.sync(() => this.voice.setCanPublish(roomId, out.targetUid, true));
    return { ok: true, voiceSynced, seat: out.seat };
  }

  /** قفل/فتح مقعد (للإدارة). لا يمكن قفل مقعد المالك (0) ولا مقعد مشغول. */
  async setSeatLocked(actor: string, roomId: string, seatNo: number, locked: boolean): Promise<{ lockedSeats: number[] }> {
    return this.tx(async (c) => {
      const room = await this.openRoom(c, roomId, true);
      await this.requireStaff(c, roomId, actor);
      if (!Number.isInteger(seatNo) || seatNo < 0 || seatNo >= (room.max_seats as number)) throw badRequest('invalid_seat');
      if (locked) {
        const occ = await c.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND seat_no = $2', [roomId, seatNo]);
        if (occ.rowCount) throw conflict('seat_occupied');
        await c.query(
          'INSERT INTO room_seat_locks(room_id, seat_no, locked_by) VALUES ($1,$2,$3) ON CONFLICT DO NOTHING', [roomId, seatNo, actor]);
      } else {
        await c.query('DELETE FROM room_seat_locks WHERE room_id = $1 AND seat_no = $2', [roomId, seatNo]);
      }
      const r = await c.query('SELECT seat_no FROM room_seat_locks WHERE room_id = $1 ORDER BY seat_no', [roomId]);
      return { lockedSeats: r.rows.map((x) => x.seat_no as number) };
    });
  }

  /** الانتقال من مقعدي إلى مقعد فارغ غير مقفل (دون موافقة جديدة). مقعد المالك (0) ثابت. */
  async moveSeat(uid: string, roomId: string, seatNo: number): Promise<{ seat: number }> {
    return this.tx(async (c) => {
      const room = await this.openRoom(c, roomId, true);
      // مقعد 0 مخصّص للمالك في وضع 9 فقط؛ في بقية الأوضاع مقعد عادي ويتنقل المالك بحرية
      const min = (room.max_seats as number) === 9 ? 1 : 0;
      if (!Number.isInteger(seatNo) || seatNo < min || seatNo >= (room.max_seats as number)) throw badRequest('invalid_seat');
      const mine = await c.query('SELECT seat_no FROM room_seats WHERE room_id = $1 AND uid = $2 FOR UPDATE', [roomId, uid]);
      if (!mine.rows[0]) throw conflict('not_seated');
      if ((room.max_seats as number) === 9 && (await this.roleOf(c, roomId, uid)) === 'owner') throw conflict('owner_seat_fixed');
      if ((await c.query('SELECT 1 FROM room_seat_locks WHERE room_id = $1 AND seat_no = $2', [roomId, seatNo])).rowCount) throw conflict('seat_locked');
      if ((await c.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND seat_no = $2', [roomId, seatNo])).rowCount) throw conflict('seat_taken');
      await c.query('UPDATE room_seats SET seat_no = $3 WHERE room_id = $1 AND uid = $2', [roomId, uid, seatNo]);
      return { seat: seatNo };
    });
  }

  async leaveSeat(uid: string, roomId: string): Promise<ActionResult> {
    await this.openRoom(this.pool, roomId);
    // المالك لا يترك مقعده؛ يغلق الغرفة بدلاً من ذلك
    if ((await this.roleOf(this.pool, roomId, uid)) === 'owner') throw conflict('owner_cannot_leave_seat');
    const r = await this.pool.query('DELETE FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    if (!r.rowCount) throw conflict('not_seated');
    return { ok: true, voiceSynced: await this.sync(() => this.voice.setCanPublish(roomId, uid, false)) };
  }

  // ---------- الحضور والتنظيف ----------

  /** نبضة حضور من العميل. تعيد مقعده الحالي ليكتشف العميل أنه أُزيل (انقطاع/تنظيف) ويتزامن. */
  async heartbeat(uid: string, roomId: string): Promise<{ seat: number | null; role: Role }> {
    await this.openRoom(this.pool, roomId);
    await this.assertNotBanned(this.pool, roomId, uid);
    if (!(await this.hasAccess(this.pool, roomId, uid))) throw forbidden('join_required');
    await this.pool.query(
      'INSERT INTO room_presence(room_id, uid) VALUES ($1,$2) ON CONFLICT (room_id, uid) DO UPDATE SET last_seen = now()',
      [roomId, uid],
    );
    const seat = await this.pool.query('SELECT seat_no FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    return { seat: (seat.rows[0]?.seat_no as number | undefined) ?? null, role: await this.roleOf(this.pool, roomId, uid) };
  }

  /** مغادرة صريحة للغرفة. المالك مغادرته تغلق الغرفة. idempotent: غرفة مغلقة = نجاح. */
  async leaveRoom(uid: string, roomId: string): Promise<ActionResult & { closed: boolean }> {
    const room = await this.pool.query(`SELECT owner_uid FROM rooms WHERE id = $1 AND status = 'open'`, [roomId]);
    if (!room.rows[0]) return { ok: true, voiceSynced: true, closed: true };
    if (room.rows[0].owner_uid === uid) {
      const r = await this.closeRoom(uid, roomId);
      return { ...r, closed: true };
    }
    const had = await this.tx(async (c) => {
      const d = await c.query('DELETE FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
      await c.query(`UPDATE seat_requests SET status='rejected', decided_at=now() WHERE room_id=$1 AND uid=$2 AND status='pending'`, [roomId, uid]);
      await c.query('DELETE FROM room_presence WHERE room_id = $1 AND uid = $2', [roomId, uid]);
      return (d.rowCount ?? 0) > 0;
    });
    const synced = await this.sync(() => this.voice.removeParticipant(roomId, uid));
    return { ok: true, voiceSynced: had ? synced : true, closed: false };
  }

  private lastSweep = 0;
  /** تنظيف كسول: مرة كل 5 ثوانٍ كحد أقصى لكل نسخة. */
  private async maybeSweep(): Promise<void> {
    const now = Date.now();
    if (now - this.lastSweep < 5000) return;
    this.lastSweep = now;
    try {
      await this.sweepPresence();
    } catch (e) {
      this.onVoiceError(e);
    }
  }

  /**
   * ينظّف الحضور المنتهي: (1) يغلق الغرف التي انقطع مالكها بعد فترة السماح، (2) يحرّر مقاعد المنقطعين،
   * (3) يحذف نبضاتهم وطلباتهم المعلّقة، ثم يُخرجهم من LiveKit بأفضل جهد.
   */
  async sweepPresence(ttlSeconds: number = PRESENCE_TTL_S): Promise<{ closedRooms: number; releasedSeats: number }> {
    const closed = await this.pool.query(
      `UPDATE rooms r SET status = 'closed', closed_at = now()
        WHERE r.status = 'open' AND r.created_at < now() - make_interval(secs => $1)
          AND NOT EXISTS (SELECT 1 FROM room_presence p WHERE p.room_id = r.id AND p.uid = r.owner_uid AND p.last_seen > now() - make_interval(secs => $1))
        RETURNING r.id`,
      [ttlSeconds],
    );
    const closedIds = closed.rows.map((x) => x.id as string);
    if (closedIds.length) {
      await this.pool.query(`UPDATE seat_requests SET status='rejected', decided_at=now() WHERE room_id = ANY($1::uuid[]) AND status='pending'`, [closedIds]);
      await this.pool.query('DELETE FROM room_seats WHERE room_id = ANY($1::uuid[])', [closedIds]);
      await this.pool.query('DELETE FROM room_presence WHERE room_id = ANY($1::uuid[])', [closedIds]);
    }
    const released = await this.pool.query(
      `DELETE FROM room_seats s USING rooms r
        WHERE r.id = s.room_id AND r.status = 'open' AND s.uid <> r.owner_uid
          AND s.seated_at < now() - make_interval(secs => $1)
          AND NOT EXISTS (SELECT 1 FROM room_presence p WHERE p.room_id = s.room_id AND p.uid = s.uid AND p.last_seen > now() - make_interval(secs => $1))
        RETURNING s.room_id, s.uid`,
      [ttlSeconds],
    );
    const stale = await this.pool.query(
      `DELETE FROM room_presence WHERE last_seen < now() - make_interval(secs => $1) RETURNING room_id, uid`,
      [ttlSeconds],
    );
    if (stale.rows.length) {
      await this.pool.query(
        `UPDATE seat_requests q SET status='rejected', decided_at=now()
          WHERE q.status='pending' AND EXISTS (SELECT 1 FROM unnest($1::uuid[], $2::text[]) AS t(room_id, uid) WHERE t.room_id = q.room_id AND t.uid = q.uid)`,
        [stale.rows.map((x) => x.room_id), stale.rows.map((x) => x.uid)],
      );
    }
    for (const id of closedIds) await this.sync(() => this.voice.closeRoom(id));
    for (const x of released.rows) await this.sync(() => this.voice.removeParticipant(x.room_id as string, x.uid as string));
    return { closedRooms: closedIds.length, releasedSeats: released.rows.length };
  }

  /** كتم الذات: يتاح لأي جالس على مقعد بمن فيهم المالك. الخادم يكتم المسار؛ إلغاء الكتم يتم من العميل. */
  async muteSelf(uid: string, roomId: string): Promise<ActionResult> {
    await this.openRoom(this.pool, roomId);
    const seat = await this.pool.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
    if (!seat.rowCount) throw conflict('not_seated');
    return { ok: true, voiceSynced: await this.sync(() => this.voice.muteParticipant(roomId, uid)) };
  }

  // ---------- الإشراف ----------

  async mute(actor: string, roomId: string, target: string): Promise<ActionResult> {
    await this.openRoom(this.pool, roomId);
    await this.assertCanActOn(this.pool, roomId, actor, target);
    return { ok: true, voiceSynced: await this.sync(() => this.voice.muteParticipant(roomId, target)) };
  }

  async kick(actor: string, roomId: string, target: string, ban: boolean): Promise<ActionResult> {
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      // حماية VIP: منع الطرد يحمي من الطرد والحظر، وحماية الحظر تحمي من الحظر فقط
      const actorRole = await this.roleOf(c, roomId, actor);
      if (actorRole !== 'owner') {
        if (await this.perk(target, 'kick_immunity')) throw forbidden('vip_protected');
        if (ban && (await this.perk(target, 'ban_protection'))) throw forbidden('vip_protected');
      }
      // امتياز «إزالة المستخدمين»: طرد (لا حظر) أي عضو عادي حتى بلا رتبة إشراف
      const vipKick = !ban && actor !== target && actorRole === 'member'
        && (await this.roleOf(c, roomId, target)) === 'member' && (await this.perk(actor, 'kick_users'));
      if (!vipKick) await this.assertCanActOn(c, roomId, actor, target);
      else if (!(await c.query(
        "SELECT 1 FROM room_presence WHERE room_id=$1 AND uid=$2 AND last_seen > now()-interval '2 minutes'",
        [roomId, actor])).rowCount) throw forbidden();
      await c.query('DELETE FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, target]);
      await c.query(`UPDATE seat_requests SET status='rejected', decided_at=now() WHERE room_id=$1 AND uid=$2 AND status='pending'`, [roomId, target]);
      if (ban) {
        await c.query(`DELETE FROM room_roles WHERE room_id = $1 AND uid = $2 AND role = 'moderator'`, [roomId, target]);
        await c.query(
          'INSERT INTO room_bans(room_id, uid, banned_by) VALUES ($1,$2,$3) ON CONFLICT DO NOTHING',
          [roomId, target, actor],
        );
      }
    });
    return { ok: true, voiceSynced: await this.sync(() => this.voice.removeParticipant(roomId, target)) };
  }

  async assertOwner(actor: string, roomId: string): Promise<void> {
    await this.openRoom(this.pool, roomId);
    if ((await this.roleOf(this.pool, roomId, actor)) !== 'owner') throw forbidden('owner_only');
  }

  async setTitle(actor: string, roomId: string, title: string): Promise<{ title: string }> {
    await this.assertOwner(actor, roomId);
    const t = title.trim();
    if (t.length < 3 || t.length > 60) throw badRequest('invalid_title');
    await this.pool.query('UPDATE rooms SET title = $2 WHERE id = $1', [roomId, t]);
    return { title: t };
  }

  /** يحفظ مسار الصورة الجديد ويعيد القديم لحذفه. */
  async setImagePath(actor: string, roomId: string, path: string): Promise<string | null> {
    await this.assertOwner(actor, roomId);
    const old = await this.pool.query('SELECT image_path FROM rooms WHERE id = $1', [roomId]);
    await this.pool.query('UPDATE rooms SET image_path = $2 WHERE id = $1', [roomId, path]);
    return (old.rows[0]?.image_path as string | null) ?? null;
  }

  async setModerator(actor: string, roomId: string, target: string, makeMod: boolean): Promise<void> {
    await this.tx(async (c) => {
      await this.openRoom(c, roomId, true);
      if ((await this.roleOf(c, roomId, actor)) !== 'owner') throw forbidden('owner_only');
      if (target === actor) throw badRequest('cannot_target_self');
      if (makeMod) {
        await this.assertNotBanned(c, roomId, target);
        const n = await c.query(`SELECT count(*)::int AS n FROM room_roles WHERE room_id = $1 AND role = 'moderator' AND uid <> $2`, [roomId, target]);
        if ((n.rows[0].n as number) >= MAX_MODERATORS) throw conflict('too_many_moderators');
        await c.query(
          `INSERT INTO room_roles(room_id, uid, role) VALUES ($1,$2,'moderator') ON CONFLICT (room_id, uid) DO NOTHING`,
          [roomId, target],
        );
      } else {
        await c.query(`DELETE FROM room_roles WHERE room_id=$1 AND uid=$2 AND role='moderator'`, [roomId, target]);
      }
    });
  }

  private mapReq(x: { id: string; room_id: string; uid: string; status: string; created_at: Date }): SeatRequest {
    return { id: x.id, roomId: x.room_id, uid: x.uid, status: x.status, createdAt: x.created_at.toISOString() };
  }
}
