import { createHash, randomBytes } from 'node:crypto';

export interface LaunchGrantAudience {
  readonly gameId: string;
  /** Immutable release ID selected from the trusted registry, never an alias like latest. */
  readonly version: string;
  /** Exact canonical HTTPS origin without a trailing slash or path. */
  readonly origin: string;
}

export interface LaunchGrantScope extends LaunchGrantAudience {
  /** Derived from the verified native Firebase session, not from the client body. */
  readonly uid: string;
  /** Optional authorized match or room context. */
  readonly contextId?: string;
}

export interface LaunchGrantRecord {
  readonly digest: string;
  readonly scope: LaunchGrantScope;
  readonly expiresAt: number;
}

export interface LaunchGrantConsume {
  readonly digest: string;
  readonly audience: LaunchGrantAudience;
  readonly nowMs: number;
}

export interface LaunchGrantStore {
  /** Insert with a unique digest. Never persist or log the bearer token. */
  insert(record: LaunchGrantRecord): Promise<void>;
  /**
   * Check expiry and all audience fields, consume, and return the matching record
   * in one atomic operation across replicas. Do not consume on audience mismatch.
   * In a durable adapter also use current DB time, so lock waits cannot extend
   * validity; never implement this as non-locking read followed by deletion.
   */
  consume(request: LaunchGrantConsume): Promise<LaunchGrantRecord | null>;
}

const DEFAULT_TTL_MS = 30_000;
const MAX_TTL_MS = 120_000;
const GAME_ID = /^[a-z0-9](?:[a-z0-9-]{0,62}[a-z0-9])?$/;
const VERSION = /^[A-Za-z0-9](?:[A-Za-z0-9._+-]{0,126}[A-Za-z0-9])?$/;
const TOKEN = /^[A-Za-z0-9_-]{43}$/;
const digestOf = (token: string) => createHash('sha256').update(token, 'ascii').digest('hex');

function canonicalHttpsOrigin(origin: string): boolean {
  if (typeof origin !== 'string' || origin.length > 512) return false;
  try {
    const url = new URL(origin);
    return url.protocol === 'https:' && url.origin === origin;
  } catch {
    return false;
  }
}

function validAudience(expected: LaunchGrantAudience): boolean {
  return !!expected
    && typeof expected.gameId === 'string' && GAME_ID.test(expected.gameId)
    && typeof expected.version === 'string' && VERSION.test(expected.version)
    && canonicalHttpsOrigin(expected.origin);
}

function validId(value: string): boolean {
  return typeof value === 'string' && value.length > 0 && value.length <= 128
    && value.trim() === value && !/[\u0000-\u001f\u007f]/.test(value);
}

function audienceOf({ gameId, version, origin }: LaunchGrantAudience): LaunchGrantAudience {
  return { gameId, version, origin };
}

function scopeOf(scope: LaunchGrantScope): LaunchGrantScope {
  return {
    ...audienceOf(scope),
    uid: scope.uid,
    ...(scope.contextId === undefined ? {} : { contextId: scope.contextId }),
  };
}

function matchesAudience(a: LaunchGrantAudience, b: LaunchGrantAudience): boolean {
  return a.gameId === b.gameId && a.version === b.version && a.origin === b.origin;
}

/** One-time opaque grant only; not a Firebase token or long-lived game session. */
export class LaunchGrantService {
  constructor(
    private readonly store: LaunchGrantStore,
    private readonly clock: () => number = Date.now,
  ) {}

  async issue(scope: LaunchGrantScope, ttlMs = DEFAULT_TTL_MS): Promise<{ token: string; expiresAt: number }> {
    if (!validAudience(scope) || !validId(scope.uid)
      || (scope.contextId !== undefined && !validId(scope.contextId))) {
      throw new TypeError('invalid_launch_grant_scope');
    }
    if (!Number.isSafeInteger(ttlMs) || ttlMs < 1 || ttlMs > MAX_TTL_MS) {
      throw new RangeError('invalid_launch_grant_ttl');
    }
    const expiresAt = this.now() + ttlMs;
    if (!Number.isSafeInteger(expiresAt)) throw new RangeError('invalid_launch_grant_expiry');
    const token = randomBytes(32).toString('base64url');
    await this.store.insert({ digest: digestOf(token), scope: scopeOf(scope), expiresAt });
    return { token, expiresAt };
  }

  /**
   * The caller must obtain the expected audience from the trusted validated
   * game configuration and client request context. Use a uniform rejection
   * for a malformed, expired, mismatched, unknown, or previously used token.
   */
  async redeem(token: unknown, expected: LaunchGrantAudience): Promise<LaunchGrantScope | null> {
    if (typeof token !== 'string' || !TOKEN.test(token)
      || Buffer.from(token, 'base64url').toString('base64url') !== token
      || !validAudience(expected)) return null;
    const audience = audienceOf(expected);
    const digest = digestOf(token);
    const record = await this.store.consume({ digest, audience, nowMs: this.now() });
    if (!record || record.digest !== digest || !matchesAudience(record.scope, audience)
      || !(record.expiresAt > this.now())) return null;
    return scopeOf(record.scope);
  }

  private now(): number {
    const now = this.clock();
    if (!Number.isSafeInteger(now) || now < 0) throw new RangeError('invalid_launch_grant_clock');
    return now;
  }
}
