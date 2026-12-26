import { GameSession,type Transport,type Kind,type Action,type Color,type Card,type Side } from './model';
import {stage,inks,symbols} from './stage';
import './style.css';
const names:Record<string,string>={R:'أحمر',G:'أخضر',Y:'أصفر',B:'أزرق'};
const nums=['صفر','1','2','3','4','5','6','7','8','9'];
const cardName=(x:Card)=>(names[x.c]??'جوكر')+' '+({S:'تخطّي',R:'عكس',D:'سحب ورقتين',W:'تغيير اللون',F:'سحب أربع أوراق'}[x.v]??nums[+x.v]??'');
function el<T extends keyof HTMLElementTagNameMap>(tag:T,cls='',text=''){const e=document.createElement(tag);e.className=cls;e.textContent=text;return e}
const pipIndices=[[],[4],[0,8],[0,4,8],[0,2,6,8],[0,2,4,6,8],[0,2,3,5,6,8]];
function tileFace(t:string){const node=el('span','dv-tile');node.dir='ltr';for(const d of t){const half=el('span','dv-half');for(let i=0;i<9;i++)half.append(el('i',pipIndices[+d]!.includes(i)?'ink':''));node.append(half)}return node}
function cardFace(v:Card){const div=el('span','uc-card'+(v.c==='W'?' wild':''));div.style.setProperty('--ink',inks[v.c]!);const symbol=symbols[v.v]??v.v;div.dir='ltr';div.append(el('small','first',symbol),el('em','',symbol),el('small','last',symbol));return div}
function ctl(label:string,fn:()=>void,cls='',disabled=false){const b=el('button',cls,label);b.type='button';b.disabled=disabled;b.setAttribute('aria-label',label);b.onclick=fn;return b}
export function installGame(kind:Kind,transport:Transport,mount:HTMLElement){
 if(kind!=='uno'&&kind!=='domino')throw Error('unsupported_kind');
 const title=kind==='uno'?'أونو':'دومينو',session=new GameSession(kind,transport),frame=el('article','vu-cards '+kind);frame.dir='rtl';
 const hdr=el('header','cg-head'),brand=el('div');brand.append(el('small','cg-kicker','VOICEUP  /  TABLE CLUB'),el('h1','',title));const clock=el('b','cg-clock','—');clock.dir='ltr';hdr.append(brand,clock);
 const row=el('ul','cg-players'),arena=el('section','cg-arena'),canvas=el('div','cg-canvas'),turn=el('h2','cg-turn','بانتظار اتصال اللعبة'),meta=el('div','cg-meta'),boardReadout=el('p','cg-reader');
 boardReadout.setAttribute('aria-live','polite');arena.append(canvas,turn,meta,boardReadout);
 const box=el('section','cg-handbox'),handtitle=el('h2','cg-heading',kind==='uno'?'أوراقك':'أحجارك'),hand=el('div','cg-hand'),actions=el('div','cg-actions'),choice=el('div','cg-choice'),error=el('div','cg-error');error.setAttribute('role','alert');box.append(handtitle,hand,actions,choice,error);
 frame.append(hdr,row,arena,box);mount.replaceChildren(frame);const art=stage(canvas);
 let pick:{idx:number,version:number}|null=null,prev='',prevArt='',dead=false;let sound:HTMLAudioElement|undefined;
 const play=(a:Action)=>{pick=null;void session.send(a).then(ok=>{if(!dead&&ok&&kind==='domino'&&(a.type==='draw'||a.type==='pass')){try{sound?.pause();sound=new Audio(new URL('./assets/domino_'+a.type+'.mp3',document.baseURI).href);sound.volume=.35;void sound.play().catch(()=>{})}catch{/* audio disabled */}}});};
 function show(){if(dead)return;const s=session.snap,g=s?.game,b=g?.board,now=session.now(),ttl=g?.deadlineMs==null?null:Math.max(0,Math.ceil((g.deadlineMs-now)/1000));
 clock.textContent=ttl===null?'—':Math.floor(ttl/60)+':'+String(ttl%60).padStart(2,'0');clock.setAttribute('aria-label','الوقت المتبقي '+clock.textContent);
 const sig=JSON.stringify([g?.id,g?.version,g?.status,s?.connected,pick?.idx,session.pending,session.error,ttl===0]);
 if(prev===sig)return;prev=sig;if(pick&&pick.version!==g?.version)pick=null;row.replaceChildren();hand.replaceChildren();actions.replaceChildren();choice.replaceChildren();
 error.textContent=session.error?'تعذّر تأكيد الحركة. راجع دورك ثم حاول مجددًا.':'';
 const players=b?.players??[],isPlayer=players.some(p=>p.uid===s?.viewerUid);
 const who=(uid:string|null|undefined)=>uid===s?.viewerUid?'أنت':'اللاعب '+(1+players.findIndex(p=>p.uid===uid));
 players.forEach((p,i)=>{const item=el('li',p.uid===b?.turnUid?'active':'');item.append(el('span','seat',String(i+1)),el('span','',who(p.uid)),el('b','','cards'in p?String(p.cards):String(p.count)));row.append(item)});
 art.paint(b??null);
 if(!b||!s||!g){turn.textContent=g?.status==='lobby'?'بانتظار بدء المضيف':g?.status==='cancelled'?'أُغلقت الطاولة':'بانتظار اتصال اللعبة';meta.textContent='';boardReadout.textContent='';return}
 const active=s.connected&&g.status==='playing'&&b.turnUid===s.viewerUid&&!session.pending&&ttl!==0;
 turn.textContent=!s.connected?'انقطع الاتصال':g.status==='finished'?(g.winnerUid===null?'انتهت الجولة بتعادل':g.winnerUid===s.viewerUid?'فزت بالجولة':'الفائز: '+who(g.winnerUid)):g.status==='cancelled'?'أُغلقت الطاولة':g.status==='playing'?(b.turnUid===s.viewerUid?'دورك الآن':'دور '+who(b.turnUid)):'بانتظار البدء';
 handtitle.textContent=!isPlayer?'أنت تشاهد الجولة':kind==='uno'?'أوراقك':'أحجارك';
 if(b.kind==='uno'){
  meta.textContent='لون اللعب: '+names[b.color]+'  ·  الرزمة: '+b.deckCount+'  ·  '+(b.dir===1?'↻':'↺');boardReadout.textContent='الورقة المكشوفة '+cardName(b.top);
  b.you?.hand.forEach((v,i)=>{const wild=v.c==='W',probe:Action=wild?{type:'play',card:i,color:'R'}:{type:'play',card:i};const key=ctl(cardName(v),()=>{if(wild){pick={idx:i,version:g.version};prev='';show()}else play(probe)},'hand-item',!active||!session.allowed(probe));key.dataset.index=String(i);key.replaceChildren(cardFace(v));hand.append(key)});
  if(pick&&b.you?.hand[pick.idx]?.c==='W'&&active){choice.append(el('b','','اختر لون اللعب'));for(const color of ['R','Y','G','B'] as Color[]){const chip=ctl(names[color]!,()=>{if(pick)play({type:'play',card:pick.idx,color})},'cg-color');chip.style.setProperty('--ink',inks[color]!);chip.dataset.color=color;choice.append(chip)}choice.append(ctl('إلغاء',()=>{pick=null;prev='';show()}))}
  if(isPlayer&&g.status==='playing'){const a:Action=b.you?.drawn?{type:'pass'}:{type:'draw'};actions.append(ctl(a.type==='draw'?'اسحب ورقة':'مرّر الدور',()=>play(a),'cg-main',!session.allowed(a)))}
 }else{
  meta.textContent='أحجار السحب: '+b.stockCount+'  ·  '+(b.result==='blocked'?'أُغلقت السلسلة':b.chain.length?'السلسلة: '+b.chain.length:'ضع الحجر الأول');boardReadout.textContent='سلسلة الأحجار: '+b.chain.join('، ');
  b.hand.forEach((v,i)=>{const key=ctl('حجر '+v.tile[0]+' و'+v.tile[1],()=>{if(v.sides.length===1)play({type:'play',tile:v.tile,side:v.sides[0]!});else{pick={idx:i,version:g.version};prev='';show()}},'hand-item dom',!active||!v.sides.length);key.dataset.tile=v.tile;key.replaceChildren(tileFace(v.tile));hand.append(key)});
  if(pick&&b.hand[pick.idx]&&active){const v=b.hand[pick.idx]!;choice.append(el('b','','اختر طرف السلسلة'));for(const side of v.sides){const sidebutton=ctl(side==='left'?'الطرف الأيسر':'الطرف الأيمن',()=>play({type:'play',tile:v.tile,side}),'cg-side');sidebutton.dataset.side=side;choice.append(sidebutton)}choice.append(ctl('إلغاء',()=>{pick=null;prev='';show()}))}
  if(b.canDraw||b.canPass){const a:Action=b.canDraw?{type:'draw'}:{type:'pass'};actions.append(ctl(a.type==='draw'?'اسحب حجرًا':'مرّر الدور',()=>play(a),'cg-main',!session.allowed(a)))}
 }
 const artKey=g.id+':'+g.version;if(prevArt&&prevArt!==artKey&&s.connected&&!matchMedia('(prefers-reduced-motion: reduce)').matches)canvas.animate([{opacity:.75,transform:'translateY(-2px)'},{opacity:1,transform:'none'}],{duration:210});prevArt=artKey
 }
 const off=session.on(show),timer=setInterval(show,250);return {destroy(){dead=true;off();clearInterval(timer);session.destroy();art.destroy();sound?.pause();frame.remove()}}
}
