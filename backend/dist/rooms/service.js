import { badRequest, conflict, forbidden, notFound } from '../errors.js';
const RANK = { owner: 3, moderator: 2, member: 1 };
export class RoomService {
    pool;
    voice;
    onVoiceError;
    constructor(pool, voice, onVoiceError = () => { }) {
        this.pool = pool;
        this.voice = voice;
        this.onVoiceError = onVoiceError;
    }
    // ---------- أدوات داخلية ----------
    async tx(fn) {
        const c = await this.pool.connect();
        try {
            await c.query('BEGIN');
            const r = await fn(c);
            await c.query('COMMIT');
            return r;
        }
        catch (e) {
            await c.query('ROLLBACK');
            throw e;
        }
        finally {
            c.release();
        }
    }
    async sync(fn) {
        try {
            await fn();
            return true;
        }
        catch (e) {
            this.onVoiceError(e);
            return false;
        }
    }
    async roleOf(q, roomId, uid) {
        const r = await q.query('SELECT role FROM room_roles WHERE room_id = $1 AND uid = $2', [roomId, uid]);
        return r.rows[0]?.role ?? 'member';
    }
    async openRoom(q, roomId, lock = false) {
        const r = await q.query(`SELECT id, owner_uid, max_seats FROM rooms WHERE id = $1 AND status = 'open' ${lock ? 'FOR UPDATE' : ''}`, [roomId]);
        if (!r.rows[0])
            throw notFound('room_not_found');
        return r.rows[0];
    }
    async assertNotBanned(q, roomId, uid) {
        const r = await q.query('SELECT 1 FROM room_bans WHERE room_id = $1 AND uid = $2', [roomId, uid]);
        if (r.rowCount)
            throw forbidden('banned_from_room');
    }
    async requireStaff(q, roomId, uid) {
        const role = await this.roleOf(q, roomId, uid);
        if (role === 'member')
            throw forbidden('staff_only');
        return role;
    }
    /** المنفِّذ يجب أن تكون رتبته أعلى من رتبة الهدف، ولا يستهدف نفسه. */
    async assertCanActOn(q, roomId, actor, target) {
        if (actor === target)
            throw badRequest('cannot_target_self');
        const a = await this.requireStaff(q, roomId, actor);
        const t = await this.roleOf(q, roomId, target);
        if (RANK[a] <= RANK[t])
            throw forbidden('insufficient_role');
    }
    // ---------- الغرف ----------
    async createRoom(uid, title, topic, maxSeats = 8) {
        const cleanTitle = title.trim();
        if (cleanTitle.length < 3 || cleanTitle.length > 60)
            throw badRequest('invalid_title');
        const cleanTopic = topic?.trim() || null;
        if (cleanTopic && cleanTopic.length > 30)
            throw badRequest('invalid_topic');
        try {
            return await this.tx(async (c) => {
                const r = await c.query(`INSERT INTO rooms(owner_uid, title, topic, max_seats) VALUES ($1,$2,$3,$4)
           RETURNING id, created_at`, [uid, cleanTitle, cleanTopic, maxSeats]);
                const id = r.rows[0].id;
                await c.query(`INSERT INTO room_roles(room_id, uid, role) VALUES ($1,$2,'owner')`, [id, uid]);
                await c.query(`INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,0,$2)`, [id, uid]);
                return {
                    id,
                    title: cleanTitle,
                    topic: cleanTopic,
                    ownerUid: uid,
                    seatedCount: 1,
                    maxSeats,
                    createdAt: r.rows[0].created_at.toISOString(),
                };
            });
        }
        catch (e) {
            if (e.code === '23505')
                throw conflict('active_room_exists');
            throw e;
        }
    }
    async listOpenRooms(limit = 50) {
        const r = await this.pool.query(`SELECT r.id, r.title, r.topic, r.owner_uid, r.max_seats, r.created_at,
              (SELECT count(*) FROM room_seats s WHERE s.room_id = r.id)::int AS seated
         FROM rooms r WHERE r.status = 'open'
         ORDER BY r.created_at DESC LIMIT $1`, [Math.min(Math.max(limit, 1), 100)]);
        return r.rows.map((x) => ({
            id: x.id,
            title: x.title,
            topic: x.topic,
            ownerUid: x.owner_uid,
            seatedCount: x.seated,
            maxSeats: x.max_seats,
            createdAt: x.created_at.toISOString(),
        }));
    }
    async closeRoom(actor, roomId) {
        await this.tx(async (c) => {
            await this.openRoom(c, roomId, true);
            if ((await this.roleOf(c, roomId, actor)) !== 'owner')
                throw forbidden('owner_only');
            await c.query(`UPDATE rooms SET status = 'closed', closed_at = now() WHERE id = $1`, [roomId]);
            await c.query(`UPDATE seat_requests SET status = 'rejected', decided_at = now() WHERE room_id = $1 AND status = 'pending'`, [roomId]);
            await c.query('DELETE FROM room_seats WHERE room_id = $1', [roomId]);
        });
        return { ok: true, voiceSynced: await this.sync(() => this.voice.closeRoom(roomId)) };
    }
    // ---------- الانضمام ----------
    async join(uid, roomId) {
        await this.openRoom(this.pool, roomId);
        await this.assertNotBanned(this.pool, roomId, uid);
        const role = await this.roleOf(this.pool, roomId, uid);
        const seat = await this.pool.query('SELECT seat_no FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
        const seatNo = seat.rows[0]?.seat_no ?? null;
        const token = await this.voice.issueToken({ roomId, uid, canPublish: seatNo !== null });
        return { token, url: this.voice.publicUrl, role, seat: seatNo };
    }
    // ---------- المقاعد ----------
    async requestSeat(uid, roomId) {
        await this.openRoom(this.pool, roomId);
        await this.assertNotBanned(this.pool, roomId, uid);
        const seated = await this.pool.query('SELECT 1 FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
        if (seated.rowCount)
            throw conflict('already_seated');
        // idempotent: طلب معلّق واحد لكل مستخدم
        const r = await this.pool.query(`INSERT INTO seat_requests(room_id, uid) VALUES ($1,$2)
       ON CONFLICT (room_id, uid) WHERE status = 'pending' DO UPDATE SET uid = EXCLUDED.uid
       RETURNING id, room_id, uid, status, created_at`, [roomId, uid]);
        return this.mapReq(r.rows[0]);
    }
    async listSeatRequests(actor, roomId) {
        await this.openRoom(this.pool, roomId);
        await this.requireStaff(this.pool, roomId, actor);
        const r = await this.pool.query(`SELECT id, room_id, uid, status, created_at FROM seat_requests
        WHERE room_id = $1 AND status = 'pending' ORDER BY created_at`, [roomId]);
        return r.rows.map((x) => this.mapReq(x));
    }
    async decideSeatRequest(actor, roomId, requestId, approve) {
        const out = await this.tx(async (c) => {
            // قفل الغرفة يسلسل الموافقات المتزامنة فلا يُمنح مقعدان لنفس الرقم
            const room = await this.openRoom(c, roomId, true);
            await this.requireStaff(c, roomId, actor);
            const rq = await c.query(`SELECT id, uid FROM seat_requests WHERE id = $1 AND room_id = $2 AND status = 'pending' FOR UPDATE`, [requestId, roomId]);
            if (!rq.rows[0])
                throw notFound('request_not_found');
            const targetUid = rq.rows[0].uid;
            if (!approve) {
                await c.query(`UPDATE seat_requests SET status='rejected', decided_by=$2, decided_at=now() WHERE id=$1`, [requestId, actor]);
                return { seat: undefined, targetUid };
            }
            await this.assertNotBanned(c, roomId, targetUid);
            const free = await c.query(`SELECT s AS seat_no FROM generate_series(0, $2::int - 1) s
          WHERE s NOT IN (SELECT seat_no FROM room_seats WHERE room_id = $1)
          ORDER BY s LIMIT 1`, [roomId, room.max_seats]);
            if (!free.rows[0])
                throw conflict('no_free_seat');
            const seatNo = free.rows[0].seat_no;
            await c.query('INSERT INTO room_seats(room_id, seat_no, uid) VALUES ($1,$2,$3)', [roomId, seatNo, targetUid]);
            await c.query(`UPDATE seat_requests SET status='approved', decided_by=$2, decided_at=now() WHERE id=$1`, [requestId, actor]);
            return { seat: seatNo, targetUid };
        });
        const voiceSynced = out.seat === undefined ? true : await this.sync(() => this.voice.setCanPublish(roomId, out.targetUid, true));
        return { ok: true, voiceSynced, seat: out.seat };
    }
    async leaveSeat(uid, roomId) {
        await this.openRoom(this.pool, roomId);
        // المالك لا يترك مقعده؛ يغلق الغرفة بدلاً من ذلك
        if ((await this.roleOf(this.pool, roomId, uid)) === 'owner')
            throw conflict('owner_cannot_leave_seat');
        const r = await this.pool.query('DELETE FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, uid]);
        if (!r.rowCount)
            throw conflict('not_seated');
        return { ok: true, voiceSynced: await this.sync(() => this.voice.setCanPublish(roomId, uid, false)) };
    }
    // ---------- الإشراف ----------
    async mute(actor, roomId, target) {
        await this.openRoom(this.pool, roomId);
        await this.assertCanActOn(this.pool, roomId, actor, target);
        return { ok: true, voiceSynced: await this.sync(() => this.voice.muteParticipant(roomId, target)) };
    }
    async kick(actor, roomId, target, ban) {
        await this.tx(async (c) => {
            await this.openRoom(c, roomId, true);
            await this.assertCanActOn(c, roomId, actor, target);
            await c.query('DELETE FROM room_seats WHERE room_id = $1 AND uid = $2', [roomId, target]);
            await c.query(`UPDATE seat_requests SET status='rejected', decided_at=now() WHERE room_id=$1 AND uid=$2 AND status='pending'`, [roomId, target]);
            if (ban) {
                await c.query(`DELETE FROM room_roles WHERE room_id = $1 AND uid = $2 AND role = 'moderator'`, [roomId, target]);
                await c.query('INSERT INTO room_bans(room_id, uid, banned_by) VALUES ($1,$2,$3) ON CONFLICT DO NOTHING', [roomId, target, actor]);
            }
        });
        return { ok: true, voiceSynced: await this.sync(() => this.voice.removeParticipant(roomId, target)) };
    }
    async setModerator(actor, roomId, target, makeMod) {
        await this.tx(async (c) => {
            await this.openRoom(c, roomId, true);
            if ((await this.roleOf(c, roomId, actor)) !== 'owner')
                throw forbidden('owner_only');
            if (target === actor)
                throw badRequest('cannot_target_self');
            if (makeMod) {
                await this.assertNotBanned(c, roomId, target);
                await c.query(`INSERT INTO room_roles(room_id, uid, role) VALUES ($1,$2,'moderator') ON CONFLICT (room_id, uid) DO NOTHING`, [roomId, target]);
            }
            else {
                await c.query(`DELETE FROM room_roles WHERE room_id=$1 AND uid=$2 AND role='moderator'`, [roomId, target]);
            }
        });
    }
    mapReq(x) {
        return { id: x.id, roomId: x.room_id, uid: x.uid, status: x.status, createdAt: x.created_at.toISOString() };
    }
}
