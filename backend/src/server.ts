import Fastify from 'fastify';
import { previewDatabase } from './preview-db.js';
import { consoleAssets } from './console-assets.js';
import { assets as gameFiles } from './arcade/web-assets.js';
import { arcadeOriginFor } from './arcade/access.js';
import { RoomServiceClient } from 'livekit-server-sdk';
import { GooglePlayVerifier } from './economy/diamonds.js';
import pg from 'pg';
import { buildApp } from './create-app.js';
import { parseRoles } from './console.js';
import { FirebaseTokenVerifier } from './auth.js';
import { ensureArcade, ensurePublicIds, migrate } from './db/migrate.js';
import { SupabaseStore } from './photos/service.js';
import { LiveKitProvider, type VoiceProvider } from './voice.js';
import { HttpError } from './errors.js';
import type { ObjectStore } from './photos/service.js';

function required(name: string): string {
  const v = process.env[name];

  if (!v) {
    throw new Error(`${name} is required`);
  }

  return v;
}

// Environment configuration
const consolePreview =
  process.env.VERCEL_ENV === 'preview' &&
  process.env.VERCEL_GIT_COMMIT_REF !== 'migration/vercel-staging';

const migrationPreview =
  process.env.VERCEL_ENV === 'preview' &&
  process.env.VERCEL_GIT_COMMIT_REF === 'migration/vercel-staging';

const databaseUrl = consolePreview
  ? previewDatabase(process.env)
  : required('DATABASE_URL');

const configured = !!databaseUrl;

// Database migrations
if (
  configured &&
  databaseUrl &&
  (
    consolePreview
      ? process.env.CONSOLE_TEST_MIGRATE
      : process.env.RUN_MIGRATIONS
  ) === 'true'
) {
  const direct =
    consolePreview &&
    process.env.CONSOLE_TEST_DATABASE_URL_UNPOOLED
      ? previewDatabase({
          ...process.env,
          CONSOLE_TEST_DATABASE_URL:
            process.env.CONSOLE_TEST_DATABASE_URL_UNPOOLED,
        })
      : databaseUrl;

  if (
    !direct ||
    (
      consolePreview &&
      new URL(direct).hostname.replace('-pooler.', '.') !==
        new URL(databaseUrl).hostname.replace('-pooler.', '.')
    ) ||
    (
      consolePreview &&
      new URL(direct).pathname !==
        new URL(databaseUrl).pathname
    )
  ) {
    throw new Error('Invalid preview migration target');
  }

  const applied = await migrate(direct);

  console.log(
    applied.length
      ? `migrations applied: ${applied.join(', ')}`
      : 'migrations up to date',
  );
}

// PostgreSQL connection pool
const pool = new pg.Pool({
  connectionString: configured
    ? databaseUrl
    : 'postgres://localhost:1/unconfigured',

  max: Number(process.env.DB_POOL_MAX ?? 10),

  connectionTimeoutMillis: 5000,
});

if (configured && (process.env.VERCEL_ENV === 'production' || process.env.RAILWAY_GIT_BRANCH === 'main')) {
  await ensurePublicIds(pool);
  if (process.env.VERCEL_ENV === 'production' && process.env.VOICEUP_COIN_ARCADE === '1' && process.env.VOICEUP_ARCADE_CATALOG === '1' && process.env.VOICEUP_ARCADE_ZONE) await ensureArcade(pool);
}

// Fastify application
const app = Fastify({
  logger: process.env.NODE_ENV !== 'test',
});

// Admin panel redirect
if (process.env.VERCEL_ENV === 'production' && process.env.VOICEUP_ARCADE_ZONE) {
  const resolve = arcadeOriginFor(process.env.VOICEUP_ARCADE_ZONE);
  const types: Record<string,string> = {
    html:'text/html; charset=utf-8', css:'text/css', js:'text/javascript',
    mjs:'text/javascript', webp:'image/webp', svg:'image/svg+xml',
    png:'image/png',mp3:'audio/mpeg',glb:'model/gltf-binary', json:'application/json', wav:'audio/wav', woff2:'font/woff2', txt:'text/plain'
  };
  app.get<{Params:{slug:string;version:string;'*':string}}>('/g/:slug/:version/*', async (req, reply) => {
    const {slug,version}=req.params;
    const file=req.params['*'];
    if(version!=='1.0.0' && !(version==='1.0.2' && Object.hasOwn(gameFiles,slug+'/1.0.2/coin.html')) && !(version==='1.0.1' &&
       (Object.hasOwn(gameFiles,slug+'/1.0.1/index.html') || slug==='cat')))
      return reply.code(404).send({error:'not_found'});
    const requested=slug+'/'+version+'/'+file;
    const key=version==='1.0.1' && !Object.hasOwn(gameFiles,requested) ? slug+'/1.0.0/'+file : requested;
    if (!Object.hasOwn(gameFiles,key) || resolve(slug) !== 'https://'+req.host)
      return reply.code(404).send({error:'not_found'});
    return reply.header('Cache-Control','public, max-age=86400, immutable')
      .header('X-Content-Type-Options','nosniff')
      .type(types[key.split('.').pop()!] ?? 'application/octet-stream')
      .send(Buffer.from(gameFiles[key]!, 'base64'));
  });
}

