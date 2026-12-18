import { randomBytes } from 'node:crypto';
import type pg from 'pg';
import { HttpError, badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { ObjectStore } from '../photos/service.js';
import type { RoomChecks } from '../games/service.js';

const MAX_BYTES = 20_000_000;
const MIN_BYTES = 10_000;
const MAX_TRACKS_PER_ROOM = 15;

/** نوع الملف الصوتي من توقيع البايتات (لا نثق بالامتداد ولا بترويسة المرسل). */
function sniff(b: Buffer): { ext: string; type: string } | null {
  if (b.subarray(0, 3).toString('latin1') === 'ID3') return { ext: 'mp3', type: 'audio/mpeg' };
  if (b[0] === 0xff && (b[1]! & 0xf6) === 0xf0) return { ext: 'aac', type: 'audio/aac' };
  if (b[0] === 0xff && (b[1]! & 0xe0) === 0xe0) return { ext: 'mp3', type: 'audio/mpeg' };
  if (b.subarray(4, 8).toString('latin1') === 'ftyp') return { ext: 'm4a', type: 'audio/mp4' };
  if (b.subarray(0, 4).toString('latin1') === 'OggS') return { ext: 'ogg', type: 'audio/ogg' };
  if (b.subarray(0, 4).toString('latin1') === 'RIFF' && b.subarray(8, 12).toString('latin1') === 'WAVE') return { ext: 'wav', type: 'audio/wav' };
  return null;
}

export interface RoomTrack { id: string; title: string; uploaderUid: string; url: string }

export class TrackService {
  constructor(
    private readonly pool: pg.Pool,
    private readonly rooms: RoomChecks,
    private readonly store?: ObjectStore,
  ) {}

  private async requireStaff(uid: string, roomId: string) {
    await this.rooms.assertCanEnter(uid, roomId);
    if (!(await this.rooms.staffRole(roomId, uid))) throw forbidden('staff_only');
  }

  async upload(uid: string, roomId: string, rawTitle: string, bytes: unknown): Promise<RoomTrack> {
    if (!this.store) throw new HttpError(503, 'storage_not_configured');
    await this.requireStaff(uid, roomId);
    if (!Buffer.isBuffer(bytes) || bytes.length < MIN_BYTES || bytes.length > MAX_BYTES) throw badRequest('invalid_audio');
    const kind = sniff(bytes);
    if (!kind) throw badRequest('invalid_audio');
    const title = rawTitle.replace(/\s+/g, ' ').trim().slice(0, 60);
    if (!title) throw badRequest('invalid_title');
    const n = (await this.pool.query('SELECT count(*)::int AS n FROM room_tracks WHERE room_id = $1', [roomId])).rows[0].n as number;
    if (n >= MAX_TRACKS_PER_ROOM) throw conflict('tracks_limit');
    const relative = `music/${roomId}/${randomBytes(8).toString('hex')}.${kind.ext}`;
    const path = this.store.pathForWrite?.(relative) ?? relative;
    await this.store.put(path, bytes, kind.type);
    const r = await this.pool.query(
      `INSERT INTO room_tracks(room_id, uploader_uid, title, path, bytes) VALUES ($1,$2,$3,$4,$5) RETURNING id`,
      [roomId, uid, title, path, bytes.length],
    );
    return { id: r.rows[0].id as string, title, uploaderUid: uid, url: this.store.publicUrl(path) };
  }

  async list(uid: string, roomId: string): Promise<RoomTrack[]> {
    if (!this.store) return [];
    await this.requireStaff(uid, roomId);
    const r = await this.pool.query('SELECT id, title, uploader_uid, path FROM room_tracks WHERE room_id = $1 ORDER BY created_at', [roomId]);
    return r.rows.map((x) => ({ id: x.id as string, title: x.title as string, uploaderUid: x.uploader_uid as string, url: this.store!.publicUrl(x.path as string) }));
  }

  async remove(uid: string, roomId: string, trackId: string): Promise<void> {
    await this.requireStaff(uid, roomId);
    const r = await this.pool.query('DELETE FROM room_tracks WHERE id = $1 AND room_id = $2 RETURNING path', [trackId, roomId]);
    if (!r.rows[0]) throw notFound('track_not_found');
    await this.store?.remove(r.rows[0].path as string);
  }

  /** عند إغلاق الغرفة: نحذف ملفاتها من التخزين (أفضل جهد). */
  async cleanupRoom(roomId: string): Promise<void> {
    const r = await this.pool.query('DELETE FROM room_tracks WHERE room_id = $1 RETURNING path', [roomId]);
    for (const x of r.rows) await this.store?.remove(x.path as string);
  }
}
