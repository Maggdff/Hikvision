import { expect, test } from 'vitest';
import { arcadeOriginFor } from '../src/arcade/access.js';
test('Vercel coin hosts are explicit, unique and fail closed', () => {
  const resolve = arcadeOriginFor('vercel:wheel=vu-wheel.vercel.app,cat=vu-cat.vercel.app');
  expect(resolve('cat')).toBe('https://vu-cat.vercel.app');
  expect(resolve('wheel')).toBe('https://vu-wheel.vercel.app');
  expect(()=>resolve('chess')).toThrow();
  for(const bad of ['cat=vu-cat.vercel.app.example.org','cat=vu-cat.vercel.app/path','cat=vu-cat.vercel.app,wheel=vu-cat.vercel.app','cat=aa.vercel.app,cat=bb.vercel.app','unknown=vu-chess.vercel.app',''])
    expect(()=>arcadeOriginFor('vercel:'+bad)).toThrow();
});
