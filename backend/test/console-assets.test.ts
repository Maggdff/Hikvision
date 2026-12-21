import { readFileSync } from 'node:fs';
import { test,expect } from 'vitest';
import { consoleAssets } from '../src/console-assets.js';
test('Vercel console bundle matches the admin sources',()=>{
  for(const [file,source] of Object.entries(consoleAssets))
    expect(source).toBe(readFileSync('public/admin/'+file,'utf8').replaceAll('\r','').trimEnd());
});
