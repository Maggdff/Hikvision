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
    const embedded = process.env.VERCEL_ENV === 'preview' && ['feature/voiceup-console', 'migration/vercel-staging'].includes(process.env.VERCEL_GIT_COMMIT_REF ?? '');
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
