import { registerAppearance } from './appearance.js';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import type { AppDeps } from './create-app.js';
import type { RoomService } from './rooms/service.js';
import type { TrackService } from './tracks/service.js';
import type { EconomyService } from './economy/service.js';
import type { TokenVerifier } from './auth.js';
import { badRequest, conflict, forbidden } from './errors.js';
import { ENGINES } from './games/registry.js';

const moderation = ['rooms', 'pk', 'reports', 'sanctions', 'words'];
const finance = ['ledger', 'packages', 'purchases', 'requests', 'giftsLog', 'revenue','monthly'];
const management = [
  ...moderation,
  'users',
  'games',
  'rounds',
  'tickets',
  'agencies',
  'contracts',
  'banners',
  'notices',
  'giftSections',
  'storeSections',
  'gifts',
  'frames',
  'themes',
  'tracks',
  'vip',
  'settings',
  'events',
  'analytics',
  'hosts','online',
];
const access = {
  owner: [
    ...management,
    ...finance,
    'appearance',
    'audit',
    'deletions',
    'activity',
    'popular',
    'usage',
    'sessions',
    'alerts',
  ],
  manager: [...management, 'deletions', 'activity', 'popular', 'usage'],
  moderator: moderation,
  support: ['tickets', 'reports'],
  accountant: finance,
};
export type Role = keyof typeof access;
export function parseRoles(raw: string | undefined): Record<string, Role> {
  const map = JSON.parse(raw ?? '{}');
  if (
    !map ||
    typeof map !== 'object' ||
    Array.isArray(map) ||
    Object.entries(map).some(
      ([id, r]) => !/^\w[\w-]{0,127}$/.test(id) || typeof r !== 'string' || !Object.hasOwn(access, r),
    )
  )
    throw Error('Invalid CONSOLE_ROLES');
  return map;
}
function roleOf(uid: string, deps: AppDeps): Role | undefined {
  const roles = deps.consoleRoles!;
  if (Object.hasOwn(roles, uid)) return Object.hasOwn(access, roles[uid]) ? roles[uid] : undefined;
  return deps.adminUids?.includes(uid) ? 'manager' : undefined;
}
const legacy: Record<string, string> = {
  'room-reports': 'reports',
  catalog: 'gifts',
  'gift-sections': 'giftSections',
  'store-sections': 'storeSections',
  'room-notices': 'notices',
  banners: 'banners',
  gifts: 'gifts',
  frames: 'frames',
  themes: 'themes',
  tracks: 'tracks',
  vip: 'vip',
  settings: 'settings',
  appearance: 'appearance',
  packages: 'packages',
  events: 'events',
};
function sectionsFor(role: Role, uid: string, deps: AppDeps) {
  const sections = access[role];
  if (!deps.bannerAdminUid || uid === deps.bannerAdminUid) return sections;
  return sections.filter((key) => key !== 'banners' && key !== 'notices');
}

