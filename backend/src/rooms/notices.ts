import { randomUUID } from 'node:crypto';
import { inflateSync } from 'node:zlib';
import type pg from 'pg';
import { badRequest, HttpError, notFound } from '../errors.js';
import type { ObjectStore } from '../photos/service.js';

const publicActor = `NOT EXISTS (
  SELECT 1 FROM user_vip v WHERE v.uid=$2 AND v.entry_mode IS NOT NULL AND v.expires_at>now()
)`;
const id = /^[a-z0-9_]{2,32}$/;

function validWin(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 1 && value <= 100_000_000;
}

function asset(value: unknown): string {
  if (typeof value !== 'string' || value.length > 420) throw badRequest('invalid_notice_asset');
  const path = value.trim();
  if (/^[A-Za-z0-9_./-]+\.svga$/i.test(path) && !path.startsWith('/') && !path.includes('..')) return path;
  try {
    const url = new URL(path);
    if (url.protocol === 'https:' && url.hostname && !url.username && !url.password && /\.svga$/i.test(url.pathname)) {
      return url.href;
    }
  } catch {
    // Invalid links share the same error as unsupported file types.
  }
  throw badRequest('invalid_notice_asset');
}

async function retainRecent(c: pg.PoolClient, count: number | null) {
  if (count) await c.query("DELETE FROM room_notices WHERE created_at < now() - interval '1 day'");
}

export async function recordGiftNotice(c: pg.PoolClient, event: {
  key: string; roomId: string; uid: string; recipientUid: string; giftId: string; giftName: string; amount: number;
}) {
  const result = await c.query(
    `INSERT INTO room_notices(source_key,room_id,kind,actor_uid,recipient_uid,gift_name,amount,asset_path)
     SELECT $1,r.id,'gift',$2,$3,$4,$5,g.asset_path
     FROM room_notice_rules g JOIN rooms r ON r.id=$6
     WHERE g.kind='gift' AND g.active AND g.gift_id=$7 AND ${publicActor}
     ORDER BY g.priority,g.id LIMIT 1
     ON CONFLICT (source_key) DO NOTHING`,
    [event.key, event.uid, event.recipientUid, event.giftName, event.amount, event.roomId, event.giftId]);
  await retainRecent(c, result.rowCount);
}

export async function recordWinNotice(c: pg.PoolClient, event: {key: string; uid: string; amount: number; roomId: string | null}) {
  if (event.amount <= 0) return;
  const result = await c.query(
    `INSERT INTO room_notices(source_key,room_id,kind,actor_uid,amount,asset_path)
     SELECT $1,r.id,'win',$2,$3,s.asset_path
     FROM room_notice_rules s JOIN rooms r ON r.id=COALESCE($4::uuid,(
       SELECT p.room_id FROM room_presence p
       WHERE p.uid=$2 AND p.last_seen>now()-interval '45 seconds'
       ORDER BY p.last_seen DESC,p.room_id LIMIT 1
     ))
     WHERE s.kind='win' AND s.active AND $3>=s.min_win AND ${publicActor}
     ORDER BY s.min_win DESC,s.priority,s.id LIMIT 1
     ON CONFLICT (source_key) DO NOTHING`,
    [event.key, event.uid, event.amount, event.roomId]);
  await retainRecent(c, result.rowCount);
}

export class RoomNotices {
  constructor(
    private readonly pool: pg.Pool,
    private readonly url: (path: string | null, updatedAt: Date) => string | null,
    private readonly storage?: ObjectStore,
  ) {}

  async feed(uid: string) {
    const { rows } = await this.pool.query(
      `SELECT n.*,r.title,r.status,r.entry_locked,(r.password_hash IS NOT NULL) AS is_private FROM room_notices n JOIN rooms r ON r.id=n.room_id
       WHERE n.created_at > now()-interval '35 seconds'
         AND NOT EXISTS (SELECT 1 FROM room_bans b WHERE b.room_id=r.id AND b.uid=$1)
       ORDER BY n.created_at DESC,n.id DESC LIMIT 15`, [uid]);
    return rows.reverse().map((row) => ({
      id: String(row.id), roomId: row.room_id, roomTitle: row.title, kind: row.kind,
      roomStatus: row.status, privateRoom: row.is_private, entryLocked: row.entry_locked,
      uid: row.actor_uid, recipientUid: row.recipient_uid, giftName: row.gift_name,
      amount: row.amount, assetUrl: this.url(row.asset_path, row.created_at), createdAt: row.created_at,
    }));
  }

  async settings() {
    const [rules, gifts] = await Promise.all([
      this.pool.query(
        `SELECT r.*,g.name_ar AS gift_name FROM room_notice_rules r
         LEFT JOIN gifts g ON g.id=r.gift_id ORDER BY r.priority,r.id`),
      this.pool.query(
        'SELECT id,name_ar,active FROM gifts ORDER BY sort_order,id'),
    ]);
    const legacyWin = rules.rows.find((rule) => rule.legacy_key === 'win');
    const legacyGifts = new Map(rules.rows.filter((rule) => rule.legacy_key?.startsWith('gift:'))
      .filter((rule) => rule.active).map((rule) => [rule.gift_id, rule.asset_path]));
    return {
      win: {active: legacyWin?.active ?? false, minWin: legacyWin?.min_win ?? 10000, assetPath: legacyWin?.asset_path ?? null},
      gifts: gifts.rows.map((row) => ({
        id: row.id, nameAr: row.name_ar, giftActive: row.active, assetPath: legacyGifts.get(row.id) ?? null,
      })),
      rules: rules.rows.map((row) => ({
        id: String(row.id), name: row.name, kind: row.kind, giftId: row.gift_id, giftName: row.gift_name,
        minWin: row.min_win, assetPath: row.asset_path, active: row.active, priority: row.priority,
      })),
    };
  }

