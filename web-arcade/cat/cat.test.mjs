import {test} from 'node:test';
import assert from 'node:assert/strict';
import {CatSession} from './model.ts';
const items=[['دجاجة',45],['طماطم',5],['بقرة',15],['فلفل',5],['سمكة',25],['جزر',5],['جمبري',10],['ذرة',5]].map(([n,m])=>({n,m}));
const dto=(extra={})=>({roundId:12,phase:'betting',msLeft:22000,serverTimeMs:360000,items,chips:[10,50,100,500],maxBet:2000,myBets:[0,0,0,0,0,0,0,0],history:[],last:null,log:[],balance:1000,bettors:0,hot:null,winners:[],...extra});
function harness(uid='alice',mode='synthetic'){let cb,done,reject,writes=[];const s=new CatSession({subscribe(f){cb=f;return()=>cb=undefined},action(req){writes.push(req);return new Promise((r,j)=>{done=r;reject=j})}});const push=(state,connected=true,identity={uid,mode})=>cb({state,connected,identity});return {s,push,writes,ok:()=>done(),no:()=>reject(Error('Not accepted'))}}
test('only a global synthetic DTO enables exact round-scoped intents',async()=>{
 const h=harness();h.push(dto());assert.equal(h.s.snap?.state.roundId,12);
 const sent=h.s.send({type:'bet',item:1,amount:50},360001);
 assert.deepEqual(h.writes,[{type:'bet',item:1,amount:50,roundId:12}]);assert.equal(h.s.snap.state.balance,1000);assert.equal(h.s.snap.state.myBets[1],0);assert(!await h.s.send({type:'bet',item:1,amount:50},360002));h.ok();assert(await sent);
 assert(h.s.pending);h.push(dto({serverTimeMs:360003,msLeft:21997,balance:950,myBets:[0,50,0,0,0,0,0,0],bettors:1,hot:1}));assert(!h.s.pending);assert.equal(h.s.snap.state.balance,950);
 const group=h.s.send({type:'betGroup',group:'meat',amount:10},360004);assert.deepEqual(h.writes[1],{type:'betGroup',group:'meat',amount:10,roundId:12});h.ok();assert(await group);
 h.push(dto({serverTimeMs:360005,msLeft:21995,balance:910,myBets:[10,50,10,0,10,0,10,0],bettors:1,hot:1}));const clear=h.s.send({type:'clear'},360006);assert.deepEqual(h.writes[2],{type:'clear',roundId:12});h.no();assert(!await clear);assert.equal(h.s.error,true);assert(!h.s.pending);assert.equal(h.s.snap.state.balance,910);
});
test('no room/live alternative, requires a valid identity and synthetic context',async()=>{
 const h=harness();h.push(dto(),true,{uid:'alice',mode:'live'});assert.equal(h.s.snap,null);assert(!await h.s.send({type:'bet',item:1,amount:50},360001));
 h.push({game:{kind:'cat',id:'room'},phase:'betting'});assert.equal(h.s.snap,null);h.push(dto());assert(h.s.snap);
 h.push(dto(),true,{uid:'bob',mode:'synthetic'});assert.equal(h.s.snap,null);assert.deepEqual(h.writes,[]);
});
test('never sends a late or unsupported choice or invents a result at countdown',async()=>{
 const h=harness();h.push(dto());
 for(const a of [{type:'ready'},{type:'bet',item:8,amount:10},{type:'bet',item:0,amount:11},{type:'betGroup',group:'invalid',amount:50},{type:'betGroup',group:'meat',amount:500},{type:'clear'}])assert(!await h.s.send(a,360001));
 assert(!await h.s.send({type:'bet',item:0,amount:10},382000));assert.equal(h.s.snap.state.last,null);
 h.push(dto({},),false);assert(!await h.s.send({type:'bet',item:0,amount:10},360001));
 h.push(dto({phase:'result',serverTimeMs:382000,msLeft:8000,last:{seq:12,item:7,delta:0},history:[7]}));assert.equal(h.s.snap.state.last.item,7);assert(!await h.s.send({type:'bet',item:0,amount:10},382001));
 h.push(dto({phase:'betting',serverTimeMs:382000,msLeft:200,last:null}));assert.equal(h.s.snap.state.phase,'result');
 h.push(dto({roundId:13,serverTimeMs:390000,last:{seq:12,item:7,delta:0},history:[7]}));assert.equal(h.s.snap.state.roundId,13);
 h.push(dto({phase:'result',serverTimeMs:399000,msLeft:100,last:{seq:12,item:3,delta:0}}));assert.equal(h.s.snap.state.roundId,13);assert.deepEqual(h.writes,[]);
});
