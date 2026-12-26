import { randomUUID } from 'node:crypto';
import { inflateSync } from 'node:zlib';
import { badRequest, HttpError } from '../errors.js';
import type { ObjectStore } from './service.js';

export async function uploadSvga(storage: ObjectStore | undefined, bytes: unknown, folder: 'room-notices' | 'store') {
  const errorCode = folder === 'store' ? 'invalid_store_asset' : 'invalid_notice_asset';
  if (!storage) throw new HttpError(503, 'storage_not_configured');
  if (!Buffer.isBuffer(bytes) || bytes.length < 16 || bytes.length > 4_000_000) {
    throw badRequest(errorCode);
  }
  try {
    // The app's SVGA 2.x player expects a ZLIB-compressed MovieEntity.
    const data = inflateSync(bytes, {maxOutputLength: 32 * 1024 * 1024});
    if (data.length < 8 || ![0x0a, 0x12].includes(data[0]!)) throw new Error('MovieEntity');
  } catch {
    throw badRequest(errorCode);
  }
  const path = folder + '/' + randomUUID() + '.svga';
  const key = storage.pathForWrite?.(path) ?? path;
  await storage.put(key, bytes, 'application/octet-stream');
  return { assetPath: storage.publicUrl(key) };
}
