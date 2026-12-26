import type pg from 'pg';
import { HttpError, badRequest } from '../errors.js';

/** تخزين الكائنات (Supabase Storage في الإنتاج، ومزيّف في الاختبارات). */
export interface ObjectStore {
  /** Optional namespace for newly written objects (immutable historical paths remain unchanged). */
  pathForWrite?(path: string): string;
  put(path: string, bytes: Buffer, contentType: string): Promise<void>;
  remove(path: string): Promise<void>;
  publicUrl(path: string): string;
}

/** Supabase Storage عبر REST: يحتاج مفتاح service_role على الخادم فقط (لا يصل التطبيق أبداً). */
export class SupabaseStore implements ObjectStore {
  constructor(private readonly url: string, private readonly serviceKey: string, private readonly bucket: string) {}

  private headers(extra: Record<string, string> = {}) {
    // المفاتيح الجديدة sb_secret_* ليست JWT فتُرسل في apikey فقط؛ مفتاح service_role القديم (JWT) يُرسل أيضاً كـ Bearer
    const jwt = this.serviceKey.startsWith('eyJ');
    return { apikey: this.serviceKey, ...(jwt ? { Authorization: `Bearer ${this.serviceKey}` } : {}), ...extra };
  }

  async put(path: string, bytes: Buffer, contentType: string): Promise<void> {
    const r = await fetch(`${this.url}/storage/v1/object/${this.bucket}/${path}`, {
      method: 'POST',
      headers: this.headers({ 'Content-Type': contentType, 'x-upsert': 'true', 'Cache-Control': 'max-age=31536000' }),
      body: new Uint8Array(bytes),
      signal: AbortSignal.timeout(20000),
    });
    if (!r.ok) throw new HttpError(502, 'storage_failed');
  }

  async remove(path: string): Promise<void> {
    await fetch(`${this.url}/storage/v1/object/${this.bucket}/${path}`, {
      method: 'DELETE', headers: this.headers(), signal: AbortSignal.timeout(10000),
    }).catch(() => {});
  }

  publicUrl(path: string): string {
    return `${this.url}/storage/v1/object/public/${this.bucket}/${path}`;
  }
}

export interface Photo { slot: number; url: string }

const MAX_BYTES = 1_500_000;

/** نوع الصورة من توقيع البايتات (لا نثق باسم الملف ولا بترويسة المرسل). */
function sniff(b: Buffer): { ext: string; type: string } | null {
  if (b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return { ext: 'jpg', type: 'image/jpeg' };
  if (b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return { ext: 'png', type: 'image/png' };
  if (b.subarray(0, 4).toString('latin1') === 'GIF8') return { ext: 'gif', type: 'image/gif' };
  if (b.subarray(0, 4).toString('latin1') === 'RIFF' && b.subarray(8, 12).toString('latin1') === 'WEBP') return { ext: 'webp', type: 'image/webp' };
  return null;
}

export class PhotoService {
  /** يُضبط من التطبيق: هل يحق للمستخدم رفع GIF (امتياز الصورة الرمزية الديناميكية)؟ */
  canGif: (uid: string) => Promise<boolean> = async () => false;

  constructor(private readonly pool: pg.Pool, private readonly store?: ObjectStore) {}

  async list(uid: string): Promise<Photo[]> {
    if (!this.store) return [];
    const r = await this.pool.query('SELECT slot, path FROM user_photos WHERE uid = $1 ORDER BY slot', [uid]);
    return r.rows.map((x) => ({ slot: x.slot as number, url: this.store!.publicUrl(x.path as string) }));
  }

  private checkSlot(slot: number) {
    if (!Number.isInteger(slot) || slot < 0 || slot > 3) throw badRequest('invalid_slot');
  }

  /** JPEG أو PNG أو WebP (يصغّرها التطبيق قبل الرفع): نتحقق من التوقيع والحجم. */
  async set(uid: string, slot: number, bytes: unknown): Promise<Photo> {
    this.checkSlot(slot);
    if (!this.store) throw new HttpError(503, 'storage_not_configured');
    if (!Buffer.isBuffer(bytes) || bytes.length < 32 || bytes.length > MAX_BYTES) throw badRequest('invalid_image');
    const kind = sniff(bytes);
    if (!kind || (bytes.length < 1000 && kind.ext === 'jpg' && bytes.readUInt16BE(bytes.length - 2) !== 0xffd9)) throw badRequest('invalid_image');
    if (kind.ext === 'gif' && !(await this.canGif(uid))) throw new HttpError(403, 'vip_required');
    const relative = `${uid}/${slot}-${Date.now().toString(36)}.${kind.ext}`;
    const path = this.store.pathForWrite?.(relative) ?? relative;
    await this.store.put(path, bytes, kind.type);
    const old = await this.pool.query('SELECT path FROM user_photos WHERE uid = $1 AND slot = $2', [uid, slot]);
    await this.pool.query(
      `INSERT INTO user_photos(uid, slot, path) VALUES ($1,$2,$3)
       ON CONFLICT (uid, slot) DO UPDATE SET path = $3, updated_at = now()`,
      [uid, slot, path],
    );
    if (old.rows[0]) await this.store.remove(old.rows[0].path as string);
    return { slot, url: this.store.publicUrl(path) };
  }

  async remove(uid: string, slot: number): Promise<void> {
    this.checkSlot(slot);
    const r = await this.pool.query('DELETE FROM user_photos WHERE uid = $1 AND slot = $2 RETURNING path', [uid, slot]);
    if (r.rows[0] && this.store) await this.store.remove(r.rows[0].path as string);
  }

  /** رفع صورة عامة (مثل صورة الغرفة) بعد التحقق من التوقيع والحجم. يعيد المسار والرابط. */
  async putObject(prefix: string, bytes: unknown): Promise<{ path: string; url: string }> {
    if (!this.store) throw new HttpError(503, 'storage_not_configured');
    if (!Buffer.isBuffer(bytes) || bytes.length < 1000 || bytes.length > MAX_BYTES) throw badRequest('invalid_image');
    const kind = sniff(bytes);
    if (!kind) throw badRequest('invalid_image');
    const relative = `${prefix}/${Date.now().toString(36)}.${kind.ext}`;
    const path = this.store.pathForWrite?.(relative) ?? relative;
    await this.store.put(path, bytes, kind.type);
    return { path, url: this.store.publicUrl(path) };
  }

  /** رسالة صوتية (AAC داخل MP4/M4A): يُتحقق من توقيع ftyp والحجم. */
  async putAudio(prefix: string, bytes: unknown): Promise<{ path: string }> {
    if (!this.store) throw new HttpError(503, 'storage_not_configured');
    if (!Buffer.isBuffer(bytes) || bytes.length < 600 || bytes.length > 900_000) throw badRequest('invalid_audio');
    if (bytes.subarray(4, 8).toString('latin1') !== 'ftyp') throw badRequest('invalid_audio');
    const relative = `${prefix}/${Date.now().toString(36)}.m4a`;
    const path = this.store.pathForWrite?.(relative) ?? relative;
    await this.store.put(path, bytes, 'audio/mp4');
    return { path };
  }

  async removeObject(path: string): Promise<void> {
    if (this.store) await this.store.remove(path);
  }
}
