import test from 'node:test';
import assert from 'node:assert/strict';
import { WheelSession, targetTurns, segmentAtPointer } from './model.ts';

const kinds = ["pts", "pts", "pts", "x2", "zero", "pts", "half", "pts", "pts", "pts"];
const labels = ["10","25","50","×2","0","100","½","15","200","40"];
const segments = kinds.map((k,i)=>({k,l:labels[i]}));
const snapshot = (overrides={}) => {
  const game = {...overrides.game};
  return { viewerUid: "u1", connected: true, ...overrides, game:{
    id:"wheel-id-1", kind:"wheel", version:3, hostUid:"u1", status:"playing", serverTimeMs:1_000_000, deadlineMs:1_020_000,
    board:{segments, over:false, players:[{uid:"u1",score:0},{uid:"u2",score:0}], turnUid:"u1", last:null, round:1, rounds:3, winnerUid:null}, ...game }};
};
function harness() {
  let push; let calls=[]; let waiters=[];
  const session = new WheelSession({subscribe(fn){push=fn;return ()=>{push=undefined;}},
  spin(v){calls.push(v);return new Promise((res,rej)=>waiters.push({res,rej}));}});
  return { session, calls, waiters, push: (value)=>push(value) };
}
const withLast=(seq,seg,gained,version=4, gameId="wheel-id-1") =>
  snapshot({game:{id:gameId,version,board:{...snapshot().game.board,players:[{uid:"u1",score:gained}],last:{uid:"u1",seg,seq,gained}}}});
test('every sector lands under pointer after at least 5 forward turns', ()=>{
  for (const start of [-.95,0,.231,42.1])
    for (let seg=0;seg<10;seg++) {
      const turns=targetTurns(seg,10,start);
      assert.ok(turns-start>=5 && turns-start<6.0001);
      assert.equal(segmentAtPointer(turns,10),seg);
    }
});
test('initial restore never invents or replays an outcome; server updates drive new animation only',()=>{
  const {session,push}=harness();
  push(withLast(1,3,10));
  assert.equal(session.motion.revolutions,0);
  assert.equal(segmentAtPointer(session.motion.target,10),3);
  push(withLast(2,6,-5,5));
  assert.equal(segmentAtPointer(session.motion.target,10),6);
  assert.equal(session.motion.revolutions,5);
  const movement=session.motion;
  push(withLast(2,6,-5,5));
  push(withLast(1,3,10,4));
  assert.strictEqual(session.motion,movement);
  assert.equal(session.snapshot.game.board.last.gained,-5);
});
test('once a spin is tapped, rapid repeated clicks send one versioned action and invent no score',async()=>{
  const {session,push,calls,waiters}=harness();
  push(snapshot());
  const inFlight=session.spin(1_005_000);
  assert.equal(await session.spin(1_005_000),false);
  assert.deepEqual(calls,[3]);
  assert.equal(session.snapshot.game.board.players[0].score,0);
  assert.equal(session.snapshot.game.board.last,null);
  waiters[0].res();
  await inFlight;
  assert.equal(await session.spin(1_005_000),false,'remain locked until server version advances');
  push(withLast(1,3,10));
  assert.equal(session.snapshot.game.board.players[0].score,10);
  assert.equal(session.snapshot.game.board.last.seg,3);
});
test('spectator, disconnected, expired, and finished states never spin', async()=>{
  const {session,push,calls}=harness();
  push(snapshot({viewerUid:'u3'}));
  assert.equal(await session.spin(1_005_000),false);
  push(snapshot({connected:false}));
  assert.equal(await session.spin(1_005_000),false);
  push(snapshot());
  assert.equal(await session.spin(1_020_000),false);
  push(snapshot({game:{status:"finished",version:4}}));
  assert.equal(await session.spin(1_010_000),false);
  assert.deepEqual(calls,[]);
});
test('invalid segment or wrong kind cannot enter or animate a snapshot',()=>{
  const {session,push}=harness(); push(snapshot()); const first=session.snapshot;
  push(withLast(1,10,999)); assert.strictEqual(session.snapshot,first);
  push(snapshot({game:{kind:'cat',version:9}})); assert.strictEqual(session.snapshot,first);
});
test('new match resets local animation and old failed input is not surfaced against it',async()=>{
  const {session,push,waiters}=harness();
  push(snapshot()); const old=session.spin(1_005_000);
  push(withLast(1,0,100,1,'wheel-id-2'));
  assert.equal(session.motion.revolutions,0);
  waiters[0].rej(new Error('mismatched actor'));
  assert.equal(await old,false);
  assert.equal(session.error,null);
});
test('availability cannot be inferred from a rejected or disconnected transport',async()=>{
  const {session,push,calls,waiters}=harness(); push(snapshot());
  const first=session.spin(1_005_000); waiters[0].rej(new Error('request rejected'));
  assert.equal(await first,false);
  assert.equal(session.error,'request rejected');
  assert.equal(session.snapshot.game.board.last,null);
  assert.deepEqual(calls,[3]);
});