app.get('/admin', async (_req, reply) => {
  return reply.redirect('/admin/index.html');
});

// Admin panel assets
for (const [file, source] of Object.entries(consoleAssets)) {
  const type = file.endsWith('.html')
    ? 'text/html'
    : file.endsWith('.css')
      ? 'text/css'
      : 'text/javascript';

  app.get(`/admin/${file}`, async (_req, reply) => {
    return reply
      .type(`${type}; charset=utf-8`)
      .send(source);
  });
}

// Firebase public configuration
app.get('/api/config', async (_req, reply) => {
  reply.header('Cache-Control', 'no-store');

  const key = process.env.FIREBASE_WEB_API_KEY?.trim();

  if (!configured) {
    return reply.status(503).send({
      error: 'database_not_configured',
    });
  }

  if (!/^AIza[\w-]{35}$/.test(key ?? '')) {
    return reply.status(503).send({
      error: 'firebase_config',
    });
  }

  const googleClientId = process.env.GOOGLE_OAUTH_WEB_CLIENT_ID?.trim() ||
    (process.env.FIREBASE_PROJECT_ID === 'voice-up-84ee1' ? '764523988239-52tdnapcgo0obnu38e01h0k8vrgbgn2c.apps.googleusercontent.com' : '');
  if (!googleClientId) return reply.status(503).send({ error: 'google_client_missing' });
  return { key, googleClientId };
});

