import Fastify, { type FastifyRequest } from 'fastify';
import type pg from 'pg';
import type { TokenVerifier } from './auth.js';
import { HttpError, badRequest, forbidden } from './errors.js';
import { EconomyService } from './economy/service.js';
import { DiamondService, COINS_PER_DIAMOND, DIAMOND_EARN_RATE, type PlayVerifier } from './economy/diamonds.js';
import { CatalogService } from './catalog/service.js';
import { Connections } from './social/connections.js';
import { SocialService } from './social/service.js';
import { BannerService, bannerId } from './social/banners.js';
import { renderAdvertisementPage } from './social/banner-page.js';
import { DmService } from './dm/service.js';
import { GameService } from './games/service.js';
import { ArcadeCatalog, arcadeSdkVersion } from './arcade/catalog.js';
import { ArcadeAccess, arcadeOriginFor } from './arcade/access.js';
import { PgAccessStore } from './arcade/pg-access-store.js';
import { PgLaunchGrantStore } from './arcade/pg-launch-grants.js';
import { LaunchGrantService } from './arcade/launch-grants.js';
import { registerArcadeGateway } from './arcade/gateway.js';
import { ArcadeWallet } from './arcade/wallet.js';
import type { ArcadeArtifactStore } from './arcade/admin-artifacts.js';
import { Hunters } from './games/hunters.js';
import { CoinArcadeService, coinArcadeTables } from './games/coin-arcade.js';
import { CatTableService, parseCatRequest } from './games/cat-table.js';
import { TrackService } from './tracks/service.js';
import { CommunityService } from './community/service.js';
import { GrowthService } from './growth/service.js';
import { VipService } from './vip/service.js';
import { ExtrasService } from './extras/service.js';
import { PhotoService, type ObjectStore } from './photos/service.js';
import { RoomService } from './rooms/service.js';
import { RoomReports } from './rooms/reports.js';
import { uploadSvga } from './photos/svga.js';
import { RoomNotices } from './rooms/notices.js';
import { registerConsole, type Role, enforceConsole } from './console.js';
import { PkService } from './rooms/pk.js';
import type { VoiceProvider } from './voice.js';

export interface AppDeps {
  pool: pg.Pool;
  verifier: TokenVerifier;
  voice: VoiceProvider;
  /** معرّفات Firebase لمشرفي النظام (يمنحون عملات ترويجية). فارغة = لا مشرفين. */
  adminUids?: string[];
  bannerAdminUid?: string;
  consoleRoles?: Record<string, Role>;
  /** أساس روابط أصول الهدايا/الإطارات (Cloudflare R2/CDN)، مثل https://cdn.example.com */
  assetsBaseUrl?: string;
  /** تخزين صور الملف (Supabase). غير مضبوط = ميزة الصور معطلة (503). */
  photoStore?: ObjectStore;
  /** فاصل تنظيف الحضور المنتهي بالمللي ثانية (server.ts يضبطه؛ الاختبارات تتركه فارغاً فلا مؤقّت). */
  presenceSweepMs?: number;
  /** تحقق مشتريات Google Play. غير مضبوط = الشحن معطل (503). */
  playVerifier?: PlayVerifier;
  /** Staged metadata discovery. Not wired to production configuration. */
  coinArcadeEnabled?: boolean;
  arcadeCatalogEnabled?: boolean;
  arcadeArtifactStore?: ArcadeArtifactStore;
  /** Explicit staging injection; never initialized by the ordinary server boot. */
  arcadeGatewayZone?: string;
}