  async saveRule(ruleId: string | null, body: Record<string, unknown>, creationKey?: string) {
    if (ruleId != null && !/^[1-9][0-9]{0,17}$/.test(ruleId)) throw badRequest('invalid_id');
    const name = typeof body.name === 'string' ? body.name.trim() : '';
    const { kind, active, priority } = body;
    if (!name || name.length > 80 || (kind !== 'gift' && kind !== 'win') ||
        typeof active !== 'boolean' || typeof priority !== 'number' ||
        !Number.isInteger(priority) || Math.abs(priority) > 1000) {
      throw badRequest('invalid_notice_rule');
    }
    const path = asset(body.assetPath);
    let giftId: string | null = null;
    let minWin: number | null = null;
    if (kind === 'gift') {
      if (typeof body.giftId !== 'string' || !id.test(body.giftId) ||
          !(await this.pool.query('SELECT 1 FROM gifts WHERE id=$1', [body.giftId])).rowCount) {
        throw notFound('gift_not_found');
      }
      giftId = body.giftId;
    } else {
      if (!validWin(body.minWin)) throw badRequest('invalid_notice_win');
      minWin = body.minWin;
    }
    const values = [name,kind,giftId,minWin,path,active,priority];
    const result = ruleId == null
      ? await this.pool.query(
          `INSERT INTO room_notice_rules(name,kind,gift_id,min_win,asset_path,active,priority,creation_key)
           VALUES ($1,$2,$3,$4,$5,$6,$7,$8)
           ON CONFLICT(creation_key) DO UPDATE SET creation_key=EXCLUDED.creation_key RETURNING id`,
           [...values, creationKey])
      : await this.pool.query(
          `UPDATE room_notice_rules SET name=$1,kind=$2,gift_id=$3,min_win=$4,asset_path=$5,active=$6,priority=$7,
             legacy_key=CASE WHEN kind=$2 AND gift_id IS NOT DISTINCT FROM $3 THEN legacy_key END
           WHERE id=$8 RETURNING id`, [...values, ruleId]);
    if (!result.rowCount) throw notFound('notice_rule_not_found');
    return {id: String(result.rows[0].id)};
  }

  // Legacy admin clients operate on their original single win rule and per-gift rules.
  async saveWin(body: Record<string, unknown>) {
    const { active, minWin, assetPath } = body;
    if (typeof active !== 'boolean' || !validWin(minWin)) throw badRequest('invalid_notice_win');
    if (!active && (assetPath == null || assetPath === '')) {
      await this.pool.query("UPDATE room_notice_rules SET active=false,min_win=$1 WHERE legacy_key='win'", [minWin]);
      return;
    }
    await this.pool.query(
      `INSERT INTO room_notice_rules(name,kind,min_win,asset_path,active,legacy_key)
       VALUES ('إشعار ربح الكوينزات','win',$1,$2,$3,'win')
       ON CONFLICT(legacy_key) DO UPDATE SET min_win=EXCLUDED.min_win,asset_path=EXCLUDED.asset_path,active=EXCLUDED.active`,
      [minWin, asset(assetPath), active]);
  }

  async saveGift(giftId: string, assetPath: unknown) {
    if (!id.test(giftId)) throw badRequest('invalid_id');
    if (assetPath === null) {
      await this.pool.query('UPDATE room_notice_rules SET active=false WHERE legacy_key=$1', ['gift:' + giftId]);
      return;
    }
    const result = await this.pool.query(
      `INSERT INTO room_notice_rules(name,kind,gift_id,asset_path,active,legacy_key)
       SELECT LEFT(name_ar,80),'gift',id,$2,true,$3 FROM gifts WHERE id=$1
       ON CONFLICT(legacy_key) DO UPDATE SET asset_path=EXCLUDED.asset_path,active=true`,
      [giftId, asset(assetPath), 'gift:' + giftId]);
    if (!result.rowCount) throw notFound('gift_not_found');
  }

  async upload(bytes: unknown) {
    if (!this.storage) throw new HttpError(503, 'storage_not_configured');
    if (!Buffer.isBuffer(bytes) || bytes.length < 16 || bytes.length > 4_000_000) {
      throw badRequest('invalid_notice_asset');
    }
    try {
      // The app's SVGA 2.x player expects a ZLIB-compressed MovieEntity.
      const data = inflateSync(bytes, {maxOutputLength: 32 * 1024 * 1024});
      if (data.length < 8 || ![0x0a, 0x12].includes(data[0]!)) throw new Error('MovieEntity');
    } catch {
      throw badRequest('invalid_notice_asset');
    }
    const path = 'room-notices/' + randomUUID() + '.svga';
    const key = this.storage.pathForWrite?.(path) ?? path;
    await this.storage.put(key, bytes, 'application/octet-stream');
    return { assetPath: this.storage.publicUrl(key) };
  }
}
