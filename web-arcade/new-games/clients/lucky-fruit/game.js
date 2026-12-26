(function(){
'use strict';
const S=window.FruitSound,$=id=>document.getElementById(id);
const labels={apple:'التفاح',orange:'البرتقال',lemon:'الليمون',mango:'المانجو',grapes:'العنب',cherry:'الكرز',strawberry:'الفراولة',watermelon:'البطيخ'};
const palette={cherry:'#b477f0',grapes:'#d788ed',lemon:'#f7d46e',orange:'#ff974e',strawberry:'#f75d69',mango:'#f6b257',watermelon:'#75d48c',apple:'#a4dd52'};
const shown=['cherry','grapes','lemon','orange','strawberry','mango','watermelon','apple'],stakes=[10,25,50,100];
// Visual clockwise order, independent from the draw and the player's choice.
const orbit=['cherry','grapes','lemon','orange','apple','watermelon','mango','strawberry'];
const nf=new Intl.NumberFormat('en-US'),reduced=matchMedia('(prefers-reduced-motion: reduce)');
const seenFruit=fruit=>typeof fruit==='string'&&Object.hasOwn(labels,fruit);
const integer=Number.isSafeInteger;
const transport={socket:null,sync:null,retry:null,wait:500,verified:false,epoch:0};
const MAX_SNAPSHOT_AGE=15000,POINTS_KEY='voiceup.lucky-fruit.points';
const pending=new Map();
const tapKey=intent=>intent.tapId??intent.fruit;
function newTapId(){
 return Array.from(crypto.getRandomValues(new Uint8Array(16)),b=>b.toString(16).padStart(2,'0')).join('');
}
function storedPoints(value){
 const points=Number(value);
 return stakes.includes(points)?points:10;
}
let preferredPoints=10;
try{preferredPoints=storedPoints(localStorage.getItem(POINTS_KEY));}catch{}
let state=null,refillToken=null,receivedAt=0,syncedServerNow=0,nextSyncAt=0;
let clock=null,paintedHistory='',previousMode='',announcedRound=null;
let orbitRound=null,orbitIndex=-1,orbitTile=null;
let confirmedHere=null;
const indicators=new Map(),captions=new Map();
const all=shown.map((fruit,i)=>{
 const btn=document.createElement('button'),img=document.createElement('img');
 btn.className='fruit';btn.type='button';btn.disabled=true;btn.dataset.item=fruit;
 btn.style.setProperty('--gem',palette[fruit]);btn.setAttribute('aria-pressed','false');
 img.alt='';img.decoding='async';img.width=256;img.height=256;img.draggable=false;
 img.addEventListener('error',()=>{
   const fallback=document.createElement('canvas');fallback.dataset.fruit=fruit;fallback.setAttribute('aria-hidden','true');
   if(window.FruitArt?.draw){img.replaceWith(fallback);window.FruitArt.draw(fallback,fruit);}
 },{once:true});
 img.src='art/'+fruit+'.webp';
 const gem=document.createElement('span');gem.className='gem';gem.setAttribute('aria-hidden','true');
 const caption=document.createElement('span');caption.className='caption payout-caption';caption.id='payout-'+fruit;
 caption.dir='ltr';caption.textContent='—';captions.set(fruit,caption);
 btn.setAttribute('aria-describedby','multiplier '+caption.id);
 const tag=document.createElement('span');tag.className='indicator';tag.setAttribute('aria-hidden','true');tag.hidden=true;
 indicators.set(fruit,tag);btn.append(img,gem,caption,tag);$(i<4?'fruit-grid-top':'fruit-grid-bottom').append(btn);
 btn.addEventListener('click',()=>{
   if(!canEnter(fruit))return;
   const intent={roundId:state.round.id,fruit,points:preferredPoints};
   if(state.round.allowsRepeat)intent.tapId=newTapId();
   S.unlock();syncMute();
   pending.set(tapKey(intent),intent);
   paint();say('جارٍ تسجيل '+nf.format(intent.points)+' نقطة على '+labels[fruit]+'…');
   sendEntry(intent);
 });
 return btn;
});
const points=stakes.map(value=>{
 const btn=document.createElement('button');btn.type='button';btn.className='chip';btn.disabled=true;
 btn.dataset.points=String(value);
 btn.setAttribute('aria-label','اختيار '+nf.format(value)+' نقطة');
 btn.addEventListener('click',()=>{
   if(!fresh())return;
   preferredPoints=value;
   try{localStorage.setItem(POINTS_KEY,String(value));}catch{}
   paint();
   if(mode()==='open')say(openHint());
 });
 $('stakes').append(btn);return btn;
});
function say(t,win=false){
 const feedback=$('feedback');
 if(feedback.textContent!==t)feedback.textContent=t;
 feedback.classList.toggle('good',win);
}
function signed(n){return (n>0?'+':'')+nf.format(n);}
function syncMute(){
 $('mute').setAttribute('aria-pressed',String(S.muted));$('mute').setAttribute('aria-label',S.muted?'تشغيل الصوت':'كتم الصوت');
 $('mute').querySelector('span').textContent=S.muted?'صامت':'الصوت';
 const musicSilent=Boolean(S.musicMuted||!S.musicRequested);
 $('music').setAttribute('aria-pressed',String(musicSilent));
 $('music').setAttribute('aria-label',musicSilent?'تشغيل الموسيقى':'كتم الموسيقى');
}
function historyRows(){
 if(!state)return [];
 const own=new Map(state.player.history.map(row=>[row.roundId,row]));
 return state.history.filter(row=>mode()!=='spinning'||row.roundId!==state.round.id).slice(0,10).map(row=>({...row,personal:own.get(row.roundId)}));
}
function history(){
 const list=$('history'),detail=$('history-detail'),results=historyRows(),key=JSON.stringify(results)+Boolean(state);
 if(paintedHistory===key)return;
 paintedHistory=key;detail.textContent='';detail.hidden=true;list.setAttribute('role','list');list.reversed=true;
 list.setAttribute('aria-label','أحدث النتائج');list.tabIndex=results.length?0:-1;
 const rows=results.map((h,i)=>{
   const row=document.createElement('li'),image=document.createElement('img'),outcome=document.createElement('span'),net=document.createElement('strong');
   row.className='history-result';row.value=h.roundId;row.dataset.outcome=h.outcome;row.tabIndex=0;
   if(i===0)row.dataset.latest='true';
   row.style.setProperty('--gem',palette[h.outcome]);
   outcome.className='history-label';outcome.textContent=labels[h.outcome];
   const own=h.personal;
   net.className='history-net'+(own?(own.delta>=0?' win':' loss'):'');
   net.textContent=own?signed(own.delta)+' نقطة':'';
   row.title='جولة '+nf.format(h.roundId)+' · '+outcome.textContent+(own?' · '+net.textContent:'');
   row.dataset.detail=row.title;row.setAttribute('aria-label',row.title);
   function inspect(){
     for(const entry of list.children)entry.classList.toggle('history-active',entry===row);
     detail.textContent=row.title;detail.hidden=false;
   }
   row.addEventListener('focus',inspect);row.addEventListener('click',inspect);
   image.className='history-fruit';image.alt='';image.width=image.height=64;
   image.loading='eager';image.decoding='async';image.draggable=false;
   image.addEventListener('error',()=>{row.classList.add('no-art');image.remove();},{once:true});
   image.src='art/'+h.outcome+'.webp';row.append(image,outcome,net);return row;
 });
 if(!rows.length){const row=document.createElement('li');row.className='empty';row.textContent=state?'تظهر النتائج بعد أول جولة.':'بانتظار سجل الجولات.';rows.push(row);}
 list.replaceChildren(...rows);list.scrollLeft=0;
}
function serverNow(){return syncedServerNow+Math.max(0,performance.now()-receivedAt);}
function fresh(){return Boolean(state&&transport.verified&&navigator.onLine!==false&&performance.now()-receivedAt<MAX_SNAPSHOT_AGE);}
function mode(){
 if(!fresh())return 'disconnected';
 const round=state.round,now=serverNow();
 if(round.phase==='open')return now<round.closesAt?'open':'waiting';
 if(now>=round.endsAt)return 'waiting';
 return !reduced.matches&&announcedRound!==round.id&&now<round.closesAt+orbitDuration(round)?'spinning':'reveal';
}
function availablePoints(){
 if(!state)return 0;
 return state.player.balance-[...pending.values()].reduce((total,intent)=>total+intent.points,0);
}
function occupiedFruits(){
 return new Set([...state.player.entries,...pending.values()].map(entry=>entry.fruit));
}
function canEnter(fruit){
 if(mode()!=='open'||refillToken||availablePoints()<preferredPoints)return false;
 const occupied=occupiedFruits();
 return occupied.has(fruit)?Boolean(state.round.allowsRepeat):occupied.size<state.round.maxEntries;
}
function openHint(){
 if(!state.round.allowsRepeat&&state.player.entries.length>=state.round.maxEntries)return 'بلغت حد الاختيارات لهذه الجولة.';
 if(!state.round.allowsRepeat&&occupiedFruits().size>=state.round.maxEntries)return 'بانتظار تسجيل اختيارات هذه الجولة.';
 if(state.player.balance<10&&!pending.size)return 'رصيدك منخفض. يمكنك طلب نقاط مجانية.';
 if(availablePoints()<preferredPoints)return 'النقاط المتاحة أقل من '+nf.format(preferredPoints)+'؛ اختر عددًا أقل.';
 return 'اضغط فاكهة لإضافة '+nf.format(preferredPoints)+' نقطة.';
}
function canRefill(){
 return mode()==='open'&&!pending.size&&!state.player.entries.length&&state.player.balance<10&&!refillToken;
}
function setTimer(ms,duration,known=true){
 const dial=$('dial'), sec=Math.ceil(ms/1000), key=known?String(sec):'unknown';
 const remaining=known?Math.min(1,Math.max(0,ms/Math.max(1,duration))):0;
 if(dial.dataset.sec!==key){
   dial.dataset.sec=key;
   dial.setAttribute('aria-label',known?nf.format(sec)+' ثانية':'بانتظار اتصال الجولة');
   $('timer').textContent=known?nf.format(sec).padStart(2,'0'):'—';
 }
 dial.style.setProperty('--p',(remaining*100)+'%');dial.style.setProperty('--turn',((1-remaining)*360)+'deg');
}
function paint(){
 const current=mode(),player=state?.player,round=state?.round,entered=new Map(player?.entries.map(entry=>[entry.fruit,entry])??[]);
 const revealed=current==='reveal'?round.outcome:null;
 const personal=revealed?player.history.find(row=>row.roundId===round.id):null;
 const cockpit=$('cockpit');
 cockpit.dataset.phase=current==='spinning'?'spinning':revealed?(personal?.won?'win':'miss'):((current==='open'||current==='waiting')&&entered.size?'countdown':'ready');
 $('balance').textContent=player?nf.format(player.balance):'—';
 const today=$('today');today.textContent=player?signed(player.dailyNet):'—';
 today.classList.toggle('pos',Boolean(player?.dailyNet>0));today.classList.toggle('neg',Boolean(player?.dailyNet<0));
 $('round').textContent=round?nf.format(round.id):'—';
 const rates=current==='disconnected'?null:round?.multipliers;
 for(const btn of all){
   const fruit=btn.dataset.item,played=entered.get(fruit)??(!round?.allowsRepeat?pending.get(fruit):null),winner=revealed===fruit,tag=indicators.get(fruit);
   // Display only: the matching payout is calculated by the authoritative server.
   const caption=captions.get(fruit),payout=rates?'x'+nf.format(rates[fruit]):'—';
   if(caption.textContent!==payout)caption.textContent=payout;
   btn.disabled=!canEnter(fruit);btn.setAttribute('aria-pressed',String(Boolean(played)));btn.classList.toggle('winner',winner);
   tag.textContent=played?nf.format(played.points)+' نقطة':winner?'★ النتيجة':'';
   tag.hidden=!(winner||played);
   btn.setAttribute('aria-label',labels[fruit]+(played?'، '+nf.format(played.points)+' نقطة':'')+(winner?'، نتيجة الجولة':''));
 }
 for(const btn of points){
   btn.disabled=current==='disconnected';
   btn.setAttribute('aria-pressed',String(preferredPoints===+btn.dataset.points));
 }
 $('point-values').dataset.selected=String(preferredPoints);
 const entryValue=nf.format(preferredPoints),entryStatus=$('entry-status');
 if(entryStatus.textContent!==entryValue)entryStatus.textContent=entryValue;
 $('refill').hidden=!(current==='open'&&!pending.size&&!entered.size&&player.balance<10);
 $('refill').disabled=Boolean(refillToken);
 $('storage-status').textContent=current==='disconnected'?'بانتظار الاتصال بالخادم':'النتائج من الخادم مباشرة';
 $('storage-status').dataset.connection=current==='disconnected'?'stale':'online';
 history();
 if(current!==previousMode){
   S.setMusicPhase?.(current);
   if(current==='disconnected')say(state?'انقطع الاتصال. الاختيار متوقف حتى نتحقق من حالة الجولة.':'جارٍ الاتصال بالجولة المشتركة…');
   if(current==='waiting')say('بانتظار تحديث الجولة من الخادم.');
   if(current==='spinning')say('المؤشر يدور على الفواكه…');
   if(current==='open')say(openHint());
   if(current==='reveal')say(personal?.won?'تطابق! '+labels[revealed]+' · '+signed(personal.delta)+' نقطة صافية':'نتيجة الجولة: '+labels[revealed]+(personal?' · '+signed(personal.delta)+' نقطة':'')+'.',Boolean(personal&&personal.delta>=0));
   previousMode=current;
 }
}
function validMultipliers(rates){
 return rates!=null&&typeof rates==='object'&&!Array.isArray(rates)&&Object.keys(rates).length===shown.length&&
   shown.every(fruit=>Object.hasOwn(rates,fruit)&&integer(rates[fruit])&&rates[fruit]>=1&&rates[fruit]<=100);
}
function validEntries(entries,maxEntries,repeat){
 return Array.isArray(entries)&&entries.length<=maxEntries&&entries.every(entry=>entry&&seenFruit(entry.fruit)&&(repeat?integer(entry.points)&&entry.points>=10&&entry.points%5===0:stakes.includes(entry.points)))&&
   new Set(entries.map(entry=>entry.fruit)).size===entries.length;
}
function valid(s){
 const round=s?.round,player=s?.player;
 const publicRow=h=>h&&integer(h.roundId)&&h.roundId>0&&seenFruit(h.outcome);
 const personalRow=h=>publicRow(h)&&integer(h.delta)&&typeof h.won==='boolean';
 return Boolean(integer(s?.serverNow)&&round&&integer(round.id)&&round.id>0&&integer(round.opensAt)&&integer(round.closesAt)&&integer(round.endsAt)&&
   round.opensAt<round.closesAt&&round.closesAt<round.endsAt&&validMultipliers(round.multipliers)&&
   (round.phase==='open'&&round.outcome===null||round.phase==='reveal'&&seenFruit(round.outcome))&&
   integer(round.maxEntries)&&round.maxEntries>=1&&round.maxEntries<=shown.length&&
   (round.allowsRepeat===undefined||typeof round.allowsRepeat==='boolean')&&
   player&&integer(player.balance)&&player.balance>=0&&integer(player.dailyNet)&&validEntries(player.entries,round.maxEntries,round.allowsRepeat)&&
   Array.isArray(player.history)&&player.history.every(personalRow)&&Array.isArray(s.history)&&s.history.every(publicRow));
}
function currentConfirmationVisible(snapshot){return snapshot.round.phase==='open'&&mode()==='open'&&!document.hidden;}
function accept(payload,rtt=0){
 const next=payload?.state??payload;
 if(!valid(next)){
   // Do not continue offering a points selection under potentially stale rates.
   // Ignore identifiable delayed snapshots; otherwise require a fresh authoritative one.
   const outdated=state&&(integer(next?.serverNow)&&next.serverNow<state.serverNow||
     integer(next?.round?.id)&&next.round.id<state.round.id);
   if(transport.verified&&!outdated)invalidate();
   return false;
 }
 const previous=state;
 if(previous){
   const earlierRound=next.round.id<previous.round.id;
   const regressedPhase=next.round.id===previous.round.id&&previous.round.phase==='reveal'&&next.round.phase==='open';
   const olderTime=next.serverNow<previous.serverNow;
   const regressedEntries=transport.verified&&next.round.id===previous.round.id&&
     previous.player.entries.some(prior=>!next.player.entries.some(entry=>entry.fruit===prior.fruit&&(next.round.allowsRepeat?entry.points>=prior.points:entry.points===prior.points)));
   // Revisions order changes within a single server millisecond; a restarted server
   // can reset its revision counter while the persistent server clock advances.
   const olderRevision=next.serverNow===previous.serverNow&&transport.verified&&integer(next.revision)&&integer(previous.revision)&&next.revision<previous.revision;
   if(earlierRound||regressedPhase||olderTime||olderRevision||regressedEntries)return false;
 }
 receivedAt=performance.now();syncedServerNow=next.serverNow+Math.min(250,Math.max(0,rtt/2));
 transport.verified=true;state=next;nextSyncAt=receivedAt+((transport.socket?.readyState===1)?6000:2800);
 if(!previous||previous.round.id!==next.round.id){
   pending.clear();
   previousMode='';
 }
 // A matched receipt is authoritative; consuming it once also coalesces HTTP and WS.
 let acknowledged=0;
 if(!next.round.allowsRepeat)for(const entry of next.player.entries){
   const intent=pending.get(entry.fruit);
   if(!intent||intent.roundId!==next.round.id)continue;
   pending.delete(entry.fruit);
   if(intent.points!==entry.points)continue;
   confirmedHere=next.round.id;acknowledged++;
 }
 paint();
 if(acknowledged&&currentConfirmationVisible(next)){
   for(let i=0;i<acknowledged;i++)S.play('commit');
   say(openHint());
 }
 tick();return true;
}
async function api(path,body){
 const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),12000),sent=performance.now();
 try{
   const options={method:body===undefined?'GET':'POST',credentials:'same-origin',cache:'no-store',signal:controller.signal};
   if(body!==undefined){options.headers={'Content-Type':'application/json'};options.body=JSON.stringify(body);}
   const res=await fetch(path,options),payload=await res.json();return {ok:res.ok&&payload?.ok!==false,payload,rtt:performance.now()-sent};
 }catch{return {ok:false,payload:null,rtt:0};}
 finally{clearTimeout(timeout);}
}
function invalidate(){
 transport.verified=false;nextSyncAt=0;paint();tick();
}
function connect(){
 if(transport.socket||transport.retry!==null||navigator.onLine===false)return;
 const endpoint=new URL('/ws',location.href);endpoint.protocol=location.protocol==='https:'?'wss:':'ws:';
 const epoch=transport.epoch;
 let socket;
 try{socket=new WebSocket(endpoint.href);}catch{reconnect();return;}
 transport.socket=socket;
 socket.addEventListener('open',()=>{if(transport.socket!==socket)return;transport.wait=500;});
 socket.addEventListener('message',event=>{
   if(transport.epoch!==epoch||transport.socket!==socket)return;
   try{const message=JSON.parse(event.data);if(message.type==='state')accept(message.state);}catch{/* HTTP resync covers malformed or dropped messages. */}
 });
 socket.addEventListener('error',()=>{if(transport.socket===socket)socket.close();});
 socket.addEventListener('close',()=>{
   if(transport.socket!==socket)return;
   transport.socket=null;transport.epoch++;reconnect();invalidate();sync();
 });
}
function reconnect(){
 if(transport.retry!==null)return;
 const delay=transport.wait;transport.wait=Math.min(6000,transport.wait*2);
 transport.retry=setTimeout(()=>{transport.retry=null;if(state)connect();else sync();},delay);
}
function sync(){
 if(transport.sync||navigator.onLine===false)return;
 // Cap retries during an outage or after a delayed phase transition.
 nextSyncAt=performance.now()+2000;
 const epoch=transport.epoch;
 transport.sync=api('/api/session').then(response=>{
   if(response.ok){
     const accepted=epoch===transport.epoch&&accept(response.payload,response.rtt);
     if(accepted||fresh())connect();
   }
 }).finally(()=>{transport.sync=null;});
}
function orbitDuration(round){
 // Preserve some result hold time even if a staging configuration shortens reveal.
 return Math.min(1650,Math.floor((round.endsAt-round.closesAt)*.58));
}
function clearOrbit(){
 if(orbitTile){orbitTile.classList.remove('roulette-step');orbitTile=null;}
}
function roll(round){
 if(orbitRound!==round.id){clearOrbit();orbitRound=round.id;orbitIndex=-1;}
 const target=orbit.indexOf(round.outcome),steps=orbit.length+target;
 const p=Math.min(1,Math.max(0,(serverNow()-round.closesAt)/Math.max(1,orbitDuration(round))));
 // Ease out; the last step is reserved for the settled winner. Cursor never reverses
 // on clock resynchronization. No client RNG or selection enters the calculation.
 const index=Math.min(steps-1,Math.floor(steps*(1-(1-p)**2)));
 if(index<orbitIndex||(index===orbitIndex&&orbitTile))return;
 orbitIndex=index;
 clearOrbit();
 orbitTile=all.find(btn=>btn.dataset.item===orbit[index%orbit.length]);
 if(orbitTile)orbitTile.classList.add('roulette-step');
 if(confirmedHere===round.id&&!document.hidden)S.play('tick');
}
function settlePresentation(round){
 clearOrbit();
 if(announcedRound===round.id)return;
 announcedRound=round.id;
 const personal=state.player.history.find(row=>row.roundId===round.id);
 if(document.hidden||!personal)return;
 if(confirmedHere===round.id){
   S.play('reveal');
   setTimeout(()=>{if(state?.round.id===round.id&&mode()==='reveal'&&!document.hidden)S.play(personal.won?'win':'miss');},190);
 }
 if(personal.won&&!reduced.matches)celebrate(personal);
}
function tick(){
 if(clock!==null){clearTimeout(clock);clock=null;}
 const current=mode();
 if(current!==previousMode){
   if(current==='waiting')nextSyncAt=Math.min(nextSyncAt,performance.now()+190);
   paint();
 }
 if(current==='open'){
   clearOrbit();
   const round=state.round,duration=round.closesAt-round.opensAt,left=Math.max(0,Math.min(duration,round.closesAt-serverNow()));
   setTimer(left,duration);
 }else{
   setTimer(0,1,current!=='disconnected');
   if(current==='spinning')roll(state.round);
   else if(current==='reveal')settlePresentation(state.round);
   else clearOrbit();
 }
 if(performance.now()>=nextSyncAt)sync();
 const delay=document.hidden?350:(current==='spinning'?24:current==='open'?Math.max(1,Math.min(85,state.round.closesAt-serverNow())):current==='waiting'?180:400);
 clock=setTimeout(tick,delay);
}
const errorMessages={
 ROUND_CLOSED:'أُغلقت الجولة قبل وصول الاختيار.',ROUND_MISMATCH:'بدأت جولة جديدة قبل وصول اختيارك.',
 ALREADY_ENTERED:'هذه الفاكهة مسجّلة في الجولة بالفعل.',ENTRY_LIMIT:'بلغت حد الاختيارات لهذه الجولة.',INSUFFICIENT_BALANCE:'رصيد النقاط غير كافٍ لهذا الاختيار.',
 REFILL_UNAVAILABLE:'لا يمكن تعبئة الرصيد الآن.'
};
async function sendEntry(intent){
 const epoch=transport.epoch,key=tapKey(intent),response=await api('/api/enter',intent);
 if(state?.round.id!==intent.roundId)return;
 // A push may already have confirmed this fruit. A still newer HTTP snapshot can
 // contain other chips and is safe, but never play twice or clear a different intent.
 if(epoch!==transport.epoch&&!intent.tapId){sync();return;}
 if(response.ok&&intent.tapId){
   if(pending.get(key)!==intent)return;
   if(!valid(response.payload?.state)||response.payload.state.round.id!==intent.roundId){
     sync();return;
   }
   pending.delete(key);
   confirmedHere=intent.roundId;
   if(epoch===transport.epoch)accept(response.payload,response.rtt);
   else sync();
   paint();
   if(currentConfirmationVisible(state)){S.play('commit');say(openHint());}
   return;
 }
 if(response.ok){
   const accepted=accept(response.payload,response.rtt);
   if(pending.get(key)===intent&&(!accepted||!state.player.entries.some(e=>e.fruit===intent.fruit))){
     // No automatic repeat on an uncertain write: hold its reserve through this round.
     sync();
   }
   return;
 }
 if(pending.get(key)!==intent)return;
 if(!response.payload){
   invalidate();say('تعذّر التحقق من اختيار '+labels[intent.fruit]+'. ننتظر تحديث الخادم.');sync();return;
 }
 if(response.payload.state)accept(response.payload,response.rtt);
 if(pending.get(key)!==intent)return;
 const code=String(response.payload.error??'').toUpperCase();
 // Only known hard denials prove that there cannot be a committed selection.
 const denied=['ROUND_CLOSED','ROUND_MISMATCH','ALREADY_ENTERED','TAP_CONFLICT','ENTRY_LIMIT','INSUFFICIENT_BALANCE','SESSION_REQUIRED','INVALID_ROUND','INVALID_POINTS','INVALID_FRUIT','INVALID_REQUEST','FORBIDDEN_ORIGIN','RATE_LIMITED'];
 if(denied.includes(code))pending.delete(key);
 if(code==='SESSION_REQUIRED')invalidate();
 paint();say(errorMessages[code]??'لم يسجّل الخادم هذا الاختيار.');sync();
}
async function submitRefill(){
 const epoch=transport.epoch,token={};
 refillToken=token;paint();
 const response=await api('/api/refill',{});
 if(refillToken!==token)return;
 refillToken=null;
 if(epoch!==transport.epoch){paint();sync();return;}
 if(response.ok&&accept(response.payload,response.rtt)){S.play('select');say('أُضيفت 500 نقطة مجانية.');}
 else if(!response.payload){invalidate();say('تعذّر التحقق من تعبئة الرصيد.');sync();}
 else{paint();say(errorMessages[String(response.payload.error??'').toUpperCase()]??'لم يؤكّد الخادم تعبئة الرصيد.');sync();}
}
$('mute').addEventListener('click',()=>{
 S.setMuted(!S.muted);
 if(!S.muted)S.unlock({music:false});
 syncMute();
});
$('music').addEventListener('click',()=>{
 const start=S.musicMuted||!S.musicRequested;
 S.setMusicMuted(!start);
 if(start)S.unlock();
 syncMute();
});
$('refill').addEventListener('click',()=>{
 if(!canRefill())return;
 S.unlock({music:false});submitRefill();
});
window.addEventListener('storage',event=>{
 if(event.key!==POINTS_KEY)return;
 preferredPoints=storedPoints(event.newValue);paint();
});
window.addEventListener('offline',()=>{invalidate();});
window.addEventListener('online',()=>{invalidate();sync();});
document.addEventListener('visibilitychange',()=>{if(!document.hidden){tick();sync();}});
let sparkRun=0;
function celebrate(result){
 const tile=all.find(b=>b.dataset.item===result?.outcome);
 if(!result?.won||!tile||reduced.matches)return;
 const run=++sparkRun;
 tile.classList.add('match-glint');
 setTimeout(()=>{if(run===sparkRun||state?.round.outcome!==result.outcome)tile.classList.remove('match-glint');},970);
 const canvas=$('particles'),context=canvas.getContext('2d');if(!context)return;
 const r=canvas.getBoundingClientRect(),found=tile.getBoundingClientRect(),
   w=r.width,h=r.height,dpr=Math.min(2,devicePixelRatio||1);
 if(!w||!h)return;
 canvas.width=w*dpr;canvas.height=h*dpr;context.scale(dpr,dpr);
 const origin=[found.left-r.left+found.width/2,found.top-r.top+found.height*.43];
 const colors=['#ffe9b6','#d9a363',palette[result.outcome]];
 const pieces=Array.from({length:14},(_,i)=>{
   const angle=i*(Math.PI*2/14)+.36*(Math.random()-.5),speed=42+51*Math.random();
   return {dx:Math.cos(angle)*speed,dy:Math.sin(angle)*speed-22,size:1+2.3*Math.random(),
     color:colors[i%3],spin:(i%2?1:-1)*(2.5+Math.random()*2),angle,gilt:i%4===0};
 });
 let start=null;
 function frame(now){
   if(run!==sparkRun)return;
   start??=now;const t=(now-start)/1000;
   context.clearRect(0,0,w,h);
   if(reduced.matches){tile.classList.remove('match-glint');return;}
   if(t>=.82)return;
   for(const p of pieces){
     context.save();
     context.globalAlpha=(1-t/.82)**2;
     context.translate(origin[0]+p.dx*t,origin[1]+p.dy*t+50*t*t);
     context.rotate(p.angle+p.spin*t);context.fillStyle=p.color;
     if(p.gilt){
       context.beginPath();context.moveTo(0,-p.size);context.lineTo(p.size*.55,0);
       context.lineTo(0,p.size);context.lineTo(-p.size*.55,0);context.closePath();context.fill();
     }else context.fillRect(-p.size*.5,-.6,p.size,1.2);
     context.restore();
   }
   requestAnimationFrame(frame);
 }
 requestAnimationFrame(frame);
}
syncMute();paint();tick();
})();
