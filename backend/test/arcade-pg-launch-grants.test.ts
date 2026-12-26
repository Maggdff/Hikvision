import { randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import pg from 'pg';
import { afterAll, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { LaunchGrantService, type LaunchGrantRecord } from '../src/arcade/launch-grants.js';
import { PgLaunchGrantStore } from '../src/arcade/pg-launch-grants.js';

type Database = Pick<pg.Pool, 'query'>;
const audience = { gameId: 'golden-dragon', version: '08.1', origin: 'https://games.voiceup.example' };
const scope = { ...audience, uid: 'player-1', contextId: 'room-1' };
const record = (expiresAt = Date.now() + 30_000): LaunchGrantRecord => ({
  digest: randomBytes(32).toString('hex'), expiresAt, scope,
});

describe('PostgreSQL launch grant adapter', () => {
  it('uses one conditional consume and maps the result without exposing the digest in the scope', async () => {
    const row = record();
    const query = vi.fn(async () => ({ rows: [{
      digest: row.digest, uid: scope.uid, game_id: scope.gameId,
      release_version: scope.version, origin: scope.origin, context_id: scope.contextId,
      expires_at_ms: String(row.expiresAt),
    }] }));
    const adapter = new PgLaunchGrantStore({ query } as unknown as Database);
    expect(await adapter.consume({ digest: row.digest, audience, nowMs: 1000 })).toEqual(row);
    expect(query).toHaveBeenCalledTimes(1);
    expect(query).toHaveBeenCalledWith(expect.any(String), [
      row.digest, audience.gameId, audience.version, audience.origin, 1000,
    ]);
  });

  it('bounds cleanup and returns the number of expired records removed', async () => {
    const query = vi.fn(async () => ({ rowCount: 2 }));
    const adapter = new PgLaunchGrantStore({ query } as unknown as Database);
    for (const bad of [0, 5001, NaN, 1.1]) await expect(adapter.purgeExpired(bad)).rejects.toThrow();
    expect(query).not.toHaveBeenCalled();
    expect(await adapter.purgeExpired()).toBe(2);
    expect(query).toHaveBeenCalledWith(expect.any(String), [500]);
  });
});

// The regular DB integration suite can supply TEST_DATABASE_URL. We additionally
// support local SQL execution via an existing embedded Postgres (PGlite) module
// without adding a runtime dependency. Real row-lock races require PostgreSQL.
const url = process.env.TEST_DATABASE_URL;
const pgliteModule = process.env.ARCADE_PGLITE_MODULE;
const schema = `arcade_grants_${randomBytes(6).toString('hex')}`;
const migration = (name: string) => readFileSync(new URL(`../migrations/${name}.sql`, import.meta.url), 'utf8');

describe.skipIf(!url && !pgliteModule)('PostgreSQL launch grant SQL', () => {
  let database: Database;
  let store: PgLaunchGrantStore;
  let pool: pg.Pool | undefined;
  let control: pg.Client | undefined;
  let finishEmbedded: (() => Promise<void>) | undefined;
  let execute: (sql: string) => Promise<unknown>;

  beforeAll(async () => {
    if (url) {
      control = new pg.Client({ connectionString: url });
      await control.connect();
      await control.query(`CREATE SCHEMA ${schema}`);
      pool = new pg.Pool({ connectionString: url, options: `-c search_path=${schema},public`, application_name: schema });
      database = pool;
      execute = (sql) => pool!.query(sql);
    } else {
      const { PGlite } = await import(/* @vite-ignore */ pgliteModule!);
      const embedded = new PGlite();
      finishEmbedded = () => embedded.close();
      execute = (sql) => embedded.exec(sql);
      database = { query: async (sql: string, args?: unknown[]) => {
        const result = await embedded.query(sql, args);
        return { rows: result.rows, rowCount: result.affectedRows ?? result.rows.length };
      } } as Database;
    }
    await execute(migration('042_arcade_registry'));
    await execute(migration('043_arcade_launch_grants'));
    await database.query(
      'INSERT INTO arcade_games(slug, engine_kind, title) VALUES ($1, $1, $2)', [audience.gameId, 'Golden Dragon'],
    );
    await database.query(
      `INSERT INTO arcade_releases(game_slug, version, sdk_version, entry_path, sha256, created_by)
       VALUES ($1, $2, 1, 'index.html', $3, 'test-admin')`, [audience.gameId, audience.version, '0'.repeat(64)],
    );
    store = new PgLaunchGrantStore(database);
  }, 10000);

  beforeEach(async () => { await database.query('TRUNCATE arcade_launch_grants'); });

  afterAll(async () => {
    await pool?.end();
    try {
      await control?.query(`DROP SCHEMA IF EXISTS ${schema} CASCADE`);
    } finally {
      await control?.end();
      await finishEmbedded?.();
    }
  });

  it('stores a grant, preserves it on scope mismatch and allows one concurrent redemption', async () => {
    const service = new LaunchGrantService(store);
    const { token } = await service.issue(scope);
    const other = new LaunchGrantService(new PgLaunchGrantStore(database));
    expect(await other.redeem(token, { ...audience, origin: 'https://different.example' })).toBeNull();
    const results = await Promise.all([service.redeem(token, audience), other.redeem(token, audience)]);
    expect(results.filter(Boolean)).toEqual([scope]);
    expect(await other.redeem(token, audience)).toBeNull();
  });

  it('uses actual DB time even when the caller clock is behind and purges bounded rows', async () => {
    const past = Date.now() - 30_000;
    const expired = record(past);
    const expiredLater = record(past + 1000);
    const valid = record();
    for (const item of [expired, expiredLater, valid]) await store.insert(item);
    expect(await store.consume({ digest: expired.digest, audience, nowMs: 0 })).toBeNull();
    expect(await store.purgeExpired(1)).toBe(1);
    const rows = await database.query('SELECT digest FROM arcade_launch_grants ORDER BY expires_at');
    expect(rows.rows.map((row) => row.digest)).toEqual([expiredLater.digest, valid.digest]);
    expect(await store.purgeExpired()).toBe(1);
    expect(await store.consume({ digest: valid.digest, audience, nowMs: 0 })).toEqual(valid);
  });

  it('requires an existing game release and a unique digest', async () => {
    const issued = record();
    await store.insert(issued);
    await expect(store.insert(issued)).rejects.toMatchObject({ code: '23505' });
    await expect(store.insert({
      ...record(), scope: { ...scope, version: 'missing' },
    })).rejects.toMatchObject({ code: '23503' });
  });

  it.skipIf(!url)('rejects a previously live grant after it expires while waiting for a row lock', async () => {
    const holder = await pool!.connect();
    let attempted: Promise<LaunchGrantRecord | null> | undefined;
    try {
      const now = Number((await holder.query(
        'SELECT floor(extract(epoch FROM clock_timestamp()) * 1000) AS now_ms',
      )).rows[0].now_ms);
      const issued = record(now + 2500);
      await store.insert(issued);
      await holder.query('BEGIN');
      await holder.query('SELECT digest FROM arcade_launch_grants WHERE digest = $1 FOR UPDATE', [issued.digest]);
      attempted = store.consume({ digest: issued.digest, audience, nowMs: now });
      // Confirm another connection actually started the redemption before the
      // expiry rather than treating a late-arriving query as a lock test.
      const waitDeadline = Date.now() + 1500;
      let waiting = false;
      while (Date.now() < waitDeadline && !waiting) {
        await holder.query('SELECT pg_stat_clear_snapshot()');
        waiting = (await holder.query(
          `SELECT EXISTS(SELECT 1 FROM pg_stat_activity
            WHERE application_name = $1 AND wait_event_type = 'Lock'
              AND query LIKE '%arcade_launch_grants%' AND pid <> pg_backend_pid()) AS waiting`, [schema],
        )).rows[0].waiting;
        if (!waiting) await new Promise((resolve) => setTimeout(resolve, 20));
      }
      expect(waiting).toBe(true);
      await holder.query('SELECT pg_sleep(GREATEST(0, $1::double precision / 1000.0 - extract(epoch FROM clock_timestamp())) + 0.05)', [issued.expiresAt]);
      await holder.query('COMMIT');
      expect(await attempted).toBeNull();
    } finally {
      await holder.query('ROLLBACK').catch(() => {});
      holder.release();
      await attempted?.catch(() => {});
    }
  }, 10000);
});
