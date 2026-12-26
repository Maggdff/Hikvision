export type Kind='uno'|'domino';export type Color='R'|'Y'|'G'|'B';export type Side='left'|'right';
export type Card={c:Color|'W',v:string}; type Last={uid:string,kind:string};
export type UnoView={kind:'uno';players:{uid:string,cards:number}[];top:Card;color:Color;turnUid:string|null;dir:number;winnerUid:string|null;deckCount:number;you:null|{hand:Card[],drawn:boolean,playable:boolean[]};last:Last|null};
export type DominoView={kind:'domino';players:{uid:string,count:number}[];chain:string[];hand:{tile:string,sides:Side[]}[];canDraw:boolean;canPass:boolean;stockCount:number;turnUid:string|null;result:string|null};
export type Snap={viewerUid:string,connected:boolean,game:{id:string,kind:Kind,version:number,status:string,deadlineMs:number|null,serverTimeMs:number,winnerUid:string|null,board:UnoView|DominoView|null}};
export type Action={type:'draw'|'pass'}|{type:'play',card:number,color?:Color}|{type:'play',tile:string,side:Side};
export type Transport={subscribe(cb:(s:unknown)=>void):()=>void;action(a:Action&{version:number}):Promise<unknown>};
function obj(x:unknown):Record<string,unknown>{if(!x||typeof x!=='object'||Array.isArray(x))throw 0;return x as Record<string,unknown>}
function str(x:unknown,max=128):string{if(typeof x!=='string'||!x.length||x.length>max)throw 0;return x}
function num(x:unknown,max=Number.MAX_SAFE_INTEGER):number{if(typeof x!=='number'||!Number.isSafeInteger(x)||x<0||x>max)throw 0;return x}
function val<T extends string>(x:unknown,vs:readonly T[]):T{if(!vs.includes(x as T))throw 0;return x as T}
function list(x:unknown,max:number):unknown[]{if(!Array.isArray(x)||x.length>max)throw 0;return x}
function flag(x:unknown):boolean{if(typeof x!=='boolean')throw 0;return x}
const optional=(x:unknown)=>x==null?null:str(x);
const colors=['R','Y','G','B'] as const;
function card(x:unknown):Card{const b=obj(x),c=val(b.c,[...colors,'W'] as const),v=str(b.v,1);if(!(c==='W'?/^[WF]$/:/^[0-9RDS]$/).test(v))throw 0;return {c,v}}
function tile(x:unknown){const t=str(x,2);if(!/^[0-6]{2}$/.test(t))throw 0;return t}
function asUno(x:unknown):UnoView{const d=obj(x),p=d.you==null?null:obj(d.you),hand=p?list(p.hand,108).map(card):[],playable=p?list(p.playable,108).map(flag):[];if(hand.length!==playable.length)throw 0;return {kind:'uno',players:list(d.players,6).map(x=>({uid:str(obj(x).uid),cards:num(obj(x).cards,108)})),top:card(d.top),color:val(d.color,colors),turnUid:optional(d.turnUid),dir:d.dir===-1?-1:1,winnerUid:optional(d.winnerUid),deckCount:num(d.deckCount,108),you:p?{hand,playable,drawn:flag(p.drawn)}:null,last:d.last==null?null:{uid:str(obj(d.last).uid),kind:str(obj(d.last).kind,8)}}}
function asDomino(x:unknown):DominoView{const d=obj(x);return {kind:'domino',players:list(d.players,4).map(x=>({uid:str(obj(x).uid),count:num(obj(x).count,28)})),chain:list(d.chain,28).map(tile),hand:list(d.hand,28).map(x=>({tile:tile(obj(x).tile),sides:list(obj(x).sides,2).map(y=>val(y,['left','right'] as const))})),canDraw:flag(d.canDraw),canPass:flag(d.canPass),stockCount:num(d.stockCount,28),turnUid:optional(d.turnUid),result:d.result==null?null:val(d.result,['empty','blocked'])}}
export function project(kind:Kind,raw:unknown):Snap|null{try{const x=obj(raw),g=obj(x.game),uid=str(x.viewerUid),status=val(g.status,['lobby','playing','finished','cancelled']);if(g.kind!==kind)throw 0;const b=g.board==null?null:kind==='uno'?asUno(g.board):asDomino(g.board);if(status==='playing'&&!b)throw 0;if(b&&!b.players.some(p=>p.uid===uid)){if(b.kind==='uno')b.you=null;else b.hand=[]}return {connected:flag(x.connected),viewerUid:uid,game:{id:str(g.id),kind,status,version:num(g.version),serverTimeMs:num(g.serverTimeMs),deadlineMs:g.deadlineMs==null?null:num(g.deadlineMs),winnerUid:optional(g.winnerUid),board:b}}}catch{return null}}
export class GameSession{
 readonly kind:Kind;private transport:Transport;private unsubscribe:()=>void;private alive=true;private lock:number|null=null;private fixed:{id:string,uid:string}|null=null;private high=-1;private stamp=-1;private listeners=new Set<()=>void>();snap:Snap|null=null;error=false;private seenAt=0;
 constructor(kind:Kind,transport:Transport){this.kind=kind;this.transport=transport;this.unsubscribe=transport.subscribe(x=>this.accept(x))}
 on(fn:()=>void){this.listeners.add(fn);fn();return ()=>this.listeners.delete(fn)}
 private notify(){this.listeners.forEach(fn=>fn())}
 now(){return this.snap?this.snap.game.serverTimeMs+Math.max(0,performance.now()-this.seenAt):Infinity}
 private accept(x:unknown){if(!this.alive)return;const next=project(this.kind,x);if(!next||(this.fixed&&(this.fixed.id!==next.game.id||this.fixed.uid!==next.viewerUid))){this.snap=null;this.lock=null;this.notify();return}
   this.fixed??={id:next.game.id,uid:next.viewerUid};
   if(next.game.version<this.high||next.game.version===this.high&&next.game.serverTimeMs<this.stamp)return;
   if(next.game.version>this.high){this.lock=null;this.error=false}
   if(!next.connected)this.lock=null;
   this.seenAt=performance.now();this.high=next.game.version;this.stamp=next.game.serverTimeMs;this.snap=next;this.notify()}
 get pending(){return this.lock!==null}
 allowed(a:Action,now=this.now()):boolean{
   const s=this.snap,g=s?.game,b=g?.board;if(!this.alive||this.pending||!s?.connected||!g||g.status!=='playing'||g.deadlineMs==null||!(now<g.deadlineMs)||!b||b.turnUid!==s.viewerUid||!b.players.some(x=>x.uid===s.viewerUid))return false;
   if(b.kind==='domino'){if(a.type==='draw')return b.canDraw;if(a.type==='pass')return b.canPass;return 'tile'in a&&b.hand.some(x=>x.tile===a.tile&&x.sides.includes(a.side))}
   const me=b.you;if(!me)return false;
   if(a.type==='draw')return !me.drawn;if(a.type==='pass')return me.drawn;
   if(!('card'in a))return false;const i=a.card,c=me.hand[i];
   return Number.isSafeInteger(i)&&!!c&&me.playable[i]===true&&(!me.drawn||i===me.hand.length-1)&&(c.c==='W'?colors.includes(a.color as Color):a.color===undefined)
 }
 async send(a:Action,now=this.now()):Promise<boolean>{
   if(!this.allowed(a,now)||!this.snap)return false;
   const version=this.snap.game.version;
   const safe:Action=a.type==='play'?('card'in a?{type:'play',card:a.card,...(a.color?{color:a.color}:{})}:{type:'play',tile:a.tile,side:a.side}):{type:a.type};
   this.lock=version;this.error=false;this.notify();
   try{await this.transport.action({...safe,version});return true}catch{if(this.alive&&this.lock===version){this.lock=null;this.error=true;this.notify()}return false}
 }
 destroy(){this.alive=false;this.unsubscribe();this.listeners.clear();this.snap=null;this.lock=null}
}
