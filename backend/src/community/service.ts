import { randomBytes } from 'node:crypto';
import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound } from '../errors.js';
import type { EconomyService } from '../economy/service.js';

export interface FamilySummary { id: string; name: string; emblem: string; description: string; ownerUid: string; members: number }
export interface FamilyMember { uid: string; role: 'owner' | 'admin' | 'member'; joinedAt: string }

/** العائلات (عضوية واحدة لكل مستخدم) ومركز الدعوات (المكافآت عبر دفتر الأستاذ). */
export class CommunityService {
  constructor(private readonly pool: pg.Pool, private readonly economy: EconomyService) {}

  private async setting(key: string, def: number): Promise<number> {
    const r = await this.pool.query('SELECT value FROM app_settings WHERE key = $1', [key]);
    return r.rows[0]?.value ?? def;
  }

  // ---------- العائلات ----------
  private row(x: Record<string, unknown>): FamilySummary {
    return { id: x.id as string, name: x.name as string, emblem: x.emblem as string, description: x.description as string, ownerUid: x.owner_uid as string, members: Number(x.members) };
  }

  async create(uid: string, name: unknown, emblem: unknown, description: unknown): Promise<FamilySummary> {
    const n = typeof name === 'string' ? name.trim() : '';
    if (n.length < 2 || n.length > 24) throw badRequest('invalid_name');
    const e = typeof emblem === 'string' && emblem.trim() ? Array.from(emblem.trim()).slice(0, 2).join('') : '★';
    const d = typeof description === 'string' ? description.trim().slice(0, 200) : '';
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      if ((await c.query('SELECT 1 FROM family_members WHERE uid = $1', [uid])).rowCount) throw conflict('already_in_family');
      let id: string;
      try {
        id = (await c.query('INSERT INTO families(name, emblem, description, owner_uid) VALUES ($1,$2,$3,$4) RETURNING id', [n, e, d, uid])).rows[0].id;
      } catch (err) {
        if ((err as { code?: string }).code === '23505') throw conflict('family_name_taken');
        throw err;
      }
      await c.query(`INSERT INTO family_members(uid, family_id, role) VALUES ($1,$2,'owner')`, [uid, id]);
      await c.query('COMMIT');
      return { id, name: n, emblem: e, description: d, ownerUid: uid, members: 1 };
    } catch (err) {
      await c.query('ROLLBACK');
      throw err;
    } finally {
      c.release();
    }
  }

  async list(q: string): Promise<FamilySummary[]> {
    const r = await this.pool.query(
      `SELECT f.*, (SELECT count(*) FROM family_members m WHERE m.family_id = f.id) AS members
         FROM families f WHERE $1 = '' OR f.name ILIKE '%' || $1 || '%'
        ORDER BY members DESC, f.created_at LIMIT 30`,
      [q.trim().slice(0, 24).replace(/[%_]/g, '')],
    );
    return r.rows.map((x) => this.row(x));
  }

  async mine(uid: string): Promise<(FamilySummary & { role: string }) | null> {
    const r = await this.pool.query(
      `SELECT f.*, m.role, (SELECT count(*) FROM family_members k WHERE k.family_id = f.id) AS members
         FROM family_members m JOIN families f ON f.id = m.family_id WHERE m.uid = $1`,
      [uid],
    );
    return r.rows[0] ? { ...this.row(r.rows[0]), role: r.rows[0].role as string } : null;
  }

  /** عائلة مستخدم (للعرض في ملفه العام). */
  async ofUser(uid: string): Promise<FamilySummary | null> {
    return this.mine(uid);
  }

  async get(id: string): Promise<{ family: FamilySummary; members: FamilyMember[] }> {
    const f = await this.pool.query(
      `SELECT f.*, (SELECT count(*) FROM family_members k WHERE k.family_id = f.id) AS members FROM families f WHERE f.id = $1`,
      [id],
    );
    if (!f.rows[0]) throw notFound('family_not_found');
    const m = await this.pool.query(
      `SELECT uid, role, joined_at FROM family_members WHERE family_id = $1
        ORDER BY CASE role WHEN 'owner' THEN 0 WHEN 'admin' THEN 1 ELSE 2 END, joined_at LIMIT 200`,
      [id],
    );
    return {
      family: this.row(f.rows[0]),
      members: m.rows.map((x) => ({ uid: x.uid as string, role: x.role as FamilyMember['role'], joinedAt: (x.joined_at as Date).toISOString() })),
    };
  }

  async join(uid: string, id: string): Promise<void> {
    const max = await this.setting('family_max_members', 100);
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      if (!(await c.query('SELECT 1 FROM families WHERE id = $1 FOR UPDATE', [id])).rowCount) throw notFound('family_not_found');
      if ((await c.query('SELECT 1 FROM family_members WHERE uid = $1', [uid])).rowCount) throw conflict('already_in_family');
      const n = (await c.query('SELECT count(*)::int AS n FROM family_members WHERE family_id = $1', [id])).rows[0].n;
      if (n >= max) throw conflict('family_full');
      await c.query(`INSERT INTO family_members(uid, family_id, role) VALUES ($1,$2,'member')`, [uid, id]);
      await c.query('COMMIT');
    } catch (err) {
      await c.query('ROLLBACK');
      throw err;
    } finally {
      c.release();
    }
  }

  async leave(uid: string): Promise<void> {
    const c = await this.pool.connect();
    try {
      await c.query('BEGIN');
      const me = (await c.query('SELECT family_id, role FROM family_members WHERE uid = $1 FOR UPDATE', [uid])).rows[0];
      if (!me) throw notFound('not_in_family');
      await c.query('DELETE FROM family_members WHERE uid = $1', [uid]);
      if (me.role === 'owner') {
        // تنتقل الملكية لأقدم مشرف ثم أقدم عضو؛ وتُحذف العائلة إن فرغت
        const next = (await c.query(
          `SELECT uid FROM family_members WHERE family_id = $1 ORDER BY CASE role WHEN 'admin' THEN 0 ELSE 1 END, joined_at LIMIT 1`, [me.family_id],
        )).rows[0];
        if (next) {
          await c.query(`UPDATE family_members SET role = 'owner' WHERE uid = $1`, [next.uid]);
          await c.query('UPDATE families SET owner_uid = $2 WHERE id = $1', [me.family_id, next.uid]);
        } else {
          await c.query('DELETE FROM families WHERE id = $1', [me.family_id]);
        }
      }
      await c.query('COMMIT');
    } catch (err) {
      await c.query('ROLLBACK');
      throw err;
    } finally {
      c.release();
    }
  }

  async kick(actor: string, target: string): Promise<void> {
    if (actor === target) throw badRequest('cannot_kick_self');
    const r = await this.pool.query(
      `SELECT a.family_id, a.role AS arole, t.role AS trole FROM family_members a JOIN family_members t ON t.family_id = a.family_id
        WHERE a.uid = $1 AND t.uid = $2`,
      [actor, target],
    );
    const x = r.rows[0];
    if (!x) throw notFound('member_not_found');
    if (x.arole === 'member' || x.trole === 'owner' || (x.arole === 'admin' && x.trole === 'admin')) throw forbidden('family_staff_only');
    await this.pool.query('DELETE FROM family_members WHERE uid = $1', [target]);
  }

  async setRole(actor: string, target: string, role: unknown): Promise<void> {
    if (role !== 'admin' && role !== 'member') throw badRequest('invalid_role');
    const r = await this.pool.query(
      `UPDATE family_members t SET role = $3 FROM family_members a
        WHERE a.uid = $1 AND a.role = 'owner' AND t.uid = $2 AND t.family_id = a.family_id AND t.role <> 'owner' RETURNING t.uid`,
      [actor, target, role],
    );
    if (!r.rowCount) throw forbidden('owner_only');
  }

  // ---------- الدعوات ----------
  async inviteInfo(uid: string): Promise<{ code: string; invited: number; earned: number; rewardInviter: number; rewardInvitee: number; redeemed: boolean }> {
    let code = (await this.pool.query('SELECT code FROM invite_codes WHERE uid = $1', [uid])).rows[0]?.code as string | undefined;
    for (let i = 0; !code && i < 5; i++) {
      const cand = randomBytes(5).toString('base64url').replace(/[^A-Za-z0-9]/g, 'x').slice(0, 7).toUpperCase();
      const ins = await this.pool.query('INSERT INTO invite_codes(uid, code) VALUES ($1,$2) ON CONFLICT DO NOTHING RETURNING code', [uid, cand]);
      code = (ins.rows[0]?.code as string | undefined) ?? (await this.pool.query('SELECT code FROM invite_codes WHERE uid = $1', [uid])).rows[0]?.code;
    }
    if (!code) throw conflict('try_again');
    const rewardInviter = await this.setting('invite_reward_inviter', 500);
    const invited = (await this.pool.query('SELECT count(*)::int AS n FROM invites WHERE inviter_uid = $1', [uid])).rows[0].n as number;
    const redeemed = !!(await this.pool.query('SELECT 1 FROM invites WHERE invitee_uid = $1', [uid])).rowCount;
    return { code, invited, earned: invited * rewardInviter, rewardInviter, rewardInvitee: await this.setting('invite_reward_invitee', 200), redeemed };
  }

  async redeem(uid: string, codeIn: unknown): Promise<{ reward: number }> {
    const code = typeof codeIn === 'string' ? codeIn.trim().toUpperCase() : '';
    if (!/^[A-Z0-9]{5,10}$/.test(code)) throw badRequest('invalid_code');
    const owner = (await this.pool.query('SELECT uid FROM invite_codes WHERE code = $1', [code])).rows[0]?.uid as string | undefined;
    if (!owner) throw notFound('code_not_found');
    if (owner === uid) throw badRequest('cannot_invite_self');
    const cap = (await this.pool.query('SELECT count(*)::int AS n FROM invites WHERE inviter_uid = $1', [owner])).rows[0].n as number;
    if (cap >= 500) throw conflict('inviter_limit');
    const ins = await this.pool.query('INSERT INTO invites(invitee_uid, inviter_uid) VALUES ($1,$2) ON CONFLICT DO NOTHING RETURNING invitee_uid', [uid, owner]);
    if (!ins.rowCount) throw conflict('already_redeemed');
    const [rIn, rInvitee] = [await this.setting('invite_reward_inviter', 500), await this.setting('invite_reward_invitee', 200)];
    await this.economy.grant('system', owner, rIn, 'مكافأة دعوة صديق', `invite_out_${uid.slice(0, 40)}`);
    await this.economy.grant('system', uid, rInvitee, 'مكافأة الانضمام بدعوة', `invite_in_${uid.slice(0, 40)}`);
    return { reward: rInvitee };
  }

  // ---------- طلبات الصداقة (متابعون لم تتابعهم بعد) ----------
  async friendRequests(uid: string): Promise<string[]> {
    const r = await this.pool.query(
      `SELECT f.follower_uid FROM follows f
        WHERE f.followee_uid = $1
          AND NOT EXISTS (SELECT 1 FROM follows b WHERE b.follower_uid = $1 AND b.followee_uid = f.follower_uid)
        ORDER BY f.created_at DESC LIMIT 50`,
      [uid],
    );
    return r.rows.map((x) => x.follower_uid as string);
  }
}
