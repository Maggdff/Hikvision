import { expect, it } from 'vitest';
import pg from 'pg';
import { ensurePublicIds, migrate } from '../src/db/migrate.js';

const url = process.env.TEST_DATABASE_URL;
it.skipIf(!url)('backfills existing accounts exactly once under concurrent deployment', async () => {
  const pool = new pg.Pool({ connectionString: url });
  try {
    await pool.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public');
    await migrate(url!);
    // Recreate the previous schema on this disposable test database and simulate two cold starts.
    await pool.query(`DROP FUNCTION room_public_id(text), reserve_public_id(text,text);
      DROP TABLE public_ids;
      DELETE FROM schema_migrations WHERE name='048_public_ids.sql';
      INSERT INTO console_accounts(uid) VALUES('existing-user')`);
    await Promise.all([ensurePublicIds(pool), ensurePublicIds(pool)]);
    expect((await pool.query("SELECT public_id FROM public_ids WHERE owner_uid='existing-user'")).rowCount).toBe(2);
  } finally {
    await pool.end();
  }
});
