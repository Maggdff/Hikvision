import {test} from 'node:test';
import assert from 'node:assert/strict';
import {RING,piecePos,rotateView,sampleShot,canAct,mayReplay,makeIntent,carromPull} from './model.ts';
const snap={game:{id:'x',kind:'ludo',version:3,status:'playing',board:{turnUid:'a',players:['a','b'],you:0,out:[false,false],canRoll:true,legal:[]}},viewerUid:'a',connected:true};
test('Ludo 52 unique ring squares and canonical starting offsets',()=>{
 assert.equal(RING.length,52); assert.equal(new Set(RING.map(v=>v.join(','))).size,52);
 assert.deepEqual(piecePos(0,0,0),[8.5,1.5]); assert.deepEqual(piecePos(0,0,51),[7.5,1.5]); assert.deepEqual(piecePos(2,0,-1),[1.77,10.8]);});
test('only server allowed turns and pieces emit exact versioned input',()=>{
 assert.deepEqual(makeIntent(snap,{type:'roll'}),{type:'roll',version:3});
 assert.equal(makeIntent(snap,{type:'move',piece:1}),null);
 assert.equal(canAct({...snap,connected:false}),false);
 assert.equal(makeIntent({...snap,viewerUid:'b'},{type:'roll'}),null);
 assert.deepEqual(makeIntent({...snap,game:{...snap.game,board:{...snap.game.board,legal:[2],canRoll:false}}},{type:'move',piece:2}),{type:'move',piece:2,version:3});
 assert.equal(makeIntent(snap,{type:'shoot',x:.5,angle:0,power:.5}),null);});
test('only normalized aim; no game outcome is submitted',()=>{
 const car={...snap,game:{...snap.game,kind:'carrom'}};
 assert.deepEqual(makeIntent(car,{type:'shoot',x:.5,angle:0,power:.8,outcome:'queen'}),{type:'shoot',x:.5,angle:0,power:.8,version:3});
 assert.equal(makeIntent(car,{type:'shoot',x:NaN,angle:0,power:.8}),null);
 assert.equal(makeIntent(car,{type:'shoot',x:.5,angle:-1.5,power:.8}),null);});
test('authoritative Carrom replay decodes tenths, interpolates and hides pocketed coins',()=>{
 const shot={ids:[0],frames:[[100,100,300,300],[200,300,500,500],[-1,-1,-1,-1]]};
 assert.deepEqual(sampleShot(shot,.5).map(({x,y})=>[x,y]),[[15,20],[40,40]]);
 assert.equal(sampleShot(shot,2).length,0); assert.deepEqual(rotateView(245,165,2),[755,835]);});
test('new or reconnecting subscribers do not replay historical shots',()=>{
 const a={...snap,game:{...snap.game,kind:'carrom',board:{shotSeq:3}}};
 const b={...a,game:{...a.game,version:4,board:{shotSeq:4}}};
 assert.equal(mayReplay(a,b),true); assert.equal(mayReplay(undefined,b),false); assert.equal(mayReplay({...a,connected:false},b),false);
 assert.equal(mayReplay(a,{...b,game:{...b.game,id:'y'}}),false);assert.equal(mayReplay(b,b),false);});

test('pocket exit interpolates toward nearest pocket then vanishes',()=>{
 const shot={ids:[],frames:[[340,360],[-1,-1]]};
 const d=sampleShot(shot,.5)[0];assert.deepEqual([d.x,d.y,d.alpha],[29,30,.5]);});
test('pull bottom and right aims top-left using exact mover input with a deadzone',()=>{
 assert.equal(carromPull(4,9,1),null);
 assert.equal(carromPull(100,-100,1),null);
 assert.equal(carromPull(140,10,1),null);
 assert.equal(carromPull(8,27,3),null);
 const p=carromPull(90,120,3);
 assert.deepEqual(p,{angle:Math.atan2(-90,120),power:124/214});
 assert.equal(carromPull(0,250,3).power,1);
});
