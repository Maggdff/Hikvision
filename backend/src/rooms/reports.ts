import type pg from 'pg';
import { badRequest, conflict, notFound, tooManyRequests } from '../errors.js';
import type { RoomService } from './service.js';

export class RoomReports {
  constructor(private pool: pg.Pool, private rooms: RoomService) {}

  async submit(uid: string, roomId: string, reason: unknown, note: unknown) {
    if (typeof reason !== 'string' || !['harassment','spam','unsafe_content','other'].includes(reason)) throw badRequest('invalid_reason');
    if (typeof note !== 'string' || [...note].length > 400 || note.includes('\u0000')) throw badRequest('invalid_note');
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      await this.rooms.assertCanEnter(uid, roomId, c);
      await c.query("SELECT pg_advisory_xact_lock(hashtext('room-report'), hashtext($1))", [uid]);
      const open = await c.query("SELECT id FROM room_reports WHERE reporter_uid=$1 AND room_id=$2 AND status='open'", [uid, roomId]);
      if (open.rowCount) {
        await c.query('COMMIT');
        return { id: open.rows[0].id, existing: true };
      }
      const rate = await c.query("SELECT 1 FROM room_reports WHERE reporter_uid=$1 AND created_at > now() - interval '24 hours' LIMIT 10", [uid]);
      if (rate.rowCount === 10) throw tooManyRequests('report_limit');
      const added = await c.query('INSERT INTO room_reports(room_id,reporter_uid,reason,note) VALUES ($1,$2,$3,$4) RETURNING id',
        [roomId, uid, reason, note.trim()]);
      await c.query('COMMIT');
      return { id: added.rows[0].id, existing: false };
    } catch (error) {
      await c.query('ROLLBACK');
      throw error;
    } finally {
      c.release();
    }
  }

  async pending() {
    const rows = await this.pool.query(`SELECT r.id, r.room_id AS "roomId", rooms.title, r.reason, r.note, r.created_at AS "createdAt"
      FROM room_reports r JOIN rooms ON rooms.id=r.room_id WHERE r.status='open'
      ORDER BY r.created_at, r.id LIMIT 50`);
    return rows.rows;
  }

  async decide(uid: string, id: string, status: unknown) {
    if (status !== 'reviewed' && status !== 'dismissed') throw badRequest('invalid_status');
    const result = await this.pool.query(`UPDATE room_reports SET status=$2, decided_by=$3, decided_at=now()
      WHERE id=$1 AND status='open' RETURNING id`, [id, status, uid]);
    if (result.rowCount) return;
    const prior = await this.pool.query('SELECT status, decided_by FROM room_reports WHERE id=$1', [id]);
    if (!prior.rowCount) throw notFound('report_not_found');
    if (prior.rows[0].status !== status || prior.rows[0].decided_by !== uid) throw conflict('report_decided');
  }
}
