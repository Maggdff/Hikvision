import {GameService} from '../../backend/dist/games/service.js'
import {PGlite} from '../cat/preview/tools/arcade-local-preview/node_modules/@electric-sql/pglite/dist/index.js'
import {strict as assert} from 'node:assert'
import {readFile} from 'node:fs/promises'
const db=new PGlite()
try{
 await db.exec('CREATE TABLE rooms(id uuid PRIMARY KEY);CREATE TABLE dm_blocks(blocker_uid text,blocked_uid text);')
 await db.exec(await readFile('../backend/migrations/013_games.sql','utf8'))
 await db.exec('ALTER TABLE games DROP CONSTRAINT games_kind_check, ALTER COLUMN room_id DROP NOT NULL, ADD COLUMN private_peer text')
 const query=async(...args)=>{const r=await db.query(...args);return {...r,rowCount:r.rows.length||r.affectedRows||0}}
 const svc=new GameService({query,connect:async()=>({query,release(){}})},{assertCanEnter:async()=>{}},()=>.71)
 for(const kind of ['chess','ludo','domino','uno','orbit','carrom']){
  const a=kind+'A',b=kind+'B',{id}=await svc.quickPlay(a,kind)
  assert.equal((await svc.get(a,id)).status,'lobby')
  await assert.rejects(svc.start(a,id),{code:'automatic_start'})
  assert.equal((await svc.quickPlay(b,kind)).id,id)
  const first=await svc.get(a,id)
  assert.equal(first.status,'playing')
  await assert.rejects(svc.cancel(a,id),{code:'automatic_start'})
  if(kind==='chess'){
   assert.deepEqual(first.board.clocks,{w:600000,b:600000})
   const {white,black}=first.board
   await query("UPDATE games SET turn_deadline=clock_timestamp()+interval '410 seconds' WHERE id=$1",[id])
   const next=await svc.action(white,id,{type:'move',from:'e2',to:'e4',version:first.version})
   assert(next.board.clocks.w<=410001&&next.board.clocks.w>400000)
   assert.equal(next.board.clocks.b,600000)
   const offer=await svc.action(white,id,{type:'offerDraw',version:next.version})
   assert(Math.abs(offer.deadlineMs-next.deadlineMs)<3)
   const after=await svc.action(black,id,{type:'move',from:'e7',to:'e5',version:offer.version})
   assert(after.deadlineMs-after.serverTimeMs<=410001)
   assert.equal((await svc.get(black,id)).deadlineMs,after.deadlineMs)
   await query("UPDATE games SET turn_deadline=clock_timestamp()-interval '1 second' WHERE id=$1",[id])
   await assert.rejects(svc.action(white,id,{type:'move',from:'d2',to:'d4',version:after.version}),{code:'game_changed'})
   const end=await svc.get(white,id)
   assert.equal(end.board.over.reason,'timeout');assert.equal(end.winnerUid,black);assert.equal(end.board.clocks.w,0)
   assert.equal(end.board.moveCount,2)
   console.log('600s per side, accumulated time, draw, reconnect, late move rejected, timeout winner OK')
  }
  console.log(kind,'server paired, manual start/cancel denied')
 }
 const room=(await query('insert into rooms values(gen_random_uuid()) returning id')).rows[0].id
 const {id}=await svc.create('p1',room,'ludo')
 await svc.join('p2',id);assert.equal((await svc.get('p1',id)).status,'lobby')
 await svc.join('p3',id)
 await query("UPDATE games SET turn_deadline=now()-interval '1 second' WHERE id=$1",[id])
 assert.equal((await svc.get('p2',id)).status,'playing')
 console.log('room countdown started 3 players OK')
}finally{await db.close()}
