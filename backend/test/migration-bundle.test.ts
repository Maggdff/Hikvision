import {expect,test} from 'vitest';
import {readdirSync,readFileSync} from 'node:fs';
import {bundled} from '../src/db/bundled.js';
test('console preview ships every migration unchanged',()=>{
  const files = readdirSync('migrations').filter(f=>f.endsWith('.sql')).sort();
  expect(Object.keys(bundled)).toEqual(files);
  for(const file of files) expect(bundled[file]).toBe(readFileSync('migrations/'+file,'utf8').replaceAll('\r\n','\n'));
});
