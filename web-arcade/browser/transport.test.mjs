import {test} from 'node:test';
import {strict as assert} from 'node:assert';
import { arcadeSocketUrl, coherentSnapshot } from './transport.mjs';

test('game socket remains on the exact independent HTTPS game origin',()=>{
  const base=new URL('https://wheel.games.example.test/g/wheel/1/index.html');
  assert.equal(arcadeSocketUrl(base),'wss://wheel.games.example.test/arcade/socket');
  assert.equal(arcadeSocketUrl(new URL('http://wheel.games.example.test/')) ,null);
});
test('restore only valid, matching and monotonic server projections',()=>{
  const one={viewerUid:'u1',connected:true,game:{id:'match',kind:'wheel',version:1}};
  assert.equal(coherentSnapshot(one,null,'wheel'),true);
  assert.equal(coherentSnapshot({...one,game:{...one.game,version:0}},one,'wheel'),false);
  assert.equal(coherentSnapshot({...one,game:{...one.game,id:'else'}},one,'wheel'),false);
  assert.equal(coherentSnapshot({...one,game:{...one.game,kind:'cat'}},null,'wheel'),false);
  assert.equal(coherentSnapshot({...one,viewerUid:'u2'},one,'wheel'),false);
});
