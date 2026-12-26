import type pg from 'pg';
import type { LaunchGrantConsume, LaunchGrantRecord, LaunchGrantStore } from './launch-grants.js';

interface GrantRow {
  digest: string;
  uid: string;
  game_id: string;
  release_version: string;
  origin: string;
  context_id: string | null;
  expires_at_ms: string | number | bigint;
}

/** Shared PostgreSQL store. Construct it with the authoritative pool. */
export class PgLaunchGrantStore implements LaunchGrantStore {
  constructor(private readonly db: Pick<pg.Pool, 'query'>) {}

  async insert({ digest, scope, expiresAt }: LaunchGrantRecord): Promise<void> {
    await this.db.query(
      `INSERT INTO arcade_launch_grants
         (digest, uid, game_id, release_version, origin, context_id, expires_at)
       VALUES ($1, $2, $3, $4, $5, $6, to_timestamp($7::double precision / 1000.0))`,
      [digest, scope.uid, scope.gameId, scope.version, scope.origin, scope.contextId ?? null, expiresAt],
    );
  }

  async consume({ digest, audience, nowMs }: LaunchGrantConsume): Promise<LaunchGrantRecord | null> {
    // Separating materialized steps forces the wall-clock check to run only
    // after the row lock is granted. Transaction/statement time can be stale
    // while waiting on publication, settlement, or another grant consumer.
    const result = await this.db.query<GrantRow>(
      `WITH locked AS MATERIALIZED (
         SELECT digest, expires_at FROM arcade_launch_grants
          WHERE digest = $1 AND game_id = $2 AND release_version = $3 AND origin = $4
          FOR UPDATE
       ), live AS MATERIALIZED (
         SELECT digest FROM locked
          WHERE expires_at > GREATEST(clock_timestamp(), to_timestamp($5::double precision / 1000.0))
       )
       DELETE FROM arcade_launch_grants AS g USING live
        WHERE g.digest = live.digest
        RETURNING g.digest, g.uid, g.game_id, g.release_version, g.origin, g.context_id,
                  round(extract(epoch FROM g.expires_at) * 1000)::bigint AS expires_at_ms`,
      [digest, audience.gameId, audience.version, audience.origin, nowMs],
    );
    const row = result.rows[0];
    if (!row) return null;
    return {
      digest: row.digest,
      expiresAt: Number(row.expires_at_ms),
      scope: {
        uid: row.uid, gameId: row.game_id, version: row.release_version, origin: row.origin,
        ...(row.context_id === null ? {} : { contextId: row.context_id }),
      },
    };
  }

  /** Call from bounded maintenance; locks taken by requests are skipped. */
  async purgeExpired(limit = 500): Promise<number> {
    if (!Number.isSafeInteger(limit) || limit < 1 || limit > 5000) {
      throw new RangeError('invalid_launch_grant_purge_limit');
    }
    const result = await this.db.query(
      `WITH stale AS MATERIALIZED (
         SELECT digest FROM arcade_launch_grants
          WHERE expires_at <= statement_timestamp()
          ORDER BY expires_at, digest
          LIMIT $1
          FOR UPDATE SKIP LOCKED
       )
       DELETE FROM arcade_launch_grants AS g USING stale WHERE g.digest = stale.digest`,
      [limit],
    );
    return result.rowCount ?? 0;
  }
}