declare module 'fastify' {
  interface FastifyRequest {
    uid: string;
    publicId: number;
    roomPublicId: number;
    staffRole?: Role;
  }
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const UID = /^[A-Za-z0-9_-]{1,128}$/;

function uuidParam(v: string): string {
  if (!UUID.test(v)) throw badRequest('invalid_id');
  return v;
}
function uidParam(v: string): string {
  if (!UID.test(v)) throw badRequest('invalid_uid');
  return v;
}

export function buildApp(deps?: AppDeps, app = Fastify({ logger: process.env.NODE_ENV !== 'test' })) {

  app.get('/health', async () => ({ status: 'ok' }));
  const media = 'https://raw.githubusercontent.com/Maggdff/voiceup-assets/main';
  for (const [path,folder,pattern] of [
    ['vip-signature-v1','frames',/^vip(0[1-9]|1[0-2])\.svga$/],
    ['vip-rides-v1','rides',/^vip(0[1-9]|1[0-2])\.webp$/],
    ['vip-rides-3d-v1','rides',/^vip(0[1-9]|1[0-2])\.(svga|webp)$/],
  ] as const) {
    app.get<{ Params: { file: string } }>('/assets/'+path+'/:file', async (req, reply) => {
      const file = req.params.file;
      if (!pattern.test(file)) return reply.status(404).send();
      return reply.redirect(media+'/'+folder+'/'+file);
    });
  }

  app.setErrorHandler((err, req, reply) => {
    if (err instanceof HttpError) return reply.status(err.status).send({ error: err.code });
    if ((err as { validation?: unknown }).validation) return reply.status(400).send({ error: 'invalid_request' });
    const sc = (err as { statusCode?: number }).statusCode;
    if (sc === 413) return reply.status(413).send({ error: 'payload_too_large' });
    if (sc && sc >= 400 && sc < 500) return reply.status(sc).send({ error: 'invalid_request' });
    req.log.error(err);
    return reply.status(500).send({ error: 'internal_error' });
  });

  if (!deps) return app;

  app.get('/health/appearance', async (_req, reply) => {
    reply.header('Cache-Control','no-store');
    try {
      await deps.pool.query('SELECT section,config FROM app_appearance LIMIT 0');
      await deps.pool.query('SELECT product_id,coins,usd_cents FROM recharge_packages LIMIT 0');
      return { status: 'ok', uploadsConfigured: !!deps.photoStore, playVerifierConfigured: !!deps.playVerifier };
    } catch {
      return reply.status(503).send({ status: 'unavailable' });
    }
  });

  app.get('/health/public-ids', async (_req, reply) => {
    reply.header('Cache-Control', 'no-store');
    try {
      const result = await deps.pool.query(`SELECT
        EXISTS (SELECT 1 FROM schema_migrations WHERE name='048_public_ids.sql')
        AND to_regclass('public.app_appearance') IS NOT NULL
        AND to_regprocedure('reserve_public_id(text,text)') IS NOT NULL
        AND room_public_id(NULL::text) IS NULL
        AND has_table_privilege('public_ids','UPDATE') AND has_table_privilege('public_ids','INSERT')
        AND has_table_privilege('console_audit','INSERT') AS ok`);
      if (result.rows[0]?.ok) return { status: 'ok' };
    } catch { /* Never expose connection or schema details. */ }
    return reply.status(503).send({ status: 'unavailable' });
  });

  const links = new Connections(deps.pool, deps.voice);
  const rooms = new RoomService(deps.pool, deps.voice, (e) => app.log.error({ err: e }, 'voice sync failed'));
  const pk = new PkService(deps.pool);
  const reports = new RoomReports(deps.pool, rooms);
  if (deps.photoStore) { const st = deps.photoStore; rooms.publicUrl = (p) => st.publicUrl(p); }
  if (deps.presenceSweepMs) {
    const t = setInterval(() => {
      links.sweep().catch(() => app.log.error('connection cleanup failed'));
      rooms.sweepPresence().catch((e) => app.log.error({ err: e }, 'presence sweep failed'));
    }, deps.presenceSweepMs);
    t.unref();
    app.addHook('onClose', async () => clearInterval(t));
  }

  const economy = new EconomyService(deps.pool);
  const diamonds = new DiamondService(deps.pool, deps.playVerifier);
  const social = new SocialService(deps.pool);
  const dm = new DmService(deps.pool, (p) => deps.photoStore?.publicUrl(p) ?? null);
  const games = new GameService(deps.pool, rooms);
  const catTable = new CatTableService(deps.pool);
  const coinRounds = deps.coinArcadeEnabled ? new CoinArcadeService(deps.pool) : undefined;
  const assertCoinGameEnabled = async (slug: string, uid: string) => {
    const disabled = await deps.pool.query('SELECT 1 FROM console_games WHERE kind=$1 AND NOT enabled', [slug]);
    if (disabled.rowCount) throw forbidden('game_disabled');
    const banned = await deps.pool.query(`SELECT 1 FROM console_sanctions
      WHERE uid=$1 AND kind='ban' AND revoked_at IS NULL AND (expires_at IS NULL OR expires_at>now())`, [uid]);
    if (banned.rowCount) throw forbidden('account_banned');
  };
  const arcadeAccess = deps.arcadeCatalogEnabled && deps.arcadeGatewayZone
    ? new ArcadeAccess(new PgAccessStore(deps.pool),
      new LaunchGrantService(new PgLaunchGrantStore(deps.pool)), games, arcadeOriginFor(deps.arcadeGatewayZone),
      coinRounds ? new Set(['cat', 'dragon-hunters', ...Object.keys(coinArcadeTables)]) : undefined)
    : null;
  if (arcadeAccess) registerArcadeGateway(app, arcadeAccess, new ArcadeWallet(economy),
    coinRounds ? { hunters:new Hunters(deps.pool), rounds: coinRounds, cat: catTable, assertEnabled: assertCoinGameEnabled } : undefined);
  const tracks = new TrackService(deps.pool, rooms, deps.photoStore);

  /** يحوّل مسار موسيقى الغرفة إلى رابط كامل للمشغّل ويُخفي المسارات الداخلية. */
  const withMusicUrl = <T extends { music: null | { source: 'room' | 'catalog'; catPath: string | null; catUpdatedMs: number | null; roomPath: string | null } }>(st: T) => {
    const m = st.music;
    if (!m) return { ...st, music: null };
    const url = m.source === 'room'
      ? (m.roomPath && deps.photoStore ? deps.photoStore.publicUrl(m.roomPath) : null)
      : catalog.url(m.catPath, new Date(m.catUpdatedMs ?? 0));
    const { catPath: _c, catUpdatedMs: _u, roomPath: _r, ...pub } = m;
    return { ...st, music: { ...pub, url } };
  };
  const photos = new PhotoService(deps.pool, deps.photoStore);
  const community = new CommunityService(deps.pool, economy);
  const growth = new GrowthService(deps.pool);
  const vip = new VipService(deps.pool, economy, (p) => catalog.url(p, new Date(0)));
  social.multiplier = (u, k) => vip.multiplier(u, k);
  rooms.perk = (u, k) => vip.hasPerk(u, k);
  rooms.entryCar = (u) => vip.entryCar(u);
  rooms.entryStyle = (u) => vip.info(u);
  photos.canGif = (u) => vip.hasPerk(u, 'dynamic_avatar');
  economy.vipInfo = (u) => vip.info(u);
  const extras = new ExtrasService(deps.pool, economy, photos, (p) => deps.photoStore?.publicUrl(p) ?? null);
  // صور خام (يصغّرها التطبيق قبل الرفع؛ الحد 1.5MB)
  // جسم JSON فارغ مقبول (PUT/DELETE/POST بلا جسم تحمل Content-Type: application/json) بدل رفضه بـ 400
  app.addContentTypeParser('application/json', { parseAs: 'string' }, (_req, body, done) => {
    const text = typeof body === 'string' ? body : body.toString('utf8');
    if (text.trim() === '') return done(null, undefined);
    try { done(null, JSON.parse(text)); } catch { done(new HttpError(400, 'invalid_json'), undefined); }
  });
  // ملفات صوتية خام يرفعها المضيف/المشرف (الحد 20MB)
  for (const t of ['audio/mpeg', 'audio/mp3', 'audio/mp4', 'audio/x-m4a', 'audio/aac', 'audio/ogg', 'audio/wav', 'audio/x-wav', 'application/octet-stream']) {
    app.addContentTypeParser(t, { parseAs: 'buffer', bodyLimit: 21_000_000 }, (_req, body, done) => done(null, body));
  }
  for (const t of ['image/jpeg', 'image/png', 'image/webp']) {
    app.addContentTypeParser(t, { parseAs: 'buffer', bodyLimit: 1_550_000 }, (_req, body, done) => done(null, body));
  }
  const catalog = new CatalogService(deps.pool, deps.assetsBaseUrl ?? '');
  const notices = new RoomNotices(deps.pool, (path, at) => catalog.url(path, at));
  const banners = new BannerService(deps.pool, (path, at) => catalog.url(path, at));
  app.get<{ Params: { id: string } }>('/ads/:id', async (req, reply) => {
    reply.header('cache-control', 'no-store');
    const page = await banners.detail(bannerId(req.params.id));
    if (page.targetUrl) throw new HttpError(404, 'banner_page_not_hosted');
    return reply
      .header('content-security-policy', "default-src 'none'; img-src https:; style-src 'unsafe-inline'; base-uri 'none'; frame-ancestors 'none'")
      .header('referrer-policy', 'no-referrer')
      .header('x-content-type-options', 'nosniff')
      .type('text/html; charset=utf-8')
      .send(renderAdvertisementPage(page));
  });
  const admins = new Set(deps.adminUids ?? []);
  const canManageBanners = (uid: string) =>
    admins.has(uid) && (!deps.bannerAdminUid || deps.bannerAdminUid === uid);
  const requireBannerAdmin = (uid: string) => {
    if (!deps.consoleRoles && !canManageBanners(uid)) throw forbidden('admin_only');
  };

  // كل مسارات /v1 تتطلب Firebase ID Token صالحاً
  app.register(async (api) => {
    const ids = new Map<string, { publicId: number; roomPublicId: number }>();
    api.decorateRequest('publicId', 0);
    api.decorateRequest('roomPublicId', 0);
    api.decorateRequest('uid', '');
    api.addHook('preHandler', async (req: FastifyRequest) => {
      const h = req.headers.authorization;
      if (!h?.startsWith('Bearer ')) throw new HttpError(401, 'unauthenticated');
      const identity = await deps.verifier.verify(h.slice(7)).catch(() => { throw new HttpError(401, 'unauthenticated'); });
      req.uid = identity.uid;
      if (deps.consoleRoles) await enforceConsole(req, identity, deps);
      // A special ID can be assigned on another server. Refresh it on every profile read.
      const profile = req.routeOptions.url === '/v1/me' || req.routeOptions.url === '/v1/users/:uid/social';
      let pair = profile ? undefined : ids.get(req.uid);
      if (!pair) {
        // Both reservations commit together. Only verified identities can allocate IDs.
        try {
          const result = await deps.pool.query<{ publicId: number; roomPublicId: number }>(
            `SELECT reserve_public_id($1,'user') AS "publicId", reserve_public_id($1,'room') AS "roomPublicId"`, [req.uid]);
          pair = result.rows[0]!;
        } catch (error) {
          if ((error as { code?: string }).code === 'P6001') throw new HttpError(503, 'public_ids_exhausted');
          throw error;
        }
        if (ids.size >= 10000) ids.delete(ids.keys().next().value!);
        ids.set(req.uid, pair);
      }
      req.publicId = pair.publicId;
      req.roomPublicId = pair.roomPublicId;
    });

    if (deps.consoleRoles) registerConsole(api, deps, rooms, tracks, economy);
    if (deps.arcadeCatalogEnabled === true) {
      const arcade = new ArcadeCatalog(deps.pool);
      api.get('/arcade/catalog', async (_req, reply) => {
        reply.header('Cache-Control', 'private, no-store');
        const games = await arcade.list();
        if (!coinRounds || !arcadeAccess) return { sdkVersion: arcadeSdkVersion, games };
        const coinGames = await arcade.enabledCoinGames(new Set(['cat', 'dragon-hunters', ...Object.keys(coinArcadeTables)]));
        return { sdkVersion: arcadeSdkVersion, games, coinGames };
      });
      if (arcadeAccess) api.post('/arcade/launch',{bodyLimit:2048},async(req,reply)=>{
        reply.header('Cache-Control','private, no-store');
        return arcadeAccess.launch(req.uid,req.body);
      });
    }
    api.get('/me/room', async (req) => ({ room: await rooms.myOpenRoom(req.uid) }));

    api.get('/me/room-profile', async (req) => ({ profile: await rooms.myRoomProfile(req.uid) }));

    api.post('/rooms', async (req, reply) => {
      const b = (req.body ?? {}) as { title?: unknown; topic?: unknown; country?: unknown; password?: unknown; maxSeats?: unknown };
      if (b.maxSeats !== undefined && typeof b.maxSeats !== 'number') throw badRequest('invalid_seat_mode');
      if (typeof b.title !== 'string') throw badRequest('invalid_title');
      if (b.topic !== undefined && b.topic !== null && typeof b.topic !== 'string') throw badRequest('invalid_topic');
      if (b.country !== undefined && b.country !== null && typeof b.country !== 'string') throw badRequest('invalid_country');
      if (b.password !== undefined && b.password !== null && typeof b.password !== 'string') throw badRequest('invalid_password');
      const room = await rooms.createRoom(
        req.uid,
        b.title,
        (b.topic as string | null | undefined) ?? null,
        (b.country as string | null | undefined) ?? null,
        (b.password as string | null | undefined) ?? null,
        b.maxSeats as number | undefined,
      );
      return reply.status(201).send(room);
    });

    api.get('/diamonds', async (req) => ({ balance: await diamonds.balance(req.uid), earnRate: DIAMOND_EARN_RATE, coinsPerDiamond: COINS_PER_DIAMOND }));
    api.post('/diamonds/withdraw', async (req) => {
      const key = req.headers['idempotency-key'];
      const b = (req.body ?? {}) as { amount?: unknown };
      if (typeof key !== 'string' || typeof b.amount !== 'number') throw badRequest('invalid_request');
      const r = await diamonds.withdraw(req.uid, b.amount, key);
      return { ...r, balance: await economy.getBalance(req.uid), diamondBalance: await diamonds.balance(req.uid) };
    });
    api.get('/recharge/packages', async () => ({ packages: await diamonds.packages(), billingEnabled: !!deps.playVerifier }));
    api.post('/recharge/google', async (req) => {
      const b = (req.body ?? {}) as { productId?: unknown; purchaseToken?: unknown };
      if (typeof b.productId !== 'string' || typeof b.purchaseToken !== 'string') throw badRequest('invalid_request');
      const r = await diamonds.redeemGoogle(req.uid, b.productId, b.purchaseToken);
      return { ...r, balance: await economy.getBalance(req.uid) };
    });
    api.get('/wallet', async (req) => ({ balance: await economy.getBalance(req.uid) }));

    // مستويات الثروة والجاذبية: لي، أو لأي مستخدم (معلومة عامة بين المسجّلين)
    api.get('/levels', async (req) => economy.getLevels(req.uid));
    api.get<{ Params: { uid: string } }>('/users/:uid/levels', async (req) => economy.getLevels(uidParam(req.params.uid)));

    api.get('/gifts', async () => {
      const [gifts, sections] = await Promise.all([catalog.publicGifts(), catalog.giftSections()]);
      return { gifts, sections };
    });
    // كتالوج عام بروابط الأصول (للأجهزة لتحميل أيقونات الهدايا وتأثيراتها وإطاراتها من CDN)
    api.get('/catalog', async () => catalog.publicCatalog());

    // إدارة الكتالوج: مشرفون فقط
    const adminOnly = (uid: string) => {
      if (!admins.has(uid) && !(deps.consoleRoles && Object.hasOwn(deps.consoleRoles, uid)))
        throw new HttpError(403, 'admin_only');
    };
    api.post<{ Params: { id: string }; Body: { reason?: unknown; note?: unknown } }>('/rooms/:id/reports', async (req, reply) => {
      const r = await reports.submit(req.uid, uuidParam(req.params.id), req.body?.reason, req.body?.note ?? '');
      return reply.status(r.existing ? 200 : 201).send(r);
    });
    api.get('/admin/room-reports', async (req) => {
      adminOnly(req.uid);
      return { reports: await reports.pending() };
    });
    api.put<{ Params: { id: string }; Body: { status?: unknown } }>('/admin/room-reports/:id', async (req, reply) => {
      adminOnly(req.uid);
      await reports.decide(req.uid, uuidParam(req.params.id), req.body?.status);
      return reply.status(204).send();
    });
    api.get('/admin/catalog', async (req) => { adminOnly(req.uid); return catalog.adminCatalog(); });
    api.put<{ Params: { id: string } }>('/admin/gift-sections/:id', async (req, reply) => {
      adminOnly(req.uid);
      await catalog.upsertGiftSection(req.params.id, (req.body ?? {}) as Record<string, unknown>);
      return reply.status(204).send();
    });
    api.put<{ Params: { id: string } }>('/admin/gifts/:id', async (req, reply) => {
      adminOnly(req.uid);
      const body = (req.body ?? {}) as Record<string, unknown>;
      await catalog.upsertGift(req.params.id, body);
      await catalog.setGiftMinVip(req.params.id, body.minVip);
      purgeCdn(deps.assetsBaseUrl ?? '', [body.iconPath, body.effectPath]);
      return reply.status(204).send();
    });
    api.put<{ Params: { id: string } }>('/admin/themes/:id', async (req, reply) => {
      adminOnly(req.uid);
      const body = (req.body ?? {}) as Record<string, unknown>;
      await catalog.upsertTheme(req.params.id, body);
      purgeCdn(deps.assetsBaseUrl ?? '', [body.imagePath]);
      return reply.status(204).send();
    });
    api.put<{ Params: { id: string } }>('/admin/tracks/:id', async (req, reply) => {
      adminOnly(req.uid);
      const body = (req.body ?? {}) as Record<string, unknown>;
      await catalog.upsertTrack(req.params.id, body);
      purgeCdn(deps.assetsBaseUrl ?? '', [body.path]);
      return reply.status(204).send();
    });
    api.put<{ Params: { id: string } }>('/admin/store-sections/:id', async (req, reply) => {
      adminOnly(req.uid);
      await catalog.upsertStoreSection(req.params.id, (req.body ?? {}) as Record<string, unknown>);
      return reply.status(204).send();
    });
    api.post('/admin/frames/upload', { bodyLimit: 4_000_000 }, async (req, reply) => {
      adminOnly(req.uid);
      return reply.status(201).send(await uploadSvga(deps.photoStore, req.body, 'store'));
    });
    api.put<{ Params: { id: string } }>('/admin/frames/:id', async (req, reply) => {
      adminOnly(req.uid);
      const body = (req.body ?? {}) as Record<string, unknown>;
      await catalog.upsertFrame(req.params.id, body);
      purgeCdn(deps.assetsBaseUrl ?? '', [body.assetPath]);
      return reply.status(204).send();
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/gifts', async (req) => {
      const b = (req.body ?? {}) as { giftId?: unknown; recipientUid?: unknown };
      const key = req.headers['idempotency-key'];
      if (typeof b.giftId !== 'string' || typeof b.recipientUid !== 'string' || typeof key !== 'string') {
        throw badRequest('invalid_request');
      }
      return economy.sendGift(req.uid, uuidParam(req.params.id), b.giftId, uidParam(b.recipientUid), key);
    });

    api.get('/vip', async (req) => vip.catalog(req.uid));
    api.get<{ Querystring: { uids?: string } }>('/vip/styles', async (req) => {
      const uids = (req.query.uids ?? '').split(',').filter(Boolean).slice(0, 60).map(uidParam);
      return { styles: await vip.styles(uids) };
    });
    api.put('/me/vip-style', async (req, reply) => {
      const b = (req.body ?? {}) as { nameColor?: unknown; entryMode?: unknown };
      if (b.entryMode !== undefined) await vip.setEntryMode(req.uid, b.entryMode);
      if (b.nameColor !== undefined) {
        if (b.nameColor !== null && typeof b.nameColor !== 'string') throw badRequest('invalid_color');
        await vip.setNameColor(req.uid, (b.nameColor as string | null) ?? null);
      }
      return reply.status(204).send();
    });
    api.post<{ Params: { level: string } }>('/vip/:level/buy', async (req) => {
      const key = req.headers['idempotency-key'];
      if (typeof key !== 'string') throw badRequest('invalid_key');
      const b = (req.body ?? {}) as { toUid?: unknown };
      const to = typeof b.toUid === 'string' && b.toUid ? uidParam(b.toUid) : undefined;
      return vip.buy(req.uid, Number(req.params.level), key, to);
    });
    api.get('/admin/settings', async (req) => {
      adminOnly(req.uid);
      return { settings: await vip.settings() };
    });
    api.put<{ Params: { key: string } }>('/admin/settings/:key', async (req, reply) => {
      adminOnly(req.uid);
      await vip.setSetting(req.params.key, ((req.body ?? {}) as { value?: unknown }).value);
      return reply.status(204).send();
    });
    api.put<{ Params: { level: string } }>('/admin/vip/:level', async (req, reply) => {
      adminOnly(req.uid);
      await vip.adminSetLevel(Number(req.params.level), (req.body ?? {}) as Record<string, unknown>);
      return reply.status(204).send();
    });
    api.put<{ Params: { level: string } }>('/admin/vip/:level/perks', async (req, reply) => {
      adminOnly(req.uid);
      await vip.adminSetPerks(Number(req.params.level), ((req.body ?? {}) as { perks?: unknown }).perks);
      return reply.status(204).send();
    });

    api.post('/admin/grants', async (req) => {
      if (deps.consoleRoles) throw new HttpError(403, 'dual_approval_required');
      if (!admins.has(req.uid)) throw new HttpError(403, 'admin_only');
      const b = (req.body ?? {}) as { uid?: unknown; amount?: unknown; reason?: unknown };
      const key = req.headers['idempotency-key'];
      if (typeof b.uid !== 'string' || typeof b.amount !== 'number' || typeof b.reason !== 'string' || typeof key !== 'string') {
        throw badRequest('invalid_request');
      }
      return economy.grant(req.uid, uidParam(b.uid), b.amount, b.reason, key);
    });

    api.get<{ Querystring: { country?: string; scope?: string } }>('/rooms', async (req) => ({
      rooms: await rooms.listOpenRooms(50, req.query.country || null, req.query.scope === 'following' ? req.uid : null),
    }));

    // المتابعة: متابعة/إلغاء (آمنة للتكرار)، حالتي معه، وعدّادات أي مستخدم
    api.put<{ Params: { uid: string } }>('/follows/:uid', async (req, reply) => {
      await social.follow(req.uid, uidParam(req.params.uid));
      return reply.status(204).send();
    });
    api.delete<{ Params: { uid: string } }>('/follows/:uid', async (req, reply) => {
      await social.unfollow(req.uid, uidParam(req.params.uid));
      await links.revoke(req.uid, req.params.uid);
      return reply.status(204).send();
    });
    api.get<{ Params: { uid: string } }>('/users/:uid/social', async (req) => {
      const target = uidParam(req.params.uid);
      const c = await social.counts(target);
      const publicId = target === req.uid ? req.publicId : (await deps.pool.query(
        "SELECT public_id FROM public_ids WHERE owner_uid=$1 AND kind='user'", [target])).rows[0]?.public_id ?? null;
      return { publicId, followers: c.followers, followingCount: c.following, iFollow: await social.isFollowing(req.uid, target), frame: await economy.frameOf(target), effects: await catalog.equippedEffects([target]) };
    });
    // إحصاءات الملف: زوّار، أصدقاء (متابعة متبادلة)، متابَعون، معجبون. زيارة ملف غيرك تُسجَّل مرة لكل زائر.
    api.get<{ Params: { uid: string } }>('/users/:uid/stats', async (req) => {
      const target = uidParam(req.params.uid);
      if (target !== req.uid && !(await vip.hasPerk(req.uid, 'hide_visits'))) {
        await deps.pool.query(
          `INSERT INTO profile_visits(visitor_uid, target_uid) VALUES ($1,$2)
           ON CONFLICT (visitor_uid, target_uid) DO UPDATE SET last_at = now()`, [req.uid, target]);
      }
      const r = await deps.pool.query(
        `SELECT (SELECT count(*) FROM profile_visits WHERE target_uid = $1)::int AS visitors,
                (SELECT count(*) FROM follows a JOIN follows b ON b.follower_uid = a.followee_uid AND b.followee_uid = a.follower_uid
                  WHERE a.follower_uid = $1)::int AS friends,
                (SELECT count(*) FROM follows WHERE follower_uid = $1)::int AS following,
                (SELECT count(*) FROM follows WHERE followee_uid = $1)::int AS fans`, [target]);
      return r.rows[0];
    });
    // المتجر: الإطارات المتحركة (SVGA). الشراء عبر الدفتر، والتفعيل لما يملكه المستخدم فقط
    api.get('/store/catalog', async (req) => catalog.storeItems(req.uid));
    api.put<{ Params: { kind: string } }>('/me/store-effects/:kind', async (req, reply) => {
      const b = (req.body ?? {}) as { itemId?: unknown };
      await catalog.equipStoreEffect(req.uid, req.params.kind, b.itemId);
      return reply.status(204).send();
    });
    api.get('/store/frames', async (req) => {
      const urls = new Map((await catalog.publicCatalog()).frames.map((f) => [f.id, f.assetUrl]));
      const mine = await economy.listFrames(req.uid);
      return { frames: mine.map((f) => ({ ...f, assetUrl: urls.get(f.id) ?? null })) };
    });
    api.post<{ Params: { id: string } }>('/store/frames/:id/buy', async (req) => {
      const key = req.headers['idempotency-key'];
      if (typeof key !== 'string') throw badRequest('invalid_request');
      return economy.buyFrame(req.uid, req.params.id, key);
    });
    api.put('/me/frame', async (req, reply) => {
      const b = (req.body ?? {}) as { frameId?: unknown };
      if (b.frameId !== null && typeof b.frameId !== 'string') throw badRequest('invalid_request');
      await economy.equipFrame(req.uid, b.frameId as string | null);
      return reply.status(204).send();
    });
    api.get('/me', async (req) => ({ uid: req.uid, publicId: req.publicId, roomPublicId: req.roomPublicId, isAdmin: admins.has(req.uid), canManageBanners: canManageBanners(req.uid), frame: await economy.frameOf(req.uid), vip: (await vip.mine(req.uid))?.level ?? null }));

    api.get<{ Querystring: { kind?: string } }>('/leaderboard', async (req) => {
      const kind = req.query.kind === 'wealth' ? 'wealth' : req.query.kind === 'charm' ? 'charm' : null;
      if (!kind) throw badRequest('invalid_kind');
      return { entries: await economy.leaderboard(kind) };
    });

    // صور الملف الشخصي (حتى 4؛ الخانة 0 = الصورة الرمزية)
    api.get<{ Params: { uid: string } }>('/users/:uid/photos', async (req) => ({ photos: await photos.list(uidParam(req.params.uid)), storageEnabled: !!deps.photoStore }));
    api.post<{ Params: { slot: string } }>('/me/photos/:slot', async (req, reply) =>
      reply.status(201).send(await photos.set(req.uid, Number(req.params.slot), req.body)));
    api.delete<{ Params: { slot: string } }>('/me/photos/:slot', async (req, reply) => {
      await photos.remove(req.uid, Number(req.params.slot));
      return reply.status(204).send();
    });

    // الألعاب الجماعية داخل الغرفة (UNO)
    api.get<{ Params: { id: string } }>('/rooms/:id/game', async (req) => ({ game: await games.forRoom(req.uid, uuidParam(req.params.id)) }));
    api.post<{ Params: { id: string } }>('/rooms/:id/games', async (req, reply) => {
      const kind = ((req.body ?? {}) as { kind?: unknown }).kind;
      return reply.status(201).send(await games.create(req.uid, uuidParam(req.params.id), typeof kind === 'string' ? kind : ''));
    });
    api.get('/games', async req => ({ games: await games.listPublic(req.uid) }));
    api.get('/games/standings', async req => games.standings(req.uid));
    api.post('/games/challenge', async req => {
      const body=(req.body??{}) as {kind?:unknown;peerUid?:unknown};
      if(typeof body.peerUid!=='string') throw badRequest('invalid_uid');
      return games.challenge(req.uid,uidParam(body.peerUid),body.kind);
    });
    api.post('/games/quick', async req => {
      const kind = (req.body as { kind?: unknown } | undefined)?.kind;
      return games.quickPlay(req.uid, typeof kind === 'string' ? kind : '');
    });
    api.post('/games', async (req, reply) => {
      const kind = (req.body as { kind?: unknown } | undefined)?.kind;
      return reply.status(201).send(await games.create(req.uid, null, typeof kind === 'string' ? kind : ''));
    });
    api.get('/cat', async (req) => catTable.state(req.uid));
    api.post('/cat/bet', async (req) => {
      const b = (req.body ?? {}) as { item?: unknown; amount?: unknown; group?: unknown; roundId?: unknown };
      const request = parseCatRequest(b.roundId, req.headers['idempotency-key']);
      return b.group !== undefined
        ? catTable.betGroup(req.uid, b.group, b.amount, request)
        : catTable.bet(req.uid, b.item, b.amount, request);
    });
    api.post('/cat/clear', async (req) => catTable.clear(req.uid));
    api.get<{ Params: { id: string }; Querystring: { seq?: string } }>('/games/:id', async (req) => {
      const seq = req.query.seq === undefined ? undefined : Number(req.query.seq);
      return games.get(req.uid, uuidParam(req.params.id), Number.isFinite(seq) ? { seq } : undefined);
    });
    api.post<{ Params: { id: string } }>('/games/:id/join', async (req, reply) => {
      await games.join(req.uid, uuidParam(req.params.id));
      return reply.status(204).send();
    });
    api.post<{ Params: { id: string } }>('/games/:id/leave', async (req, reply) => {
      await games.leave(req.uid, uuidParam(req.params.id));
      return reply.status(204).send();
    });
    api.post<{ Params: { id: string } }>('/games/:id/start', async (req, reply) => {
      await games.start(req.uid, uuidParam(req.params.id));
      return reply.status(204).send();
    });
    api.post<{ Params: { id: string } }>('/games/:id/cancel', async (req, reply) => {
      await games.cancel(req.uid, uuidParam(req.params.id));
      return reply.status(204).send();
    });
    api.post<{ Params: { id: string } }>('/games/:id/action', async (req) =>
      games.action(req.uid, uuidParam(req.params.id), (req.body ?? {}) as Record<string, unknown>));

    // الرسائل الخاصة
    api.get('/dm', async (req) => ({ threads: await dm.threads(req.uid) }));
    api.get('/dm/unread', async (req) => ({ unread: await dm.unreadTotal(req.uid) }));
    api.get<{ Params: { uid: string }; Querystring: { after?: string } }>('/dm/:uid', async (req) => {
      let after: number | null = null;
      if (req.query.after !== undefined) {
        after = Number(req.query.after);
        if (!Number.isInteger(after) || after < 0) throw badRequest('invalid_after');
      }
      return { messages: await dm.list(req.uid, uidParam(req.params.uid), after) };
    });
    api.post<{ Params: { uid: string } }>('/dm/:uid', async (req, reply) => {
      const b = (req.body ?? {}) as { body?: unknown };
      if (typeof b.body !== 'string') throw badRequest('invalid_body');
      return reply.status(201).send(await dm.send(req.uid, uidParam(req.params.uid), b.body));
    });
    api.post<{ Params: { uid: string } }>('/dm/:uid/voice', async (req, reply) => {
      const ms = Number(req.headers['x-duration-ms']);
      const up = await photos.putAudio(`dm-voice/${req.uid}`, req.body);
      return reply.status(201).send(await dm.sendVoice(req.uid, uidParam(req.params.uid), up.path, ms));
    });
    api.get('/me/connections', async req => {
      const [linksForUser,invitations]=await Promise.all([links.list(req.uid),games.challengesFor(req.uid)]);
      return {items:[...linksForUser.items.filter(x=>x.kind==='call'),...invitations,...linksForUser.items.filter(x=>x.kind!=='call')]};
    });
    api.post('/me/connections', req => {
      const b=(req.body??{}) as {peerUid?:unknown;kind?:unknown};
      if(typeof b.peerUid!=='string')throw badRequest('invalid_uid');
      return links.request(req.uid,uidParam(b.peerUid),b.kind);
    });
    api.post<{Params:{id:string}}>('/me/connections/:id/accept',req=>links.accept(req.uid,uuidParam(req.params.id)));
    api.post<{Params:{id:string}}>('/me/connections/:id/join',req=>links.join(req.uid,uuidParam(req.params.id)));
    api.post<{Params:{id:string}}>('/me/connections/:id/heartbeat',req=>links.heartbeat(req.uid,uuidParam(req.params.id)));
    api.delete<{Params:{id:string}}>('/me/connections/:id',async (req,reply)=>{
      await links.end(req.uid,uuidParam(req.params.id));
      return reply.status(204).send();
    });

    api.get('/me/friend-requests', async (req) => ({ uids: await community.friendRequests(req.uid) }));
    api.get<{ Params: { uid: string } }>('/users/:uid/badges', async (req) => ({ badges: await growth.badges(uidParam(req.params.uid)) }));
    api.put('/me/push-token', async (req, reply) => {
      const t = ((req.body ?? {}) as { token?: unknown }).token;
      if (typeof t !== 'string' || t.length < 20 || t.length > 4096) throw badRequest('invalid_token');
      await deps.pool.query(
        `INSERT INTO push_tokens(token, uid) VALUES ($1,$2)
         ON CONFLICT (token) DO UPDATE SET uid = EXCLUDED.uid, updated_at = now()`, [t, req.uid]);
      await deps.pool.query('DELETE FROM push_tokens WHERE uid = $1 AND token IN (SELECT token FROM push_tokens WHERE uid = $1 ORDER BY updated_at DESC OFFSET 5)', [req.uid]);
      return reply.status(204).send();
    });
    api.get('/me/host-center', async (req) => growth.hostCenter(req.uid));
    api.get('/events', async () => ({ events: await growth.events() }));
    api.post('/admin/events', async (req, reply) => {
      adminOnly(req.uid);
      return reply.status(201).send(await growth.createEvent(req.uid, (req.body ?? {}) as Record<string, unknown>));
    });
    api.delete<{ Params: { id: string } }>('/admin/events/:id', async (req, reply) => {
      adminOnly(req.uid);
      const id = Number(req.params.id);
      if (!Number.isInteger(id)) throw new HttpError(400, 'invalid_id');
      await growth.deleteEvent(id);
      return reply.status(204).send();
    });
    api.get('/me/invite', async (req) => community.inviteInfo(req.uid));
    api.post('/me/invite/redeem', async (req) => community.redeem(req.uid, ((req.body ?? {}) as { code?: unknown }).code));
    api.post('/families', async (req, reply) => {
      const b = (req.body ?? {}) as { name?: unknown; emblem?: unknown; description?: unknown };
      return reply.status(201).send(await community.create(req.uid, b.name, b.emblem, b.description));
    });
    api.get<{ Querystring: { q?: string } }>('/families', async (req) => ({ families: await community.list(req.query.q ?? '') }));
    api.get('/me/family', async (req) => ({ family: await community.mine(req.uid) }));
    api.get<{ Params: { uid: string } }>('/users/:uid/family', async (req) => ({ family: await community.ofUser(uidParam(req.params.uid)) }));
    api.get<{ Params: { id: string } }>('/families/:id', async (req) => community.get(uuidParam(req.params.id)));
    api.post<{ Params: { id: string } }>('/families/:id/join', async (req, reply) => {
      await community.join(req.uid, uuidParam(req.params.id));
      return reply.status(204).send();
    });
    api.post('/me/family/leave', async (req, reply) => {
      await community.leave(req.uid);
      return reply.status(204).send();
    });
    api.delete<{ Params: { uid: string } }>('/me/family/members/:uid', async (req, reply) => {
      await community.kick(req.uid, uidParam(req.params.uid));
      return reply.status(204).send();
    });
    api.put<{ Params: { uid: string } }>('/me/family/members/:uid/role', async (req, reply) => {
      await community.setRole(req.uid, uidParam(req.params.uid), ((req.body ?? {}) as { role?: unknown }).role);
      return reply.status(204).send();
    });
    api.post<{ Params: { uid: string } }>('/dm/:uid/image', async (req, reply) => {
      const up = await photos.putObject(`dm/${req.uid}`, req.body);
      return reply.status(201).send(await dm.sendImage(req.uid, uidParam(req.params.uid), up.path));
    });
    api.get<{ Params: { id: string }; Querystring: { range?: string } }>('/rooms/:id/contributors', async (req) => {
      const id = uuidParam(req.params.id);
      await rooms.assertCanEnter(req.uid, id);
      return extras.contributors(id, req.query.range !== 'all');
    });
    api.get<{ Params: { id: string } }>('/rooms/:id/gift-log', async (req) => {
      const id = uuidParam(req.params.id);
      await rooms.assertCanEnter(req.uid, id);
      return { gifts: await extras.giftLog(id) };
    });
    api.get<{ Params: { uid: string } }>('/users/:uid/moments', async (req) => ({ moments: await extras.moments(uidParam(req.params.uid)) }));
    api.post('/me/moments', async (req, reply) => {
      const b = (req.body ?? {}) as { body?: unknown };
      return reply.status(201).send(await extras.addMoment(req.uid, b.body, undefined));
    });
    api.post('/me/moments/image', async (req, reply) => reply.status(201).send(await extras.addMoment(req.uid, '', req.body)));
    api.delete<{ Params: { id: string } }>('/me/moments/:id', async (req, reply) => {
      const id = Number(req.params.id);
      if (!Number.isInteger(id) || id < 1) throw badRequest('invalid_id');
      await extras.removeMoment(req.uid, id);
      return reply.status(204).send();
    });
    api.get('/me/tasks', async (req) => ({ tasks: await extras.tasks(req.uid) }));
    api.post<{ Params: { id: string } }>('/me/tasks/:id/claim', async (req) => extras.claim(req.uid, req.params.id));

    api.put<{ Params: { uid: string } }>('/dm-blocks/:uid', async (req, reply) => {
      await dm.block(req.uid, uidParam(req.params.uid));
      await links.revoke(req.uid, req.params.uid);
      return reply.status(204).send();
    });
    api.delete<{ Params: { uid: string } }>('/dm-blocks/:uid', async (req, reply) => {
      await dm.unblock(req.uid, uidParam(req.params.uid));
      return reply.status(204).send();
    });

    api.get('/banners', async () => ({ banners: await banners.active() }));
    api.get<{ Params: { id: string } }>('/banners/:id', async (req) =>
      banners.detail(bannerId(req.params.id)));
    api.get('/admin/room-notices', async (req) => {
      requireBannerAdmin(req.uid);
      return notices.settings();
    });
    api.put('/admin/room-notices/win', async (req, reply) => {
      requireBannerAdmin(req.uid);
      await notices.saveWin((req.body ?? {}) as Record<string, unknown>);
      return reply.status(204).send();
    });
    api.put<{ Params: { id: string } }>('/admin/room-notices/gifts/:id', async (req, reply) => {
      requireBannerAdmin(req.uid);
      await notices.saveGift(req.params.id, (req.body as { assetPath?: unknown } | undefined)?.assetPath);
      return reply.status(204).send();
    });
    api.post('/admin/room-notices/upload', { bodyLimit: 4_000_000 }, async (req, reply) => {
      requireBannerAdmin(req.uid);
      return reply.status(201).send(await uploadSvga(deps.photoStore, req.body, 'room-notices'));
    });
    api.post('/admin/room-notices/rules', async (req, reply) => {
      requireBannerAdmin(req.uid);
      const key = req.headers['idempotency-key'];
      if (typeof key !== 'string' || !/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
      const result = await notices.saveRule(null, (req.body ?? {}) as Record<string, unknown>, req.uid + ':' + key);
      return reply.status(201).send(result);
    });
    api.put<{ Params: { id: string } }>('/admin/room-notices/rules/:id', async (req) => {
      requireBannerAdmin(req.uid);
      return notices.saveRule(req.params.id, (req.body ?? {}) as Record<string, unknown>);
    });
    api.get<{ Params: { id: string } }>('/rooms/:id/notice-destination', async (req) =>
      rooms.noticeDestination(req.uid, uuidParam(req.params.id)));
    api.post<{ Params: { id: string } }>('/rooms/:id/notice-destination', async (req) => {
      const { password } = (req.body ?? {}) as { password?: unknown };
      if (typeof password !== 'string') throw badRequest('invalid_password');
      return rooms.noticeDestination(req.uid, uuidParam(req.params.id), password);
    });
    api.get('/admin/banners', async (req) => {
      requireBannerAdmin(req.uid);
      return { banners: await banners.list(), assetsBaseUrl: deps.assetsBaseUrl ?? '' };
    });
    api.post('/admin/banners', async (req, reply) => {
      requireBannerAdmin(req.uid);
      const key = req.headers['idempotency-key'];
      if (typeof key !== 'string' || !/^[A-Za-z0-9_-]{8,64}$/.test(key)) throw badRequest('invalid_key');
      return reply.status(201).send(await banners.save(null, (req.body ?? {}) as Record<string, unknown>, req.uid + ':' + key));
    });
    api.put<{ Params: { id: string } }>('/admin/banners/:id', async (req) => {
      requireBannerAdmin(req.uid);
      return banners.save(bannerId(req.params.id), (req.body ?? {}) as Record<string, unknown>);
    });

    api.get<{ Params: { id: string } }>('/rooms/:id', async (req) => {
      const room = withMusicUrl(await rooms.getRoomState(req.uid, uuidParam(req.params.id)));
      const effects = await catalog.equippedEffects([room.ownerUid, ...room.seats.map((seat) => seat.uid)]);
      return { ...room, effects: effects.filter((effect) => effect.kind === 'mic' || effect.kind === 'wave' || effect.kind === 'title') };
    });
    api.post<{ Params: { id: string } }>('/rooms/:id/join', async (req) => {
      const b = (req.body ?? {}) as { password?: unknown };
      if (b.password !== undefined && b.password !== null && typeof b.password !== 'string') throw badRequest('invalid_password');
      return rooms.join(req.uid, uuidParam(req.params.id), (b.password as string | null | undefined) ?? null);
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/messages', async (req, reply) => {
      const b = (req.body ?? {}) as { body?: unknown };
      if (typeof b.body !== 'string') throw badRequest('invalid_message');
      return reply.status(201).send(await rooms.postMessage(req.uid, uuidParam(req.params.id), b.body));
    });

    api.get<{ Params: { id: string }; Querystring: { after?: string } }>('/rooms/:id/messages', async (req) => {
      const raw = req.query.after;
      let after: number | null = null;
      if (raw !== undefined) {
        if (!/^[0-9]{1,15}$/.test(raw)) throw badRequest('invalid_after');
        after = Number(raw);
      }
      const messages = await rooms.listMessages(req.uid, uuidParam(req.params.id), after);
      const senders = [...new Set(messages.filter((message) => message.kind === 'text').map((message) => message.uid))];
      const titles = new Map((await catalog.equippedEffects(senders))
        .filter((effect) => effect.kind === 'title').map((effect) => [effect.uid, effect.nameAr]));
      return { notices: await notices.feed(req.uid), messages: messages.map((message) => {
        if (message.kind === 'text') {
          const title = titles.get(message.uid);
          return title ? { ...message, meta: { ...message.meta, storeTitle: title } } : message;
        }
        if (message.kind !== 'entry' || typeof message.meta.entryAssetPath !== 'string') return message;
        const { entryAssetPath, entryUpdatedAt, ...meta } = message.meta;
        return { ...message, meta: { ...meta, entryEffectUrl: catalog.url(entryAssetPath, new Date(String(entryUpdatedAt))) } };
      }) };
    });

    api.delete<{ Params: { id: string } }>('/rooms/:id/messages', async (req) =>
      rooms.clearChat(req.uid, uuidParam(req.params.id)));

    api.put<{ Params: { id: string } }>('/rooms/:id/password', async (req, reply) => {
      const p = ((req.body ?? {}) as { password?: unknown }).password;
      if (p !== null && typeof p !== 'string') throw badRequest('invalid_password');
      await rooms.setPassword(req.uid, uuidParam(req.params.id), p as string | null);
      return reply.status(204).send();
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/pk', async (req, reply) => {
      const b = (req.body ?? {}) as { targetRoomId?: unknown; minutes?: unknown };
      if (typeof b.targetRoomId !== 'string' || typeof b.minutes !== 'number') throw badRequest('invalid_request');
      return reply.status(201).send(await pk.start(req.uid, uuidParam(req.params.id), uuidParam(b.targetRoomId), b.minutes));
    });

    api.post<{ Params: { id: string; pkId: string; action: string } }>('/rooms/:id/pk/:pkId/:action', async (req) => {
      const a = req.params.action;
      if (a !== 'accept' && a !== 'decline' && a !== 'cancel') throw badRequest('invalid_op');
      return pk.respond(req.uid, uuidParam(req.params.id), uuidParam(req.params.pkId), a);
    });

    api.put<{ Params: { id: string } }>('/rooms/:id/title', async (req) => {
      const t = ((req.body ?? {}) as { title?: unknown }).title;
      if (typeof t !== 'string') throw badRequest('invalid_title');
      return rooms.setTitle(req.uid, uuidParam(req.params.id), t);
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/image', async (req, reply) => {
      const id = uuidParam(req.params.id);
      await rooms.assertOwner(req.uid, id);
      const up = await photos.putObject(`rooms/${id}`, req.body);
      const old = await rooms.setImagePath(req.uid, id, up.path);
      if (old) await photos.removeObject(old);
      return reply.status(201).send({ url: up.url });
    });

    api.put<{ Params: { id: string } }>('/rooms/:id/lock', async (req) => {
      const b = (req.body ?? {}) as { chat?: unknown; entry?: unknown; approval?: unknown };
      const what = b.chat !== undefined ? 'chat' : b.approval !== undefined ? 'approval' : 'entry';
      const v = what === 'chat' ? b.chat : what === 'approval' ? b.approval : b.entry;
      if (typeof v !== 'boolean') throw badRequest('invalid_request');
      return rooms.setRoomLock(req.uid, uuidParam(req.params.id), what, v);
    });

    api.put<{ Params: { id: string } }>('/rooms/:id/seat-mode', async (req) => {
      const n = ((req.body ?? {}) as { maxSeats?: unknown }).maxSeats;
      if (typeof n !== 'number') throw badRequest('invalid_seat_mode');
      return rooms.setSeatMode(req.uid, uuidParam(req.params.id), n);
    });

    api.put<{ Params: { id: string } }>('/rooms/:id/theme', async (req, reply) => {
      const t = ((req.body ?? {}) as { themeId?: unknown }).themeId;
      if (t !== null && typeof t !== 'string') throw badRequest('invalid_theme');
      await rooms.setTheme(req.uid, uuidParam(req.params.id), t as string | null);
      return reply.status(204).send();
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/music', async (req, reply) => {
      const b = (req.body ?? {}) as { action?: unknown; trackId?: unknown };
      if (typeof b.action !== 'string') throw badRequest('invalid_action');
      const rt = (b as { roomTrackId?: unknown }).roomTrackId;
      await rooms.music(req.uid, uuidParam(req.params.id), b.action, typeof b.trackId === 'string' ? b.trackId : null, typeof rt === 'string' ? rt : null);
      return reply.status(204).send();
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/close', async (req) => {
      const roomId = uuidParam(req.params.id);
      const r = await rooms.closeRoom(req.uid, roomId);
      tracks.cleanupRoom(roomId).catch(() => {});
      return r;
    });

    // مقاطع الموسيقى التي يرفعها المضيف/المشرف من جهازه
    api.get<{ Params: { id: string } }>('/rooms/:id/tracks', async (req) => ({ tracks: await tracks.list(req.uid, uuidParam(req.params.id)) }));
    api.post<{ Params: { id: string }; Querystring: { title?: string } }>('/rooms/:id/tracks', async (req, reply) =>
      reply.status(201).send(await tracks.upload(req.uid, uuidParam(req.params.id), String(req.query.title ?? ''), req.body)));
    api.delete<{ Params: { id: string; trackId: string } }>('/rooms/:id/tracks/:trackId', async (req, reply) => {
      await tracks.remove(req.uid, uuidParam(req.params.id), uuidParam(req.params.trackId));
      return reply.status(204).send();
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/seat-requests', async (req, reply) =>
      reply.status(201).send(await rooms.requestSeat(req.uid, uuidParam(req.params.id))));

    api.get<{ Params: { id: string } }>('/rooms/:id/seat-requests', async (req) => ({
      requests: await rooms.listSeatRequests(req.uid, uuidParam(req.params.id)),
    }));

    api.post<{ Params: { id: string; reqId: string; decision: string } }>(
      '/rooms/:id/seat-requests/:reqId/:decision',
      async (req) => {
        const { decision } = req.params;
        if (decision !== 'approve' && decision !== 'reject') throw badRequest('invalid_decision');
        return rooms.decideSeatRequest(
          req.uid, uuidParam(req.params.id), uuidParam(req.params.reqId), decision === 'approve');
      },
    );

    api.post<{ Params: { id: string; seat: string; op: string } }>('/rooms/:id/seats/:seat/:op', async (req) => {
      if (req.params.op !== 'lock' && req.params.op !== 'unlock') throw badRequest('invalid_op');
      return rooms.setSeatLocked(req.uid, uuidParam(req.params.id), Number(req.params.seat), req.params.op === 'lock');
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/seat/move', async (req) => {
      const b = (req.body ?? {}) as { seat?: unknown };
      if (typeof b.seat !== 'number') throw badRequest('invalid_seat');
      return rooms.moveSeat(req.uid, uuidParam(req.params.id), b.seat);
    });

    api.post<{ Params: { id: string } }>('/rooms/:id/presence', async (req) =>
      rooms.heartbeat(req.uid, uuidParam(req.params.id)));

    api.post<{ Params: { id: string } }>('/rooms/:id/leave', async (req) =>
      rooms.leaveRoom(req.uid, uuidParam(req.params.id)));

    api.post<{ Params: { id: string } }>('/rooms/:id/seat/mute', async (req) =>
      rooms.muteSelf(req.uid, uuidParam(req.params.id)));

    api.post<{ Params: { id: string } }>('/rooms/:id/seat/leave', async (req) =>
      rooms.leaveSeat(req.uid, uuidParam(req.params.id)));

    api.post<{ Params: { id: string; uid: string } }>('/rooms/:id/members/:uid/mute', async (req) =>
      rooms.mute(req.uid, uuidParam(req.params.id), uidParam(req.params.uid)));

    api.post<{ Params: { id: string; uid: string } }>('/rooms/:id/members/:uid/kick', async (req) => {
      const ban = ((req.body ?? {}) as { ban?: unknown }).ban === true;
      return rooms.kick(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), ban);
    });

    api.put<{ Params: { id: string; uid: string } }>('/rooms/:id/moderators/:uid', async (req, reply) => {
      await rooms.setModerator(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), true);
      return reply.status(204).send();
    });

    api.delete<{ Params: { id: string; uid: string } }>('/rooms/:id/moderators/:uid', async (req, reply) => {
      await rooms.setModerator(req.uid, uuidParam(req.params.id), uidParam(req.params.uid), false);
      return reply.status(204).send();
    });
  }, { prefix: '/v1' });

  return app;
}

/** jsDelivr يخزّن الملفات حتى 12 ساعة ويتجاهل ?v؛ عند تعديل المشرف نطلب مسح نسخة هذه المسارات (أفضل جهد، لا يعطّل الطلب). */
function purgeCdn(base: string, paths: unknown[]): void {
  const m = /^https:\/\/cdn\.jsdelivr\.net\/(.+)$/.exec(base);
  if (!m) return;
  for (const p of paths) {
    if (typeof p !== 'string' || !p || p.startsWith('https://')) continue;
    fetch(`https://purge.jsdelivr.net/${m[1]}/${p}`, { signal: AbortSignal.timeout(8000) }).catch(() => {});
  }
}