if (!configured) {
  app.get('/health', async (_req, reply) => {
    return reply.status(503).send({
      status: 'database_not_configured',
    });
  });

  app.all('/v1/*', async (_req, reply) => {
    return reply.status(503).send({
      error: 'database_not_configured',
    });
  });
} else {
  // LiveKit configuration
  const realVoice = new LiveKitProvider(
    required('LIVEKIT_URL'),
    required('LIVEKIT_API_KEY'),
    required('LIVEKIT_API_SECRET'),
  );

  const stageRoom = (id: string) =>
    (
      consolePreview
        ? 'voiceup-console-'
        : 'voiceup-staging-'
    ) + id;

  // Isolate preview rooms from live Railway rooms.
  const voice: VoiceProvider =
    migrationPreview || consolePreview
      ? {
          publicUrl: realVoice.publicUrl,

          issueToken: (p) =>
            realVoice.issueToken({
              ...p,
              roomId: stageRoom(p.roomId),
            }),

          setCanPublish: (id, uid, canPublish) =>
            realVoice.setCanPublish(
              stageRoom(id),
              uid,
              canPublish,
            ),

          muteParticipant: (id, uid) =>
            realVoice.muteParticipant(stageRoom(id), uid),

          removeParticipant: (id, uid) =>
            realVoice.removeParticipant(stageRoom(id), uid),

          closeRoom: (id) =>
            realVoice.closeRoom(stageRoom(id)),

          notifyChatCleared: (id, message) =>
            realVoice.notifyChatCleared(stageRoom(id), message),
        }
      : realVoice;

  // Supabase storage
  const realStore =
    process.env.SUPABASE_URL &&
    process.env.SUPABASE_SERVICE_KEY
      ? new SupabaseStore(
          process.env.SUPABASE_URL.replace(/\/+$/, ''),
          process.env.SUPABASE_SERVICE_KEY,
          process.env.SUPABASE_BUCKET ?? 'avatars',
        )
      : undefined;

  const previewMediaPrefix = consolePreview
    ? 'voiceup-console/'
    : 'voiceup-staging/';

  const isPreviewObject = (path: string) =>
    path.startsWith(previewMediaPrefix) &&
    !path
      .split('/')
      .some((part) => part === '..' || part === '.');

  const photoStore: ObjectStore | undefined =
    (migrationPreview || consolePreview) && realStore
      ? {
          pathForWrite: (path) =>
            previewMediaPrefix + path,

          publicUrl: (path) =>
            realStore.publicUrl(path),

          put: async (path, bytes, mime) => {
            if (!isPreviewObject(path)) {
              throw new HttpError(
                503,
                'preview_storage_path_invalid',
              );
            }

            await realStore.put(path, bytes, mime);
          },

          remove: async (path) => {
            if (isPreviewObject(path)) {
              await realStore.remove(path);
            }
          },
        }
      : realStore;

  // Build VoiceUp API
  buildApp(
    {
      pool,

      coinArcadeEnabled: !consolePreview && !migrationPreview && process.env.VOICEUP_COIN_ARCADE === '1',
      arcadeCatalogEnabled: !consolePreview && !migrationPreview && process.env.VOICEUP_ARCADE_CATALOG === '1',
      arcadeGatewayZone: !consolePreview && !migrationPreview ? process.env.VOICEUP_ARCADE_ZONE : undefined,

      verifier: new FirebaseTokenVerifier(
        required('FIREBASE_PROJECT_ID'),
      ),

      voice,

      assetsBaseUrl:
        process.env.ASSETS_BASE_URL ?? '',

      photoStore,

      presenceSweepMs: Number(
        process.env.PRESENCE_SWEEP_MS ?? 20000,
      ),

      playVerifier: consolePreview
        ? undefined
        : GooglePlayVerifier.fromEnv(),

      // Administrator UIDs
      adminUids: (process.env.ADMIN_UIDS ?? '')
        .split(',')
        .map((s) => s.trim())
        .filter(Boolean),

      bannerAdminUid: process.env.BANNER_ADMIN_UID?.trim() || undefined,

      // Administrator roles
      consoleRoles: parseRoles(
        process.env.CONSOLE_ROLES,
      ),
    },
    app,
  );

  // Migration preview readiness checks
  if (migrationPreview) {
    const bounded = async (
      fn: () => Promise<boolean>,
    ): Promise<boolean> => {
      let timer: ReturnType<typeof setTimeout> | undefined;

      try {
        return await Promise.race([
          fn(),

          new Promise<boolean>((resolve) => {
            timer = setTimeout(
              () => resolve(false),
              6500,
            );
          }),
        ]);
      } catch {
        return false;
      } finally {
        if (timer) {
          clearTimeout(timer);
        }
      }
    };

    let cached:
      | {
          checkedAt: number;
          checks: Record<string, boolean>;
        }
      | undefined;

    let pending:
      | Promise<{
          checkedAt: number;
          checks: Record<string, boolean>;
        }>
      | undefined;

    const verify = async () => {
      const jobs: Record<
        string,
        () => Promise<boolean>
      > = {
        database: async () => {
          const result = await pool.query(`
            SELECT
              to_regclass('public.schema_migrations') IS NOT NULL AND
              to_regclass('public.rooms') IS NOT NULL AND
              to_regclass('public.gifts') IS NOT NULL AND
              to_regclass('public.ledger_entries') IS NOT NULL AND
              to_regclass('public.dm_messages') IS NOT NULL AND
              to_regclass('public.user_photos') IS NOT NULL AND
              to_regclass('public.private_connections') IS NOT NULL AND
              to_regclass('public.store_sections') IS NOT NULL AND
              to_regclass('public.gift_sections') IS NOT NULL AND
              to_regclass('public.room_notice_rules') IS NOT NULL AND
              EXISTS (SELECT 1 FROM information_schema.columns
                       WHERE table_schema = 'public' AND table_name = 'banners'
                         AND column_name = 'target_url')
            AS ok
          `);

          return result.rows[0]?.ok === true;
        },

        voice: async () => {
          const client = new RoomServiceClient(
            required('LIVEKIT_URL').replace(/^ws/, 'http'),
            required('LIVEKIT_API_KEY'),
            required('LIVEKIT_API_SECRET'),
          );

          await client.listRooms([
            '__voiceup_migration_readiness__',
          ]);

          return true;
        },

        storage: async () => {
          const key = required('SUPABASE_SERVICE_KEY');

          const url = required('SUPABASE_URL')
            .replace(/\/+$/, '');

          const bucket = encodeURIComponent(
            process.env.SUPABASE_BUCKET ?? 'avatars',
          );

          const response = await fetch(
            `${url}/storage/v1/bucket/${bucket}`,
            {
              headers: {
                apikey: key,

                ...(key.startsWith('eyJ')
                  ? {
                      Authorization: `Bearer ${key}`,
                    }
                  : {}),
              },

              signal: AbortSignal.timeout(5500),
            },
          );

          return response.ok;
        },

        firebaseKeys: async () => {
          const response = await fetch(
            'https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
            {
              signal: AbortSignal.timeout(5500),
            },
          );

          return (
            response.ok &&
            Object.keys(await response.json()).length > 0
          );
        },
      };

      const checks = Object.fromEntries(
        await Promise.all(
          Object.entries(jobs).map(
            async ([name, fn]) =>
              [name, await bounded(fn)] as const,
          ),
        ),
      );

      return {
        checkedAt: Date.now(),
        checks,
      };
    };

    app.get('/readyz', async (_req, reply) => {
      if (
        !cached ||
        Date.now() - cached.checkedAt > 60000
      ) {
        pending ??= verify()
          .then((result) => {
            cached = result;
            return result;
          })
          .finally(() => {
            pending = undefined;
          });

        cached = await pending;
      }

      const ok = Object.values(
        cached.checks,
      ).every(Boolean);

      return reply
        .status(ok ? 200 : 503)
        .header('Cache-Control', 'no-store')
        .send({
          status: ok ? 'ready' : 'not_ready',
          checks: cached.checks,
        });
    });
  }
}

// Graceful shutdown
for (const sig of ['SIGTERM', 'SIGINT'] as const) {
  process.on(sig, async () => {
    await app.close();
    await pool.end();

    process.exit(0);
  });
}

// Start server
const port = Number(process.env.PORT ?? 8080);

app
  .listen({
    port,
    host: '0.0.0.0',
  })
  .catch((err) => {
    app.log.error(err);
    process.exit(1);
  });
