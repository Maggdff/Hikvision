import { readdir, readFile } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import pg from 'pg';
import { bundled } from './bundled.js';

// مجلد الـ Migrations نسبةً لمجلد التشغيل (backend/)، فيعمل في التطوير والصورة المبنية
const dir = process.env.MIGRATIONS_DIR ?? path.resolve(process.cwd(), 'migrations');

// رقم ثابت لقفل التوصية: يمنع تشغيل الـ Migrations من نسختين متزامنتين
const LOCK_ID = 727001;

// Apply this release's additive migration only to an existing VoiceUp schema.
// Transaction-scoped lock also works through a transaction pooling proxy.
export async function ensurePublicIds(pool: pg.Pool) {
  await ensureRelease(pool, '048_public_ids.sql', '047_room_notice_rules.sql');
  await ensureRelease(pool, '049_app_appearance.sql', '048_public_ids.sql');
}

export async function ensureArcade(pool: pg.Pool) {
  await ensureRelease(pool, '050_arcade_registry.sql', '049_app_appearance.sql');
  await ensureRelease(pool, '051_arcade_launch_grants.sql', '050_arcade_registry.sql');
  await ensureRelease(pool, '052_arcade_sessions.sql', '051_arcade_launch_grants.sql');
  await ensureRelease(pool, '053_coin_arcade_rounds.sql', '052_arcade_sessions.sql');
  await ensureRelease(pool, '054_coin_clients.sql', '053_coin_arcade_rounds.sql');
  await ensureRelease(pool, '055_web_tables.sql', '054_coin_clients.sql');
  await ensureRelease(pool, '056_account_balance.sql', '055_web_tables.sql');
  await ensureRelease(pool, '057_original_coin_clients.sql', '056_account_balance.sql');
  await ensureRelease(pool, '058_dragon_hunters.sql', '057_original_coin_clients.sql');
}

async function ensureRelease(pool: pg.Pool, name: string, previous: string) {
  const client = await pool.connect();
  try {
    if ((await client.query('SELECT 1 FROM schema_migrations WHERE name=$1', [name])).rowCount) return;
    await client.query('BEGIN');
    await client.query('SELECT pg_advisory_xact_lock($1)', [LOCK_ID]);
    if (!(await client.query('SELECT 1 FROM schema_migrations WHERE name=$1', [name])).rowCount) {
      if (!(await client.query('SELECT 1 FROM schema_migrations WHERE name=$1', [previous])).rowCount)
        throw new Error('Missing prerequisite: ' + previous);
      await client.query(bundled[name]!);
      await client.query('INSERT INTO schema_migrations(name) VALUES ($1)', [name]);
    }
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK').catch(() => {});
    throw error;
  } finally {
    client.release();
  }
}

export async function migrate(connectionString: string): Promise<string[]> {
  const client = new pg.Client({ connectionString });
  await client.connect();
  const applied: string[] = [];
  try {
    await client.query('SELECT pg_advisory_lock($1)', [LOCK_ID]);
    await client.query(
      `CREATE TABLE IF NOT EXISTS schema_migrations (
         name TEXT PRIMARY KEY, applied_at TIMESTAMPTZ NOT NULL DEFAULT now())`,
    );
    const embedded = process.env.VERCEL_ENV === 'preview' && process.env.VERCEL_GIT_COMMIT_REF === 'feature/voiceup-console';
    const files = embedded ? Object.keys(bundled).sort() : (await readdir(dir)).filter((f) => f.endsWith('.sql')).sort();
    for (const file of files) {
      const done = await client.query('SELECT 1 FROM schema_migrations WHERE name = $1', [file]);
      if (done.rowCount) continue;
      const sql = embedded ? bundled[file]! : await readFile(path.join(dir, file), 'utf8');
      await client.query('BEGIN');
      try {
        await client.query(sql);
        await client.query('INSERT INTO schema_migrations(name) VALUES ($1)', [file]);
        await client.query('COMMIT');
        applied.push(file);
      } catch (e) {
        await client.query('ROLLBACK');
        throw e;
      }
    }
  } finally {
    await client.query('SELECT pg_advisory_unlock($1)', [LOCK_ID]).catch(() => {});
    await client.end();
  }
  return applied;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) {
  const url = process.env.DATABASE_URL;
  if (!url) throw new Error('DATABASE_URL is required');
  migrate(url)
    .then((a) => console.log(a.length ? `applied: ${a.join(', ')}` : 'up to date'))
    .catch((e) => {
      console.error(e);
      process.exit(1);
    });
}
