import pg from 'pg';
import { describe, expect, it, vi } from 'vitest';
import { buildApp, type AppDeps } from '../src/create-app.js';
import { ArcadeCatalog } from '../src/arcade/catalog.js';

const verifiedRow = { slug:'wheel', title:'Wheel of Fortune', version:'1.0.0', settings: { private:true }, entry_path:'index.html' };

function deps(patch: Partial<AppDeps> = {}): AppDeps {
  return {
    pool: { query: vi.fn(async () => ({ rows:[verifiedRow] })) } as unknown as pg.Pool,
    verifier: { verify: vi.fn(async () => ({ uid:'test-player' })) },
    voice: {} as AppDeps['voice'],
    ...patch,
  };
}

describe('staged arcade metadata', () => {
  it('sets eligibility in SQL and projects public metadata only', async () => {
    const database = deps().pool;
    const data = await new ArcadeCatalog(database).list();
    expect(data).toEqual([{slug:'wheel', title:'Wheel of Fortune', version:'1.0.0'}]);
    const [sql, bindings] = vi.mocked(database.query).mock.calls[0]!;
    expect(sql).toMatch(/g\.is_enabled\s+AND\s+g\.is_visible/);
    expect(sql).toMatch(/r\.state\s*=\s*'verified'/);
    expect(sql).toMatch(/r\.game_slug\s*=\s*g\.slug/);
    expect(bindings).toEqual([1]);
  });

  it('does not mount or query the registry by default', async () => {
    const dependencies = deps();
    const app = buildApp(dependencies);
    try {
      const reply = await app.inject({url:'/v1/arcade/catalog', headers:{authorization:'Bearer test'}});
      expect(reply.statusCode).toBe(404);
      expect(dependencies.pool.query).not.toHaveBeenCalled();
    } finally { await app.close(); }
  });

  it('requires existing authentication before opting into discovery', async () => {
    const dependencies = deps({ arcadeCatalogEnabled:true });
    const app = buildApp(dependencies);
    try {
      expect((await app.inject({url:'/v1/arcade/catalog'})).statusCode).toBe(401);
      expect(dependencies.pool.query).not.toHaveBeenCalled();
      const ok = await app.inject({url:'/v1/arcade/catalog', headers:{authorization:'Bearer test'}});
      expect(ok.statusCode).toBe(200);
      expect(ok.headers['cache-control']).toBe('private, no-store');
      expect(ok.json()).toEqual({sdkVersion:1,games:[{slug:'wheel',title:'Wheel of Fortune',version:'1.0.0'}]});
    } finally { await app.close(); }
  });
});
