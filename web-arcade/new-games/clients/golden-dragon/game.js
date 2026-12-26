import { TREASURES, STAKES, LABELS, COLORS, acceptSnapshot, validState, choreography, roundReadout } from './timeline.js';
import { createCourt } from './scene.js';
import { mountImperialPalace } from './palace-depth.js';
import { createDragonAudio } from './audio/dragon-audio.js';
const $=(id)=>document.getElementById(id);
const reduce=matchMedia('(prefers-reduced-motion: reduce)');
const fmt=new Intl.NumberFormat('en-US'),nr=x=>fmt.format(x);
const audio=createDragonAudio(), pref='golden-dragon.stake';
let soundArmed=false;
function unlock(){if(!soundArmed){soundArmed=true;audio.unlock();}}
let points=10, state=null, lastAt=-Infinity, estimated=-Infinity, socket=null, retry=null, polling=null, generation=0, connected=false;
let court=null, layout=null, visualReady=false, exited=false, graphicsFailed=false, refillPending=false;
let nextFetch=0, reported='', histKey=null, lastCue='', lastRoundGlow='', renderedResultRound=null;
const pending=new Map(),fruitBtns=new Map(),stakeBtns=new Map();
let notice='',noticeUntil=0;
function note(s){notice=s;noticeUntil=performance.now()+2300;paint();}
try{const v=Number(localStorage.getItem(pref));if(STAKES.includes(v))points=v;}catch{}
function clock(){return estimated+(performance.now()-lastAt);}
function networkFresh(){return connected&&navigator.onLine!==false&&performance.now()-lastAt<12000;}
function currentMode(){return roundReadout(state?.round,clock(),networkFresh()).mode;}
function planSync(normalMs){
 const r=state?.round,t=clock();
 const boundary=r?.phase==='open'?r.closesAt:r?.endsAt;
 const wait=currentMode()==='waiting'?625:Number.isFinite(boundary)&&Number.isFinite(t)?Math.max(175,boundary-t+120):normalMs;
 nextFetch=performance.now()+Math.min(normalMs,wait);
}
function setConnection(value){
 connected=value;document.documentElement.dataset.connection=value?'online':'offline';
}
for(const id of TREASURES){
 const b=document.createElement('button');b.type='button';b.className='treasure-target';b.dataset.treasure=id;b.disabled=true;
 b.setAttribute('aria-label',LABELS[id]);
 b.setAttribute('aria-pressed','false');
 b.style.setProperty('--treasure-color','#'+COLORS[id].toString(16).padStart(6,'0'));
 const art=document.createElement('img');art.className='treasure-art';art.src=artURL(id);art.alt='';art.draggable=false;
 const multiplier=document.createElement('b');multiplier.className='multiplier';multiplier.dir='ltr';
 const label=document.createElement('span');label.className='treasure-name';label.textContent=LABELS[id];
 const pick=document.createElement('span');pick.className='target-label';pick.setAttribute('aria-hidden','true');
 b.append(art,multiplier,label,pick);
 b.addEventListener('pointerdown',unlock);
 b.addEventListener('keydown',e=>{if((e.key===' '||e.key==='Enter')&&e.repeat)e.preventDefault();});
 b.addEventListener('click',()=>{unlock();void enter(id);});
 $('treasure-layer').append(b);fruitBtns.set(id,b);
}
for(const v of STAKES){
 const b=document.createElement('button');b.type='button';b.dataset.points=String(v);b.textContent=nr(v);b.disabled=true;
 b.setAttribute('aria-label',nr(v)+' نقطة مجانية');
 b.addEventListener('click',()=>{
   unlock();points=v;try{localStorage.setItem(pref,String(v));}catch{}
   audio.play('select');paint();
 });
 $('values').append(b);stakeBtns.set(v,b);
}
function artURL(id){return new URL('./art/'+id+'.webp',import.meta.url).href;}
function positions(values){layout=values;}
const boxes=new Map();
function measureTargets(){
 const box=$('court-canvas').getBoundingClientRect();
 for(const [id,b] of fruitBtns){const r=b.getBoundingClientRect();boxes.set(id,{x:(r.left+r.width/2-box.left)/Math.max(1,box.width),y:(r.top+r.height*.38-box.top)/Math.max(1,box.height),clientX:r.left+r.width/2,clientY:r.top+r.height*.38});}
 positions(Object.fromEntries(boxes));
}
new ResizeObserver(measureTargets).observe($('game-screen'));
window.addEventListener('scroll',measureTargets,{passive:true});
function soundButtons(){
 for(const kind of ['music','effects']){
  const b=$(kind),muted=audio.isMuted(kind);
  b.setAttribute('aria-pressed',String(muted));
  b.setAttribute('aria-label',(muted?'تشغيل ':'كتم ')+(kind==='music'?'الموسيقى':'المؤثرات'));
  b.dataset.muted=String(muted);
 }
}
for(const kind of ['music','effects'])$(kind).addEventListener('click',()=>{
 audio.setMuted(kind,!audio.isMuted(kind));unlock();soundButtons();
});
soundButtons();
function available(){
 if(!state)return 0;
 return state.player.balance-[...pending.values()].reduce((sum,p)=>sum+p.points,0);
}
function canEnter(){
 return !exited&&visualReady&&currentMode()==='open'&&!refillPending&&available()>=points;
}
function entryId(){return Array.from(crypto.getRandomValues(new Uint8Array(16)),x=>x.toString(16).padStart(2,'0')).join('');}
async function request(path,body){
 const sent=performance.now(),controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),12000);
 try{
  const r=await fetch(path,{credentials:'same-origin',cache:'no-store',signal:controller.signal,
    ...(body?{method:'POST',body:JSON.stringify(body),headers:{'Content-Type':'application/json'}}:{})});
  let p=null;try{p=await r.json();}catch{}
  return {ok:r.ok,data:p,rtt:performance.now()-sent};
 }catch{return {ok:false,data:null,rtt:0};}finally{clearTimeout(timeout);}
}
function accept(payload,rtt=0){
 const next=payload?.state??payload;
 if(!validState(next)||!acceptSnapshot(state,next,connected))return false;
 if(state?.round.id!==next.round.id){pending.clear();histKey=null;}
 state=next;lastAt=performance.now();estimated=next.serverNow+Math.min(rtt*.5,250);
 setConnection(true);planSync(socket?.readyState===1?4700:1300);paint();return true;
}
async function sync(){
 if(polling||navigator.onLine===false)return;
 const epoch=generation;
 polling=request('/api/session');
 const result=await polling;polling=null;
 if(epoch!==generation)return;
 if(result.ok&&validState(result.data)){
  accept(result.data,result.rtt);
  planSync(socket?.readyState===1?4600:1050);bindSocket();
 }else{
  setConnection(false);nextFetch=performance.now()+1150;paint();
 }
}
function bindSocket(){
 if(generation<0||socket||retry||navigator.onLine===false)return;
 const u=new URL('/ws',location.href);u.protocol=u.protocol==='https:'?'wss:':'ws:';
 const ws=new WebSocket(u);socket=ws;
 ws.addEventListener('message',event=>{
  if(ws!==socket)return;
  let p;try{p=JSON.parse(event.data);}catch{return;}
  if(p.type==='state')accept(p.state);
 });
 ws.addEventListener('close',()=>{
  if(ws!==socket)return;
  socket=null;setConnection(false);nextFetch=0;paint();
  retry=setTimeout(()=>{retry=null;void sync();},650);
 });
}
function resetNetwork(){
 generation++;if(retry){clearTimeout(retry);retry=null;}
 const previous=socket;socket=null;previous?.close();
 nextFetch=0;setConnection(false);paint();
}
window.addEventListener('online',()=>{resetNetwork();void sync();});
window.addEventListener('offline',resetNetwork);
document.addEventListener('visibilitychange',()=>{
 audio.setAway(exited||document.hidden);
 if(!document.hidden)void sync();
});
const denials={
 round_closed:'انتهى وقت الاختيار لهذه الجولة.',
 session_required:'انقطع اتصال الجلسة. جارٍ التحقق من الرصيد.',
 insufficient_balance:'النقاط المتاحة أقل من القيمة المختارة.',
 already_entered:'سُجّل هذا الكنز مسبقًا في الجولة.',
 entry_limit:'بلغت حد الاختيارات.',
 refill_unavailable:'يمكن طلب نقاط مجانية عندما ينخفض رصيدك.',
};
async function enter(id){
 if(!canEnter())return;
 const roundId=state.round.id;
 const command={roundId,fruit:id,points,tapId:entryId()};
 pending.set(command.tapId,command);paint();
 const epoch=generation;
 const resp=await request('/api/enter',command);
 if(state?.round.id!==roundId)return;
 if(resp.ok&&validState(resp.data?.state)){
   pending.delete(command.tapId);
   if(epoch===generation)accept(resp.data,resp.rtt);
   else void sync();
   audio.play('commit');paint();return;
 }
 if(resp.data?.error){
   pending.delete(command.tapId);note(denials[resp.data.error]||'لم يقبل السيرفر هذه الضغطة.');
 }else{
   setConnection(false);note('التأكيد غير متاح. ننتظر حالة السيرفر، ولن تُعاد الضغطة تلقائيًا.');
 }
 nextFetch=0;void sync();
}
$('refill').addEventListener('click',async()=>{
 if(refillPending||currentMode()!=='open'||pending.size||state.player.balance>=10)return;
 unlock();refillPending=true;paint();
 const reply=await request('/api/refill',{});refillPending=false;
 if(reply.ok){accept(reply.data,reply.rtt);audio.play('select');note('أضيفت نقاط مجانية إلى رصيدك.');}
 else {note(denials[reply.data?.error]||'تعذّر التحقق من الرصيد.');nextFetch=0;}
});
function exit(away){
 exited=away;$('game-screen').hidden=away;$('exit-screen').hidden=!away;
 audio.setAway(away||document.hidden);
 if(away)$('exit-return').focus();else {$('exit').focus();void sync();}
 paint();
}
$('exit').addEventListener('click',()=>exit(true));
$('exit-return').addEventListener('click',()=>exit(false));
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&exited)exit(false);});
function showHistory(seq){
 if(!state)return;
 const rows=state.history.filter(row=>row.roundId!==state.round.id||seq.winner||renderedResultRound===state.round.id);
 const k=rows.map(x=>x.roundId+':'+x.outcome).join(',');
 if(k===histKey)return;histKey=k;
 $('history').replaceChildren();
 if(!rows.length){const li=document.createElement('li');li.textContent='لا توجد نتائج بعد';$('history').append(li);return;}
 for(const x of rows.slice(0,10)){
   const li=document.createElement('li'),b=document.createElement('button'),icon=document.createElement('span');
   b.type='button';b.className='history-seal';b.dataset.outcome=x.outcome;b.value=String(x.roundId);
   b.style.setProperty('--treasure-color','#'+COLORS[x.outcome].toString(16).padStart(6,'0'));
   b.setAttribute('aria-label','الجولة '+nr(x.roundId)+': '+LABELS[x.outcome]);
   icon.className='history-icon';icon.setAttribute('aria-hidden','true');
   const art=document.createElement('img');art.src=artURL(x.outcome);art.alt='';icon.append(art);b.append(icon);
   b.addEventListener('click',()=>{
    const personal=state.player.history.find(r=>r.roundId===x.roundId);
    const n=$('history-detail');n.hidden=false;
    n.textContent='الجولة '+nr(x.roundId)+' · '+LABELS[x.outcome]+(personal?' · صافي نقاطك: '+nr(personal.delta):'');
   });
   li.append(b);$('history').append(li);
 }
}
function status(s){
 if(reported===s)return;
 reported=s;$('status').textContent=s;
}
function attr(el,name,value){if(el.getAttribute(name)!==value)el.setAttribute(name,value);}
function display(el,value){if(el.textContent!==value)el.textContent=value;}
function paint(){
 const fresh=networkFresh(), p=state?.player,r=state?.round,t=clock();
 const {mode,text,hint}=roundReadout(r,t,fresh);
 const seq=choreography(mode==='reveal'?r:null,t,reduce.matches);
 if(!fresh&&connected&&performance.now()-lastAt>=12000)setConnection(false);
 document.documentElement.dataset.mode=mode;
 display($('timer'),text);
 display($('timer-caption'),hint);
 display($('round'),r?nr(r.id):'—');display($('balance'),p?nr(p.balance):'—');
 display($('today'),p?(p.dailyNet>0?'+':'')+nr(p.dailyNet):'—');
 display($('winner-name'),seq.winner?LABELS[seq.winner]:'—');
 const availableNow=available(), canPick=!exited&&visualReady&&mode==='open'&&!refillPending&&availableNow>=points;
 const assigned=new Map((p?.entries??[]).map(x=>[x.fruit,x.points]));
 for(const [id,b] of fruitBtns){
   const value=assigned.get(id);
   b.disabled=!canPick;attr(b,'aria-pressed',String(Boolean(value)));
   attr(b,'data-winner',String(seq.winner===id));b.classList.toggle('winner',seq.winner===id);
   attr(b,'data-picked',String(Boolean(value)));
   attr(b,'aria-label',LABELS[id]+(value?'، '+nr(value)+' نقطة':''));
   display(b.querySelector('.target-label'),value?nr(value):'0');
   const multiple=r?.multipliers?.[id];display(b.querySelector('.multiplier'),multiple?'x'+nr(multiple):'');
 }
 for(const [v,b] of stakeBtns){
  b.disabled=!visualReady||!fresh||exited;b.setAttribute('aria-pressed',String(v===points));
 }
 $('refill').hidden=!(mode==='open'&&p.balance<10&&!assigned.size);
 $('refill').disabled=refillPending||pending.size>0;
 if(exited||graphicsFailed)status(graphicsFailed?'تعذّر تحميل صورة التنين. أعد فتح الصفحة للمحاولة.':'');
 else if(!fresh)status('جارٍ الاتصال بالسيرفر. الاختيار متوقف مؤقتًا.');
 else if(!visualReady)status('جارٍ تجهيز التنين والكنوز…');
 else if(noticeUntil>performance.now())status(notice);
 else if(seq.winner)status('الكنز الفائز: '+LABELS[seq.winner]);
 else if(mode==='open')status(available()>=points?'اضغط الكنز لإضافة '+nr(points)+' نقطة.':'النقاط المتاحة لا تكفي للقيمة المختارة.');
 else if(mode==='waiting')status('بانتظار نتيجة السيرفر…');
 else status('التنين يكشف الكنز…');
 if(!exited&&fresh&&r&&mode==='reveal'){
   const cue=r.id+':'+seq.phase;
   if(lastCue!==cue){
     lastCue=cue;
     if(seq.phase==='orbit')audio.play('tick');
     if(seq.phase==='fire'){audio.play('fire');setTimeout(()=>{if(!exited&&state?.round.id===r.id)audio.play('thunder');},220);}
     if(seq.phase==='settled'&&lastRoundGlow!==String(r.id)){
       lastRoundGlow=String(r.id);
       const me=p.history.find(x=>x.roundId===r.id);if(me)audio.play(me.won?'win':'miss');
     }
   }
 }
 if(seq.winner||(r?.phase==='reveal'&&fresh&&t>=r.endsAt))renderedResultRound=r.id;
 showHistory(seq);
 court?.update(mode==='reveal'&&!exited?r:null,clock,reduce.matches,!exited);
}
window.goldenDragonDebug=()=>{
 const stats=court?.stats()??{loaded:false,ready:false,webgl:false};
 return {...stats,phase:stats.phase||currentMode(),winner:state?.round?.outcome??null,round:state?.round?.id??null,
  ready:Boolean(visualReady&&stats.ready),selected:state?.player?.entries?.map(x=>({...x}))??[],online:networkFresh(),timerMode:currentMode(),positions:layout??{}};
};
const canvas=$('court-canvas');
let vfx=null,palace=null;
const palaceRoot=document.querySelector('.sanctum');
const artBase='./art/palace-v08/';
let palaceBox=palaceRoot?.getBoundingClientRect();
new ResizeObserver(()=>{palaceBox=palaceRoot?.getBoundingClientRect()}).observe(palaceRoot);
window.addEventListener('scroll',()=>{palaceBox=palaceRoot?.getBoundingClientRect()},{passive:true});
void mountImperialPalace({root:palaceRoot,base:artBase+'palace-base.webp',
  fog:{url:artBase+'palace-fog.webp',rect:[0,0,1,1],opacity:.16},
  near:[{url:artBase+'palace-lantern.webp',rect:[.1355,.264,.075,.1583],opacity:.77,sway:1.45,phase:.15,pivot:[.5,.036]},{url:artBase+'palace-lantern.webp',rect:[.7895,.264,.075,.1583],opacity:.77,sway:1.36,phase:2.9,pivot:[.5,.036]}],
  lamps:[{x:.0548,y:.2995,w:.14},{x:.948,y:.2995,w:.14},{x:.303,y:.4182,w:.043},{x:.694,y:.418,w:.043}],
}).then(p=>{palace=p;}).catch(()=>{});

