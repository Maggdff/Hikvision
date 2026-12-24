import { afterEach, describe, expect, it, vi } from 'vitest';
import type pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { RoomService } from '../src/rooms/service.js';
import { ExtrasService } from '../src/extras/service.js';
import { HttpError } from '../src/errors.js';
import type { VoiceProvider } from '../src/voice.js';

const room = '11111111-1111-4111-8111-111111111111';
const voice = {} as VoiceProvider;
afterEach(() => vi.restoreAllMocks());

describe('room log authorization', () => {
  it.each(['gift-log', 'contributors'])('blocks %s before reading private data', async (path) => {
    const guard = vi.spyOn(RoomService.prototype, 'assertCanEnter').mockRejectedValue(new HttpError(403, 'password_required'));
    const giftLog = vi.spyOn(ExtrasService.prototype, 'giftLog');
    const contributors = vi.spyOn(ExtrasService.prototype, 'contributors');
    const app = buildApp({ pool: { query: async () => ({ rows: [{ publicId: 123456, roomPublicId: 654321 }] }) } as unknown as pg.Pool, voice, verifier: { verify: async () => ({ uid: 'outsider' }) } });
    try {
      const res = await app.inject({ method: 'GET', url: '/v1/rooms/' + room + '/' + path, headers: { authorization: 'Bearer valid' } });
      expect(res.statusCode).toBe(403);
      expect(guard).toHaveBeenCalledWith('outsider', room);
      expect(giftLog).not.toHaveBeenCalled();
      expect(contributors).not.toHaveBeenCalled();
    } finally { await app.close(); }
  });

  it.each(['banned', 'private', 'public'])('enforces the actual room policy for %s rooms', async (kind) => {
    const pool = { query: vi.fn(async (sql: string) => {
      if (sql.includes('FROM rooms')) return { rows: [{ id: room, owner_uid: 'owner', is_private: kind === 'private' }] };
      if (sql.includes('FROM room_bans')) return { rowCount: kind === 'banned' ? 1 : 0, rows: [] };
      if (sql.includes('FROM room_access')) return { rowCount: 0, rows: [] };
      return { rowCount: 0, rows: [] };
    }) } as unknown as pg.Pool;
    const service = new RoomService(pool, voice);
    if (kind === 'public') await expect(service.assertCanEnter('outsider', room)).resolves.toBeUndefined();
    else await expect(service.assertCanEnter('outsider', room)).rejects.toMatchObject({ status: 403 });
  });
});
