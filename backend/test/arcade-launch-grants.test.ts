import { createHash } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import {
  LaunchGrantService,
  type LaunchGrantAudience,
  type LaunchGrantRecord,
  type LaunchGrantStore,
} from '../src/arcade/launch-grants.js';

const scope = {
  uid: 'firebase-player-1',
  gameId: 'golden-dragon',
  version: '08.1',
  origin: 'https://games.voiceup.example',
  contextId: 'voice-room-42',
};
const { gameId, origin, version } = scope;
const audience: LaunchGrantAudience = { gameId, origin, version };

function fixture() {
  let time = 1000;
  let calls = 0;
  const records = new Map<string, LaunchGrantRecord>();
  const store: LaunchGrantStore = {
    async insert(record) {
      if (records.has(record.digest)) throw new Error('duplicate digest');
      records.set(record.digest, record);
    },
    async consume(request) {
      calls++;
      const { digest, nowMs, audience: expected } = request;
      const record = records.get(digest);
      if (!record || record.expiresAt <= nowMs
        || record.scope.gameId !== expected.gameId
        || record.scope.version !== expected.version
        || record.scope.origin !== expected.origin) return null;
      records.delete(digest);
      return record;
    },
  };
  const service = new LaunchGrantService(store, () => time);
  return { service, store, records, calls: () => calls, advance: (ms: number) => { time += ms; } };
}

describe('arcade launch grants', () => {
  it('creates distinct opaque grants and persists only digests with trusted scope', async () => {
    const { service, records } = fixture();
    const first = await service.issue(scope);
    const second = await service.issue(scope);
    expect(first.token).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(first.token).not.toBe(second.token);
    expect(first.expiresAt).toBe(31_000);
    const digest = createHash('sha256').update(first.token).digest('hex');
    expect(records.get(digest)).toEqual({ digest, scope, expiresAt: first.expiresAt });
    expect(JSON.stringify([...records])).not.toContain(first.token);
  });

  it('binds to game, immutable release and exact trusted origin before consuming', async () => {
    const { service } = fixture();
    const { token } = await service.issue(scope);
    for (const other of [
      { ...audience, gameId: 'lucky-fruit' },
      { ...audience, version: '08.2' },
      { ...audience, origin: 'https://other.example' },
    ]) expect(await service.redeem(token, other)).toBeNull();
    expect(await service.redeem(token, audience)).toEqual(scope);
    expect(await service.redeem(token, audience)).toBeNull();
  });

  it('permits only one redemption from concurrent service instances sharing a store', async () => {
    const { service, store } = fixture();
    const otherWorker = new LaunchGrantService(store, () => 1000);
    const { token } = await service.issue(scope);
    const claims = await Promise.all([
      service.redeem(token, audience), otherWorker.redeem(token, audience),
    ]);
    expect(claims.filter(Boolean)).toEqual([scope]);
  });

  it('honors lifetime at the precise expiry boundary', async () => {
    const { service, advance } = fixture();
    const stillValid = await service.issue(scope, 100);
    const expired = await service.issue(scope, 100);
    advance(99);
    expect(await service.redeem(stillValid.token, audience)).toEqual(scope);
    advance(1);
    expect(await service.redeem(expired.token, audience)).toBeNull();
  });

  it('rejects malformed inputs without touching storage', async () => {
    const { service, records, calls } = fixture();
    const { token } = await service.issue(scope);
    expect(await service.redeem('abc', audience)).toBeNull();
    expect(await service.redeem(token + '=', audience)).toBeNull();
    expect(await service.redeem(token, { ...audience, origin: audience.origin + '/path' })).toBeNull();
    for (const invalid of [
      { ...scope, origin: 'http://games.voiceup.example' },
      { ...scope, origin: 'https://person@games.voiceup.example' },
      { ...scope, uid: '' },
      { ...scope, gameId: '../game' },
      { ...scope, version: 'latest/../1' },
    ]) await expect(service.issue(invalid)).rejects.toThrow();
    for (const ttl of [0, -1, 120001, NaN, Infinity, 1.5]) {
      await expect(service.issue(scope, ttl)).rejects.toThrow();
    }
    expect(records.size).toBe(1);
    expect(calls()).toBe(0);
  });

  it('snapshots scope so caller mutation cannot change the issued grant', async () => {
    const { service } = fixture();
    const draft = { ...scope };
    const { token } = await service.issue(draft);
    draft.uid = 'other-player';
    draft.gameId = 'lucky-fruit';
    expect(await service.redeem(token, audience)).toEqual(scope);
  });
});