import('./imperial-vfx.js').then(m=>{vfx=m.createImperialVFX($('imperial-fx'));}).catch(()=>{});
measureTargets();
setInterval(()=>{paint();if(performance.now()>=nextFetch)void sync();},165);
void sync();
createCourt(canvas,{target:id=>boxes.get(id),frame:(shot)=>{
  const g=shot.id?boxes.get(shot.id):null;
  if(palace&&palaceBox?.width&&shot.ambient&&!shot.reduce){
    const light=shot.fire>.04?shot.mouth:shot.orb;
    if(light)palace.setEffect({x:(light.x-palaceBox.left)/palaceBox.width,y:(light.y-palaceBox.top)/(palaceBox.width*1.776),gain:shot.fire>.04?shot.fire:.16});
  }
  vfx?.render({time:shot.time,mouth:shot.mouth,orb:shot.orb,tail:shot.tail,spine:shot.spine,eyes:shot.eyes,ground:shot.ground,target:g?{x:g.clientX,y:g.clientY}:null,fire:shot.fire,reduce:shot.reduce,ambient:shot.ambient,quality:shot.low?'low':'high'});
 },lost:()=>{visualReady=false;graphicsFailed=true;paint();},
 restored:()=>{visualReady=true;graphicsFailed=false;paint();}}).then(x=>{court=x;visualReady=true;paint();})
 .catch(err=>{graphicsFailed=true;console.error('Golden Dragon could not load its 2.5D sprite:',err);paint();});
