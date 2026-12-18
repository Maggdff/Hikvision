import Fastify from 'fastify';
import { RoomServiceClient } from 'livekit-server-sdk';
import { GooglePlayVerifier } from './economy/diamonds.js';
import pg from 'pg';
import { buildApp } from './create-app.js';
import { FirebaseTokenVerifier } from './auth.js';
import { migrate } from './db/migrate.js';
import { SupabaseStore } from './photos/service.js';
import { LiveKitProvider } from './voice.js';

function required(name: string): string {
  const v = process.env[name];
  if (!v) throw new Error(`${name} is required`);
  return v;
}

// كل الأسرار من متغيرات البيئة فقط (Secret Manager / GitHub Secrets)، لا شيء داخل الكود
const databaseUrl = required('DATABASE_URL');

// تشغيل الـ Migrations عند الإقلاع اختياري (RUN_MIGRATIONS=true)؛ القفل يمنع تعارض النسخ
if (process.env.RUN_MIGRATIONS === 'true') {
  const applied = await migrate(databaseUrl);
  console.log(applied.length ? `migrations applied: ${applied.join(', ')}` : 'migrations up to date');
}

const pool = new pg.Pool({ connectionString: databaseUrl, max: Number(process.env.DB_POOL_MAX ?? 10), connectionTimeoutMillis: 5000 });
const app = Fastify({ logger: process.env.NODE_ENV !== 'test' });
buildApp({
  pool,
  verifier: new FirebaseTokenVerifier(required('FIREBASE_PROJECT_ID')),
  voice: new LiveKitProvider(required('LIVEKIT_URL'), required('LIVEKIT_API_KEY'), required('LIVEKIT_API_SECRET')),
  assetsBaseUrl: process.env.ASSETS_BASE_URL ?? '',
  photoStore: process.env.SUPABASE_URL && process.env.SUPABASE_SERVICE_KEY
    ? new SupabaseStore(process.env.SUPABASE_URL.replace(/\/+$/, ''), process.env.SUPABASE_SERVICE_KEY, process.env.SUPABASE_BUCKET ?? 'avatars')
    : undefined,
  presenceSweepMs: Number(process.env.PRESENCE_SWEEP_MS ?? 20000),
  playVerifier: GooglePlayVerifier.fromEnv(),
  adminUids: (process.env.ADMIN_UIDS ?? '').split(',').map((s) => s.trim()).filter(Boolean),
}, app);

// Read-only runtime checks, only on the isolated migration preview. No user data
// or credential details are returned, and no production room/storage is modified.
if (process.env.VERCEL_ENV === 'preview' && process.env.VERCEL_GIT_COMMIT_REF === 'migration/vercel-staging') {
  const bounded = async (fn: () => Promise<boolean>): Promise<boolean> => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    try {
      return await Promise.race([fn(), new Promise<boolean>((resolve) => {
        timer = setTimeout(() => resolve(false), 6500);
      })]);
    } catch { return false; }
    finally { if (timer) clearTimeout(timer); }
  };
  let cached: { checkedAt: number; checks: Record<string, boolean> } | undefined;
  let pending: Promise<{ checkedAt: number; checks: Record<string, boolean> }> | undefined;
  const verify = async () => {
    const jobs: Record<string, () => Promise<boolean>> = {
      database: async () => {
        const result = await pool.query({ text: `SELECT
          to_regclass('public.schema_migrations') IS NOT NULL AND
          to_regclass('public.rooms') IS NOT NULL AND
          to_regclass('public.gifts') IS NOT NULL AND
          to_regclass('public.ledger_entries') IS NOT NULL AND
          to_regclass('public.dm_messages') IS NOT NULL AND
          to_regclass('public.user_photos') IS NOT NULL AS ok`,
          query_timeout: 5500 });
        return result.rows[0]?.ok === true;
      },
      voice: async () => {
        const client = new RoomServiceClient(required('LIVEKIT_URL').replace(/^ws/, 'http'),
          required('LIVEKIT_API_KEY'), required('LIVEKIT_API_SECRET'));
        await client.listRooms(['__voiceup_migration_readiness__']);
        return true;
      },
      storage: async () => {
        const key = required('SUPABASE_SERVICE_KEY');
        const url = required('SUPABASE_URL').replace(/\\/+$/, '');
        const bucket = encodeURIComponent(process.env.SUPABASE_BUCKET ?? 'avatars');
        const response = await fetch(`${url}/storage/v1/bucket/${bucket}`, {
          headers: { apikey: key, ...(key.startsWith('eyJ') ? { Authorization: `Bearer ${key}` } : {}) },
          signal: AbortSignal.timeout(5500),
        });
        return response.ok;
      },
      firebaseKeys: async () => {
        const response = await fetch('https://www.googleapis.com/robot/v1/metadata/x509/securetoken@system.gserviceaccount.com',
          { signal: AbortSignal.timeout(5500) });
        return response.ok && Object.keys(await response.json()).length > 0;
      },
    };
    const checks = Object.fromEntries(await Promise.all(Object.entries(jobs).map(async ([name, fn]) => [name, await bounded(fn)] as const)));
    return { checkedAt: Date.now(), checks };
  };
  app.get('/readyz', async (_req, reply) => {
    if (!cached || Date.now() - cached.checkedAt > 60000) {
      pending ??= verify().then((result) => (cached = result)).finally(() => { pending = undefined; });
      cached = await pending;
    }
    const ok = Object.values(cached.checks).every(Boolean);
    return reply.status(ok ? 200 : 503).header('Cache-Control', 'no-store').send({ status: ok ? 'ready' : 'not_ready', checks: cached.checks });
  });
}

// Cloud Run يرسل SIGTERM قبل الإيقاف: أنهِ الطلبات الجارية ثم أغلق الاتصالات
for (const sig of ['SIGTERM', 'SIGINT'] as const) {
  process.on(sig, async () => {
    await app.close();
    await pool.end();
    process.exit(0);
  });
}

const port = Number(process.env.PORT ?? 8080);
app.listen({ port, host: '0.0.0.0' }).catch((err) => {
  app.log.error(err);
  process.exit(1);
});