export async function enforceConsole(
  req: FastifyRequest,
  identity: Awaited<ReturnType<TokenVerifier['verify']>>,
  deps: AppDeps,
) {
  const route = req.routeOptions.url ?? '';
  const pool = deps.pool;
  const uid = identity.uid;
  const role = (req.staffRole = roleOf(uid, deps));
  const admin = route.startsWith('/v1/admin/');
  if (admin) {
    const resource = route.split('/')[3];
    const section = resource === 'console' ? (req.params as { section?: string }).section
      : resource === 'grants' && deps.allowStagingTestCoins && role === 'owner' ? 'ledger'
      : legacy[resource];
    const allowed =
      role && identity.signInProvider === 'google.com' &&
      (route === '/v1/admin/session' || (typeof section === 'string' && sectionsFor(role, uid, deps).includes(section)));
    const target = req.params as { id?: string; level?: string; key?: string };
    await pool.query('INSERT INTO console_audit(actor,role,action,target,status) VALUES ($1,$2,$3,$4,$5)', [
      uid,
      role,
      req.method + ' ' + route + ' ' + (section ?? ''),
      target.id ?? target.key ?? target.level,
      allowed ? null : 403,
    ]);
    if (!allowed) {
      req.log.warn({ route, section, role }, 'Staff access denied');
      throw forbidden('staff_access_denied');
    }
    if (identity.signedAt != null) {
      const session = await pool.query(
        `INSERT INTO console_sessions(uid,signed_at) VALUES($1,$2)
        ON CONFLICT(uid,signed_at) DO UPDATE SET last_seen=now() WHERE console_sessions.revoked_at IS NULL
        RETURNING uid`,
        [uid, identity.signedAt],
      );
      if (!session.rowCount) throw forbidden('session_revoked');
    }
  }
  const policy = await pool.query(
    'SELECT kind FROM console_sanctions WHERE uid=$1 AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at>now())',
    [uid],
  );
  const flags = policy.rows.map((r) => r.kind);
  if (flags.includes('ban') && !['/v1/support', '/v1/me/deletion-request'].includes(route))
    throw forbidden('account_banned');
  if (flags.includes('mute') && req.method === 'POST' && /\/messages$|\/dm\/|\/moments/.test(route))
    throw forbidden('account_muted');
  if (req.method === 'POST' && /\/messages$|\/dm\/:uid$|\/moments$/.test(route)) {
    const text = (req.body as { body?: unknown })?.body;
    if (
      typeof text === 'string' &&
      (
        await pool.query('SELECT 1 FROM console_words WHERE strpos(lower($1),word)>0 LIMIT 1', [
          text.normalize('NFKC'),
        ])
      ).rowCount
    )
      throw forbidden('blocked_word');
  }
  if (route === '/v1/me') {
    await pool.query('INSERT INTO console_daily(uid) VALUES($1) ON CONFLICT DO NOTHING', [uid]);
    await pool.query(
      `INSERT INTO console_accounts(uid,display_name,email,phone) VALUES($1,$2,$3,$4)
      ON CONFLICT(uid) DO UPDATE SET last_seen=now(),display_name=excluded.display_name,email=excluded.email,phone=excluded.phone`,
      [uid, identity.name, identity.email, identity.phone],
    );
  }
  if (
    req.method === 'POST' &&
    ['/v1/games', '/v1/rooms/:id/games', '/v1/games/challenge', '/v1/games/quick', '/v1/cat/bet'].includes(
      route,
    )
  ) {
    const kind = route.endsWith('/bet') ? 'cat' : (req.body as { kind?: unknown })?.kind;
    if (
      typeof kind === 'string' &&
      (await pool.query('SELECT 1 FROM console_games WHERE kind=$1 AND NOT enabled', [kind])).rowCount
    )
      throw forbidden('game_disabled');
  }
}
const reports: Record<string, string> = {
  online:`SELECT count(DISTINCT p.uid) AS online,count(DISTINCT p.room_id) AS occupied_rooms FROM room_presence p
    JOIN rooms r ON r.id=p.room_id WHERE r.status='open' AND p.last_seen>now()-interval '45 seconds'`,
  hosts:`SELECT a.name,c.host,c.starts,c.ends,c.target_hours,c.commission_pct,
      round(coalesce(sum(h.seconds),0)/3600,2) AS seated_hours
    FROM agency_contracts c JOIN agencies a ON a.id=c.agency LEFT JOIN host_attendance h ON h.uid=c.host AND h.day BETWEEN c.starts AND c.ends
    GROUP BY c.id,a.name ORDER BY c.starts DESC`,
  monthly:`SELECT date_trunc('month',t.created_at) AS month,a.currency,
      sum(CASE WHEN e.direction='credit' THEN e.amount ELSE -e.amount END) AS net
    FROM ledger_transactions t JOIN ledger_entries e ON e.transaction_id=t.id JOIN ledger_accounts a ON e.account_id=a.id
    WHERE a.kind='revenue' GROUP BY 1,2 ORDER BY month DESC`,
  sessions:
    'SELECT uid,signed_at,to_timestamp(signed_at) AS signed_in,last_seen,revoked_at FROM console_sessions ORDER BY last_seen DESC',
  alerts: `SELECT actor,count(*) AS refusals,max(created_at) AS latest FROM console_audit
 WHERE status=403 AND created_at>now()-interval '24 hours' AND action LIKE '%/admin/session%' AND target IS NULL
 GROUP BY actor ORDER BY refusals DESC`,
  words: 'SELECT word,created_by,created_at FROM console_words ORDER BY created_at DESC',
  deletions: 'SELECT * FROM account_deletion_requests ORDER BY requested_at DESC',
  activity: `SELECT d.day,count(*) AS visitors,count(*) FILTER(WHERE a.first_seen::date=d.day) AS first_visits,
 count(*) FILTER(WHERE a.first_seen::date=d.day AND n.uid IS NOT NULL) AS returned_next_day
 FROM console_daily d JOIN console_accounts a USING(uid) LEFT JOIN console_daily n ON n.uid=d.uid AND n.day=d.day+1
 GROUP BY d.day ORDER BY d.day DESC`,
  usage:
    "SELECT kind,count(*) AS rounds,count(*) FILTER(WHERE status='finished') AS finished FROM games GROUP BY kind ORDER BY rounds DESC",
  popular:
    'SELECT r.title,r.id,count(g.id) AS sends, sum(g.price_coins) AS coins FROM rooms r JOIN room_gifts g ON r.id=g.room_id GROUP BY r.id ORDER BY sends DESC',
  revenue: `SELECT date_trunc('month',t.created_at) AS month,date_trunc('day',t.created_at) AS day,a.currency,
 sum(CASE WHEN e.direction='credit' THEN e.amount ELSE -e.amount END) AS net
 FROM ledger_transactions t JOIN ledger_entries e ON e.transaction_id=t.id JOIN ledger_accounts a ON e.account_id=a.id
 WHERE a.kind='revenue' GROUP BY 1,2,3 ORDER BY day DESC`,
  users: `SELECT p.public_id,p.owner_uid AS uid,u.display_name,u.email,u.phone,u.first_seen,u.last_seen,v.level AS vip,v.expires_at AS vip_until,
 (SELECT coalesce(sum(CASE WHEN e.direction='credit' THEN e.amount ELSE -e.amount END),0) FROM ledger_accounts a JOIN ledger_entries e ON a.id=e.account_id WHERE a.code='wallet:'||p.owner_uid) coins,
 (SELECT max(level) FROM level_thresholds WHERE kind='wealth' AND min_points<=(SELECT coalesce(sum(price_coins),0) FROM room_gifts WHERE sender_uid=p.owner_uid)) wealth
 FROM public_ids p LEFT JOIN console_accounts u ON u.uid=p.owner_uid LEFT JOIN user_vip v ON v.uid=p.owner_uid AND v.expires_at>now() WHERE p.kind='user' ORDER BY last_seen DESC NULLS LAST,p.owner_uid`,
  rooms: `SELECT r.id,r.title,r.owner_uid,r.featured_rank,count(p.uid)::int AS online,
 (SELECT string_agg(uid,', ') FROM room_roles WHERE room_id=r.id AND role='moderator') moderators
 FROM rooms r LEFT JOIN room_presence p ON p.room_id=r.id AND p.last_seen>now()-interval '45 seconds' WHERE r.status='open' GROUP BY r.id ORDER BY online DESC`,
  pk: 'SELECT id,room_a,room_b,status,started_at,ends_at FROM room_pk ORDER BY created_at DESC',
  sanctions: 'SELECT * FROM console_sanctions ORDER BY id DESC',
  ledger: `SELECT t.id,t.created_at,t.type,a.currency,sum(e.amount) AS credits FROM ledger_transactions t JOIN ledger_entries e ON t.id=e.transaction_id JOIN ledger_accounts a ON e.account_id=a.id WHERE e.direction='credit' GROUP BY t.id,a.currency ORDER BY t.id DESC`,
  packages: 'SELECT * FROM recharge_packages ORDER BY sort_order',
  purchases:
    'SELECT uid,product_id,coins,created_at,count(*) OVER(PARTITION BY order_id)>1 AND order_id IS NOT NULL AS duplicate_order FROM play_purchases ORDER BY created_at DESC',
  giftsLog:
    'SELECT gift_id,sender_uid,recipient_uid,price_coins,created_at FROM room_gifts ORDER BY created_at DESC',
  rounds: 'SELECT id,kind,status,host_uid,winner_uid,created_at FROM games ORDER BY created_at DESC',
  audit: 'SELECT * FROM console_audit ORDER BY id DESC',
  requests: 'SELECT * FROM console_grants ORDER BY created_at DESC',
  agencies: 'SELECT * FROM agencies ORDER BY name',
  contracts: 'SELECT * FROM agency_contracts ORDER BY starts DESC',
  tickets: 'SELECT * FROM support_tickets ORDER BY id DESC',
  banners: 'SELECT id,title,subtitle,active,sort_order FROM banners ORDER BY sort_order',
  analytics: `SELECT gift_id,count(*) AS sends,sum(price_coins) AS coins FROM room_gifts WHERE created_at>now()-interval '30 days' GROUP BY gift_id ORDER BY sends DESC`,
};
function str(v: unknown, max = 200) {
  if (typeof v !== 'string' || !v.trim() || v.trim().length > max) throw badRequest('invalid_field');
  return v.trim();
}
function uid(v: unknown) {
  if (typeof v !== 'string' || !/^[\w-]{1,128}$/.test(v)) throw badRequest('invalid_uid');
  return v;
}
function num(v: unknown, min: number, max: number) {
  if (typeof v !== 'number' || !Number.isInteger(v) || v < min || v > max) throw badRequest('invalid_number');
  return v;
}
type Params = { section: string; id: string };
export function registerConsole(
  api: FastifyInstance,
  deps: AppDeps,
  rooms: RoomService,
  tracks: TrackService,
  economy: EconomyService,
) {
  const db = deps.pool;
  registerAppearance(api, deps);
  api.addHook('onResponse', async (req, res) => {
    if (req.staffRole && req.routeOptions.url?.startsWith('/v1/admin/'))
      await db.query('INSERT INTO console_audit(actor,role,action,target,status) VALUES($1,$2,$3,$4,$5)', [
        req.uid,
        req.staffRole,
        req.method + ' ' + req.routeOptions.url,
        JSON.stringify(req.params),
        res.statusCode,
      ]);
  });
  api.get('/admin/session', async (req) => ({ role: req.staffRole, sections: sectionsFor(req.staffRole!, req.uid, deps) }));
  api.post('/me/deletion-request', async (req) => {
    const result = await db.query(
      'INSERT INTO account_deletion_requests(uid) VALUES($1) ON CONFLICT DO NOTHING RETURNING requested_at',
      [req.uid],
    );
    if (!result.rowCount) throw conflict('already_requested');
    return result.rows[0];
  });
  api.get('/me/deletion-request', async (req) => ({
    request:
      (
        await db.query('SELECT requested_at,decision,reason FROM account_deletion_requests WHERE uid=$1', [
          req.uid,
        ])
      ).rows[0] ?? null,
  }));
  api.post<{ Body: Record<string, unknown> }>('/support', async (req) => {
    const result = await db.query(
      'INSERT INTO support_tickets(uid,subject,details) VALUES($1,$2,$3) RETURNING id',
      [req.uid, str(req.body?.subject, 100), str(req.body?.details, 1500)],
    );
    return result.rows[0];
  });
  api.get('/support', async (req) => ({
    tickets: (
      await db.query(
        'SELECT id,subject,resolution,created_at FROM support_tickets WHERE uid=$1 ORDER BY id DESC LIMIT 100',
        [req.uid],
      )
    ).rows,
  }));
  api.get<{ Params: Params; Querystring: { q?: string; offset?: string } }>(
    '/admin/console/:section',
    async (req) => {
      const k = req.params.section;
      if (k === 'games') {
        const result = await db.query('SELECT kind,enabled FROM console_games');
        return {
          rows: Object.keys(ENGINES).map((kind) => ({
            kind,
            enabled: result.rows.find((r) => r.kind === kind)?.enabled ?? true,
          })),
        };
      }
      if (!Object.hasOwn(reports, k)) throw badRequest('unknown_section');
      const offset = num(Number(req.query.offset ?? 0), 0, 1000000);
      const search = String(req.query.q ?? '')
        .trim()
        .slice(0, 128);
      const result = await db.query(
        `SELECT * FROM (${reports[k]}) t WHERE $1='' OR strpos(lower(row_to_json(t)::text),lower($1))>0 LIMIT 101 OFFSET $2`,
        [search, offset],
      );
      return { rows: result.rows.slice(0, 100), more: result.rows.length > 100 };
    },
  );
  api.put<{ Params: Params; Body: Record<string, unknown> }>('/admin/console/:section/:id', async (req) => {
    const { section: k, id } = req.params;
    const b = req.body;
    if (!b || typeof b !== 'object') throw badRequest('invalid_field');
    const actor = req.uid;
    if (k === 'users' && (b.action === 'grantVip' || b.action === 'revokeVip')) {
      if (req.staffRole !== 'owner') throw forbidden();
      const current = num(b.current, 100000, 999999);
      const reason = str(b.reason);
      const grant = b.action === 'grantVip';
      const level = grant ? num(b.level, 1, 12) : null;
      const days = grant ? num(b.durationDays, 1, 365) : null;
      const c = await db.connect();
      try {
        await c.query('BEGIN');
        const found = await c.query(
          "SELECT 1 FROM public_ids WHERE kind='user' AND owner_uid=$1 AND public_id=$2 FOR UPDATE", [id, current]);
        if (!found.rowCount) throw conflict('stale_public_id');
        await c.query('SELECT pg_advisory_xact_lock(hashtextextended($1,0))', [id]);
        const previous = (await c.query(
          'SELECT level,expires_at FROM user_vip WHERE uid=$1 AND expires_at>now() FOR UPDATE', [id])).rows[0];
        const before = previous ? { level: previous.level, expiresAt: previous.expires_at.toISOString() } : null;
        if ((before?.level ?? null) !== b.expectedLevel || (before?.expiresAt ?? null) !== b.expectedUntil || (!grant && !before))
          throw conflict('stale_vip');
        let membership = null;
        if (grant) {
          const result = await c.query(
            `INSERT INTO user_vip(uid,level,expires_at,gifted_by)
             VALUES ($1,$2,COALESCE($3::timestamptz,now())+make_interval(days=>$4),$5)
             ON CONFLICT(uid) DO UPDATE SET level=EXCLUDED.level, expires_at=EXCLUDED.expires_at,
               gifted_by=EXCLUDED.gifted_by,ledger_tx_id=NULL,
               entry_mode=CASE WHEN $3 IS NOT NULL THEN user_vip.entry_mode END,
               name_color=CASE WHEN $3 IS NOT NULL THEN user_vip.name_color END
             RETURNING expires_at`, [id, level, before?.level === level ? previous.expires_at : null, days, actor]);
          membership = { level, expiresAt: result.rows[0].expires_at.toISOString() };
        } else {
          await c.query('UPDATE user_vip SET expires_at=now(),entry_mode=NULL,name_color=NULL WHERE uid=$1', [id]);
        }
        await c.query(
          "INSERT INTO console_audit(actor,role,action,target,status) VALUES($1,'owner',$2,$3,200)",
          [actor, b.action, JSON.stringify({ recipient: id, publicId: current, before, membership, days, reason })]);
        await c.query('COMMIT');
        return { membership };
      } catch (err) {
        await c.query('ROLLBACK');
        throw err;
      } finally {
        c.release();
      }
    }
    if (k === 'users' && b.action === 'ownerCredit') {
      if (req.staffRole !== 'owner') throw forbidden();
      const current = num(b.current, 100000, 999999);
      const amount = num(b.amount, 1, 1000000);
      const reason = str(b.reason);
      const requestId = str(b.requestId, 36);
      if (!/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(requestId)) throw badRequest('invalid_key');
      const c = await db.connect();
      try {
        await c.query('BEGIN');
        const user = await c.query(
          "SELECT 1 FROM public_ids WHERE kind='user' AND owner_uid=$1 AND public_id=$2 FOR UPDATE",
          [id, current],
        );
        if (!user.rowCount) throw conflict('stale_public_id');
        const result = await economy.grant(actor, id, amount, reason, 'owner_' + requestId, c);
        if (result.replayed) throw conflict('duplicate_grant');
        await c.query(
          "INSERT INTO console_audit(actor,role,action,target,status) VALUES($1,'owner','ownerCredit',$2,200)",
          [actor, JSON.stringify({ recipient: id, publicId: current, amount, reason, requestId })],
        );
        await c.query('COMMIT');
        return result;
      } catch (err) {
        await c.query('ROLLBACK');
        if ((err as { code?: string }).code === '23505') throw conflict('duplicate_grant');
        throw err;
      } finally {
        c.release();
      }
    }
    if (k === 'users' && b.action === 'assignPublicId') {
      if (req.staffRole !== 'owner') throw forbidden();
      const current = num(b.current, 100000, 999999);
      const next = num(b.publicId, 100000, 999999);
      if (current === next) throw badRequest('unchanged_id');
      try {
        // Compare-and-set and audit in one statement. The shared primary key protects room IDs too.
        const result = await db.query(
          `WITH changed AS (
             UPDATE public_ids SET public_id=$3 WHERE owner_uid=$1 AND kind='user' AND public_id=$2
             RETURNING owner_uid
           )
           INSERT INTO console_audit(actor,role,action,target,status)
           SELECT $4,'owner','assignPublicId',json_build_object('uid',owner_uid,'old',$2::integer,'new',$3::integer)::text,200
           FROM changed`, [uid(id), current, next, actor]);
        if (!result.rowCount) throw conflict('stale_public_id');
      } catch (error) {
        if ((error as { code?: string }).code === '23505') throw conflict('public_id_taken');
        throw error;
      }
      return { ok: true, publicId: next };
    }
    if (k === 'sessions' && b.action === 'revoke') {
      const result = await db.query(
        'UPDATE console_sessions SET revoked_at=now() WHERE uid=$1 AND signed_at=$2 AND revoked_at IS NULL',
        [uid(id), num(b.signedAt, 1, 9999999999)],
      );
      if (!result.rowCount) throw conflict('session_not_found');
      return { ok: true };
    }
    if (k === 'words') {
      const word = str(b.word, 60).normalize('NFKC');
      if (b.action === 'add')
        await db.query(
          'INSERT INTO console_words(word,created_by) VALUES(lower($1),$2) ON CONFLICT DO NOTHING',
          [word, actor],
        );
      else if (b.action === 'remove')
        await db.query('DELETE FROM console_words WHERE word=lower($1)', [word]);
      else throw badRequest('invalid_action');
      return { ok: true };
    }
    if (k === 'deletions') {
      if (b.action !== 'reviewed' && b.action !== 'rejected') throw badRequest('invalid_action');
      if (
        !(
          await db.query(
            'UPDATE account_deletion_requests SET reviewer=$2,decision=$3,reason=$4,decided_at=now() WHERE uid=$1 AND decision IS NULL',
            [uid(id), actor, b.action, str(b.reason)],
          )
        ).rowCount
      )
        throw conflict('already_decided');
      return { ok: true };
    }
    if (k === 'requests') {
      if (!/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i.test(id)) throw badRequest('invalid_field');
      if (req.staffRole === 'accountant' && b.action === 'request') {
        if (roleOf(uid(b.recipient), deps) || actor === b.recipient) throw forbidden();
        if (str(b.reason).length < 3) throw badRequest('invalid_reason');
        const r = await db.query(
          `INSERT INTO console_grants(id,requester,recipient,amount,reason)
         SELECT $1,$2,$3,$4,$5 WHERE EXISTS(SELECT 1 FROM console_accounts WHERE uid=$3) ON CONFLICT DO NOTHING`,
          [id, actor, b.recipient, num(b.amount, 1, 1000000), str(b.reason)],
        );
        if (!r.rowCount) throw conflict('unknown_account_or_duplicate');
        return { ok: true };
      }
      if (
        req.staffRole !== 'owner' ||
        !['approved', 'rejected'].includes(String(b.action)) ||
        typeof b.action !== 'string'
      )
        throw forbidden();
      const c = await db.connect();
      try {
        await c.query('BEGIN');
        const r = (
          await c.query("SELECT * FROM console_grants WHERE id=$1 AND status='pending' FOR UPDATE", [id])
        ).rows[0];
        if (!r) throw conflict('already_decided');
        if (
          r.requester === actor ||
          r.recipient === actor ||
          roleOf(r.requester, deps) !== 'accountant' ||
          roleOf(r.recipient, deps)
        )
          throw forbidden();
        if (b.action === 'approved') {
          const result = await economy.grant(actor, r.recipient, r.amount, r.reason, 'console_' + id, c);
          if (result.replayed) throw conflict('duplicate_grant');
        }
        await c.query('UPDATE console_grants SET status=$2,reviewer=$3,reviewed_at=now() WHERE id=$1', [
          id,
          b.action,
          actor,
        ]);
        await c.query('COMMIT');
        return { ok: true };
      } catch (err) {
        await c.query('ROLLBACK');
        throw err;
      } finally {
        c.release();
      }
    }
    if (k === 'games' && Object.hasOwn(ENGINES, id) && typeof b.enabled === 'boolean')
      await db.query(
        'INSERT INTO console_games VALUES($1,$2) ON CONFLICT(kind) DO UPDATE SET enabled=excluded.enabled',
        [id, b.enabled],
      );
    else if (k === 'rooms' && (b.action === 'promote' || b.action === 'demote')) {
      if (req.staffRole === 'moderator') throw forbidden();
      const room = (await db.query("SELECT owner_uid FROM rooms WHERE id=$1 AND status='open'", [id]))
        .rows[0];
      if (!room) throw conflict('room_closed');
      await rooms.setModerator(room.owner_uid, id, uid(b.uid), b.action === 'promote');
    } else if (k === 'rooms' && b.action === 'close') {
      const row = (await db.query("SELECT owner_uid FROM rooms WHERE id=$1 AND status='open'", [id])).rows[0];
      if (!row) throw conflict('room_closed');
      const result = await rooms.closeRoom(row.owner_uid, id);
      await tracks.cleanupRoom(id);
      return result;
    } else if (k === 'rooms' && b.action === 'rank') {
      if (
        !(
          await db.query("UPDATE rooms SET featured_rank=$2 WHERE id=$1 AND status='open'", [
            id,
            num(b.rank, 0, 10000),
          ])
        ).rowCount
      )
        throw conflict('room_closed');
    } else if (k === 'sanctions' && b.action === 'revoke') {
      if (
        !(
          await db.query(
            'UPDATE console_sanctions SET revoked_by=$2,revoked_at=now() WHERE id=$1 AND revoked_at IS NULL',
            [id, actor],
          )
        ).rowCount
      )
        throw conflict('already_revoked');
    } else if (k === 'sanctions' && (b.action === 'mute' || b.action === 'ban')) {
      if (roleOf(uid(id), deps)) throw forbidden();
      await db.query(
        "INSERT INTO console_sanctions(uid,actor,kind,reason,expires_at) VALUES($1,$2,$3,$4,now()+nullif($5::int,0)*interval '1 hour')",
        [id, actor, b.action, str(b.reason), num(b.hours, 0, 87600)],
      );
    } else if (k === 'agencies' && id === 'new')
      await db.query('INSERT INTO agencies(name,manager) VALUES($1,$2)', [str(b.name, 80), uid(b.manager)]);
    else if (k === 'contracts' && id === 'new') {
      if (
        typeof b.pct !== 'number' ||
        b.pct < 0 ||
        b.pct > 100 ||
        Number(b.pct.toFixed(2)) !== b.pct ||
        str(b.ends) < str(b.starts)
      )
        throw badRequest('invalid_field');
      if (
        !/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(str(b.agency)) ||
        !(await db.query('SELECT 1 FROM agencies WHERE id=$1', [b.agency])).rowCount
      )
        throw badRequest('invalid_agency');
      await db.query(
        'INSERT INTO agency_contracts(agency,host,starts,ends,target_hours,commission_pct) VALUES($1,$2,$3,$4,$5,$6)',
        [str(b.agency), uid(b.host), b.starts, b.ends, num(b.hours, 1, 100000), b.pct],
      );
    } else if (k === 'tickets') {
      const sql =
        b.action === 'assign'
          ? 'UPDATE support_tickets SET assignee=$2 WHERE id=$1 AND resolved_at IS NULL AND assignee IS NULL'
          : 'UPDATE support_tickets SET resolution=$3,resolved_at=now() WHERE id=$1 AND assignee=$2 AND resolved_at IS NULL';
      if (
        !(await db.query(sql, b.action === 'assign' ? [id, actor] : [id, actor, str(b.resolution, 1000)]))
          .rowCount
      )
        throw conflict('ticket_changed');
    } else if (k === 'banners' && typeof b.active === 'boolean') {
      const values = [
        str(b.title, 80),
        String(b.subtitle ?? '').slice(0, 120),
        b.active,
        num(b.sortOrder, -1000, 1000),
      ];
      if (id === 'new')
        await db.query(
          'INSERT INTO banners(title,subtitle,active,sort_order,page_title,page_body) VALUES($1,$2,$3,$4,$1,$2)',
          values,
        );
      else if (
        !(
          await db.query('UPDATE banners SET title=$1,subtitle=$2,active=$3,sort_order=$4 WHERE id=$5', [
            ...values,
            id,
          ])
        ).rowCount
      )
        throw conflict('missing_banner');
    } else throw forbidden();
    return { ok: true };
  });
}
