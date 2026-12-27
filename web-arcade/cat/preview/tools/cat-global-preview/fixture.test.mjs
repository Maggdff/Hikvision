import {test} from 'node:test';
import {strict as assert} from 'node:assert';
import {createFixture} from './fixture.mjs';

test('the single global table shares phases and outcomes, not private selections',async()=>{
  const f=await createFixture({now:90000,draw:()=>0.01});
  try{
    const a=await f.state('sample-a'), b=await f.state('sample-b');
    assert.equal(a.roundId,3); assert.equal(a.roundId,b.roundId);
    assert.equal(a.balance,1000);assert.equal(b.balance,1000);
    const placed=await f.action('sample-a',{type:'bet',item:0,amount:10,roundId:3},'tap-a');
    assert.equal(placed.myBets[0],10);assert.equal(placed.balance,990);
    assert.equal((await f.state('sample-b')).myBets[0],0);
    const repeated=await Promise.all(Array.from({length:5},()=>
      f.action('sample-a',{type:'bet',item:0,amount:10,roundId:3},'tap-a')));
    assert.ok(repeated.every(state=>state.balance===990));
    await assert.rejects(f.action('sample-a',{type:'bet',item:0,amount:50,roundId:3},'tap-a'),{code:'request_id_mismatch'});
    f.advance(22_001);
    const pa=await f.state('sample-a'), pb=await f.state('sample-b');
    assert.equal(pa.phase,'result');
    assert.equal(pa.last.seq,pb.last.seq);assert.equal(pa.last.item,pb.last.item);
    assert.equal(pa.balance,1440);assert.equal(pb.balance,1000);
    assert.equal((await f.state('sample-a')).balance,1440);
    assert.equal(await f.settlementCount('sample-a',3),1);
    await assert.rejects(f.action('sample-a',{type:'bet',item:0,amount:10,roundId:3},'late'),{code:'betting_closed'});
    f.advance(8000);
    const next=await f.state('sample-a');
    assert.equal(next.roundId,4);assert.equal(next.phase,'betting');
    assert.equal(next.myBets.reduce((a,b)=>a+b,0),0);
    assert.equal((await f.action('sample-a',{type:'bet',item:0,amount:10,roundId:3},'tap-a')).balance,1440);
    await assert.rejects(f.action('sample-a',{type:'bet',item:0,amount:10,roundId:3},'stale'),{code:'stale_round'});
  }finally{await f.close()}
});

test('group, cancel and fresh viewer use fixture wallets only; no room controls',async()=>{
  const f=await createFixture({now:120000,draw:()=>0.1});
  try{
    const grouped=await f.action('sample-a',{type:'betGroup',group:'veg',amount:10,roundId:4},'group');
    assert.deepEqual(grouped.myBets,[0,10,0,10,0,10,0,10]);
    assert.equal(grouped.balance,960);
    const cleared=await f.action('sample-a',{type:'clear',roundId:4},'clear');
    assert.equal(cleared.balance,1000);
    assert.ok(cleared.myBets.every(x=>x===0));
    await assert.rejects(f.action('sample-a',{type:'ready',roundId:4},'room'),{code:'invalid_action'});
    await assert.rejects(f.state('production-uid'),{code:'fixture_user_only'});
  }finally{await f.close()}
});
