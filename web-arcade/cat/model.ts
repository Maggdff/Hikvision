export type Action={type:'bet';item:number;amount:number}|{type:'betGroup';group:'veg'|'meat';amount:number}|{type:'clear'};
export interface Transport {subscribe(cb:(message:unknown)=>void):()=>void;action(a:Action&{roundId:number}):Promise<unknown>}
type Outcome={seq:number;item:number;delta:number};
type Table={roundId:number;phase:'betting'|'result';msLeft:number;serverTimeMs:number;items:{n:string;m:number}[];chips:number[];maxBet:number;myBets:number[];history:number[];last:Outcome|null;log:{round:number;item:number;delta:number}[];balance:number;bettors:number;hot:number|null;winners:{uid:string;payout:number}[]};
type Snap={uid:string;connected:boolean;state:Table};
const object=(x:unknown)=>{if(!x||typeof x!=='object'||Array.isArray(x))throw 0;return x as Record<string,unknown>};
const num=(x:unknown,max=Number.MAX_SAFE_INTEGER,min=0)=>{if(typeof x!=='number'||!Number.isSafeInteger(x)||x<min||x>max)throw 0;return x};
const signed=(x:unknown)=>num(x,Number.MAX_SAFE_INTEGER,Number.MIN_SAFE_INTEGER);
const text=(x:unknown,max=128)=>{if(typeof x!=='string'||!x||x.length>max)throw 0;return x};
const arr=(x:unknown,max:number)=>{if(!Array.isArray(x)||x.length>max)throw 0;return x as unknown[]};
function project(raw:unknown):Snap|null {try{
 const x=object(raw),i=object(x.identity),uid=text(i.uid),s=object(x.state),phase=s.phase;
 if(!['synthetic','account'].includes(String(i.mode))||typeof x.connected!=='boolean'||(phase!=='betting'&&phase!=='result'))return null;
 const items=arr(s.items,8).map(j=>{const y=object(j);return {n:text(y.n,32),m:num(y.m,1000,1)}});
 const chips=arr(s.chips,8).map(c=>num(c,100000,1)),myBets=arr(s.myBets,8).map(n=>num(n)),r=num(s.roundId),l=s.last==null?null:object(s.last);
 if(items.length!==8||!chips.length||myBets.length!==8||new Set(chips).size!==chips.length)return null;
 const last=l?{seq:num(l.seq,r),item:num(l.item,7),delta:signed(l.delta)}:null;
 return{uid,connected:x.connected,state:{roundId:r,phase,msLeft:num(s.msLeft,phase==='betting'?22000:8000),serverTimeMs:num(s.serverTimeMs),
 items,chips,maxBet:num(s.maxBet),myBets,balance:num(s.balance),bettors:num(s.bettors),hot:s.hot==null?null:num(s.hot,7),last,
 history:arr(s.history,10).map(j=>num(j,7)),log:arr(s.log,20).map(j=>{const y=object(j);return{round:num(y.round,r),item:num(y.item,7),delta:signed(y.delta)}}),
 winners:arr(s.winners,3).map(j=>{const y=object(j);return{uid:text(y.uid),payout:num(y.payout)}})}}
 }catch{return null}}
export class CatSession{
 snap:Snap|null=null;error=false;
 private t:Transport;private off:()=>void;private seenAt=0;private uid:string|null=null;private clock=-1;private round=-1;private phase:Table['phase']|null=null;
 private listeners=new Set<()=>void>();private alive=true;private change=0;
 private inflight:{after:number;done:boolean;round:number}|null=null;
 constructor(t:Transport){this.t=t;this.off=t.subscribe(raw=>this.accept(raw))}
 private accept(raw:unknown){
  if(!this.alive)return;
  const next=project(raw);
  if(!next||this.uid!==null&&this.uid!==next.uid){this.snap=null;this.notify();return}
  const b=next.state;
  if(b.roundId<this.round||b.serverTimeMs<this.clock||b.roundId===this.round&&this.phase==='result'&&b.phase==='betting')return;
  // The service can respond with two different authenticated projections stamped the same millisecond.
  const old=this.snap?.state;
  if(!old||JSON.stringify(old)!==JSON.stringify(b))this.change++;
  if(b.serverTimeMs>this.clock)this.seenAt=performance.now();
  this.uid=next.uid;this.clock=b.serverTimeMs;this.round=b.roundId;this.phase=b.phase;this.snap=next;
  this.release();this.notify()
 }
 private release(){if(this.inflight?.done&&this.change>this.inflight.after)this.inflight=null}
 private notify(){this.listeners.forEach(cb=>cb())}
 on(cb:()=>void){this.listeners.add(cb);cb();return()=>this.listeners.delete(cb)}
 now(){return this.snap?this.snap.state.serverTimeMs+Math.max(0,performance.now()-this.seenAt):Infinity}
 get pending(){return this.inflight!==null}
 allowed(a:Action,now=this.now()){
  const s=this.snap,b=s?.state;
  if(!this.alive||this.pending||!s?.connected||!b||b.phase!=='betting'||now>=b.serverTimeMs+b.msLeft)return false;
  const spend=b.myBets.reduce((a,n)=>a+n,0);
  if(a.type==='clear')return spend>0;
  if(a.type==='bet'){if(!Number.isSafeInteger(a.item)||a.item<0||a.item>=b.items.length)return false}
  else if(a.type!=='betGroup'||a.group!=='meat'&&a.group!=='veg')return false;
  if(!b.chips.includes(a.amount))return false;
  const added=(a.type==='betGroup'?4:1)*a.amount;
  // For the global table, the server's available balance is already debited.
  return added<=b.balance&&spend+added<=b.maxBet
 }
 async send(a:Action,now=this.now()){
  if(!this.allowed(a,now)||!this.snap)return false;
  const roundId=this.snap.state.roundId,flight={after:this.change,done:false,round:roundId};
  this.inflight=flight;this.error=false;this.notify();
  const safe=a.type==='bet'?{type:a.type,item:a.item,amount:a.amount,roundId}:a.type==='betGroup'?{type:a.type,group:a.group,amount:a.amount,roundId}:{type:a.type,roundId};
  try{await this.t.action(safe);if(this.alive){flight.done=true;this.release();this.notify()}return true}
  catch{if(this.alive&&this.inflight===flight){this.inflight=null;this.error=this.snap?.state.roundId===roundId;this.notify()}return false}
 }
 destroy(){this.alive=false;this.off();this.listeners.clear();this.snap=null;this.inflight=null}
}
