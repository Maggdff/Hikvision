import type pg from 'pg';
import {badRequest, conflict, paymentRequired, tooManyRequests} from '../errors.js';
import {advance,shoot,type Field} from './flight.js';
type Seat={uid:string,name:string,last:number,fire:number,score:number}
type Arena=Field & {p:(Seat|null)[],fx:object[],sequence:number}
export class Hunters {
 constructor(private pool:pg.Pool){}
 async play(uid:string,input:unknown,request?:unknown){
 const shot=input!==undefined
 const {x,y,at,room}= (input||{}) as Record<string,number>
 if(shot&&(typeof request!=='string'||!/^[a-f0-9-]{36}$/.test(request)||![x,y,at,room].every(Number.isFinite)||x!<0||x!>390||y!<45||y!>590))throw badRequest('invalid_shot')
 const c=await this.pool.connect()
 try{
 await c.query('BEGIN')
 await c.query('SELECT pg_advisory_xact_lock(70012)')
 const now=Number((await c.query('SELECT floor(extract(epoch from clock_timestamp())*1000) AS ms')).rows[0].ms)
 const rows=(await c.query('SELECT id,state FROM hunter_arenas WHERE touched>$1 ORDER BY id',[now-15000])).rows
 const occupied=(p:Seat|null)=>p&&now-p.last<15000
 const existing=rows.find(r=>r.state.p.some((p:Seat|null)=>occupied(p)&&p?.uid===uid))
 let row=existing??rows.find(r=>r.state.p.some((p:Seat|null)=>!occupied(p)))
 if(shot&&(!existing||Number(existing.id)!==room))throw conflict('refresh_arena')
 if(!row){
 row=(await c.query("INSERT INTO hunter_arenas(touched) VALUES($1) RETURNING id",[now])).rows[0]
 await c.query('DELETE FROM hunter_arenas WHERE touched<=$1',[now-15000])
 }
 const state:Arena=row.state??{p:[null,null,null,null],d:[],k:0,serial:0,boss:false,fx:[],sequence:0}
 state.p=state.p.map(p=>occupied(p)?p:null)
 let me=state.p.findIndex(p=>p?.uid===uid)
 if(me===-1){
 me=state.p.indexOf(null)
 const account=(await c.query('SELECT display_name FROM console_accounts WHERE uid=$1',[uid])).rows[0]
 state.p[me]={uid,name:account?.display_name?.trim()?.slice(0,24)||'صياد '+(me+1),last:now,fire:0,score:0}
 }
 const p=state.p[me]!
 p.last=now
 advance(state,now)
 const code='wallet:'+uid
 const wallet=(await c.query("SELECT id FROM ledger_accounts WHERE code=$1 AND currency='COIN'"+(shot?' FOR UPDATE':''),[code])).rows[0]?.id
 let balance=wallet?Number((await c.query("SELECT floor(COALESCE(SUM(CASE direction WHEN 'credit' THEN amount ELSE -amount END),0)) AS n FROM ledger_entries WHERE account_id=$1",[wallet])).rows[0].n):0
 if(shot){
 const key='hunt:'+wallet+':'+request
 const duplicate=wallet&&(await c.query('SELECT 1 FROM ledger_transactions WHERE idempotency_key=$1',[key])).rowCount
 if(!duplicate){
 if(!wallet||balance<1)throw paymentRequired('insufficient_balance')
 if(at!<now-850||at!>now+100)throw conflict('stale_shot')
 if(now-p.fire<190)throw tooManyRequests('wait')
 const result=shoot(state,x!,y!,Math.min(now,at!),now)
 const house=(await c.query("SELECT id FROM ledger_accounts WHERE code='platform:games' AND currency='COIN'")).rows[0].id
 const move=async(id:string,from:string,to:string,n:number)=>{
 const tx=(await c.query("INSERT INTO ledger_transactions(idempotency_key,type,metadata) VALUES($1,'game_round',$2) RETURNING id",[id,{slug:'dragon-hunters',room,request,hit:result.hit,reward:result.reward}])).rows[0].id
 await c.query("INSERT INTO ledger_entries(transaction_id,account_id,direction,amount) VALUES($1,$2,'debit',$4),($1,$3,'credit',$4)",[tx,from,to,n])
 }
 await move(key,wallet,house,1)
 if(result.reward)await move(key+':reward',house,wallet,result.reward)
 balance+=result.reward-1;p.score+=result.reward;p.fire=now
 state.fx.push({id:++state.sequence,i:me,w:0,x,y,hits:result.hit?[[x,y,result.reward*5||1]]:[]})
 state.fx=state.fx.slice(-12)
 }
 }
 await c.query('UPDATE hunter_arenas SET state=$1,touched=$2 WHERE id=$3',[state,now,row.id])
 await c.query('COMMIT')
 return {...state,phase:'play',now,me,room:Number(row.id),p:state.p.map((q,i)=>q&&({name:q.name,l:1,score:q.score,...(i===me?{balance}:{})}))}
 }catch(e){await c.query('ROLLBACK');throw e}finally{c.release()}
 }
}
