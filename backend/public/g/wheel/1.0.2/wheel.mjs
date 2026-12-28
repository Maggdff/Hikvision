import {mountRenderer} from './assets/index-BtRBAvqx.js';
const $=s=>document.querySelector(s),view=mountRenderer($('.wheel-frame')),spin=$('.spin'),amount=$('#amount'),msg=$('.result');
let last,at,pick,waiting=false,reading=false,angle=0,shown,animation,uncertain;
const remaining=()=>last?last.round.closesAt-last.serverNow-performance.now()+at:0;
function paint(){
 const left=remaining(),value=Number(amount.value);
 $('.time').textContent=last?(left>0?Math.ceil(left/1000)+' s':'انتهى الوقت'):'—';
 spin.disabled=waiting||!last||(!uncertain&&(!pick||left<=0||!/^[1-9]\d{0,13}$/.test(amount.value)||value>last.player.balance));
 spin.textContent=uncertain?'تحقق من الطلب':waiting?'جارٍ التأكيد…':pick?'تأكيد الرهان على '+pick:'اختر رقمًا';
 for(const b of $('.choices').children)b.disabled=waiting||!!uncertain||left<=0;
 amount.disabled=waiting||!!uncertain;
}
function update(s){
 if(last&&last.serverNow>s.serverNow)return;
 const ids=Object.keys(s.round.multipliers);
 if(!last){
  view.setSegments(ids.map(l=>({l,k:'pts',v:Number(l)})));view.draw(0);
  for(const id of ids){
   const b=document.createElement('button');b.append(id,document.createElement('small'));
   b.onclick=()=>{pick=id;for(const a of b.parentElement.children)a.setAttribute('aria-pressed',String(a===b));paint()};
   $('.choices').append(b);
  }
 }
 if(last&&last.round.id!==s.round.id&&!uncertain)msg.textContent='جولة جديدة · يُخصم الرهان عند التأكيد';
 last=s;at=performance.now();
 $('#balance').textContent=s.player.balance.toLocaleString('en-US',{maximumFractionDigits:6})+' COIN';
 ids.forEach((id,i)=>$('.choices').children[i].lastChild.textContent=s.player.entries.find(x=>x.fruit===id)?.points||'');
 $('.players').replaceChildren(...s.player.history.map(x=>{const li=document.createElement('li');li.textContent='الجولة '+x.roundId+' · الرقم '+x.outcome+' · الصافي '+x.delta+' COIN';return li}));
 if(s.round.outcome&&shown!==s.round.id){
  shown=s.round.id;cancelAnimationFrame(animation);
  const from=angle,goal=-(ids.indexOf(s.round.outcome)+.5)/ids.length,to=goal+Math.ceil(from+5-goal);
  const start=performance.now(),duration=matchMedia('(prefers-reduced-motion: reduce)').matches?1:Math.max(1,Math.min(3600,s.round.endsAt-s.serverNow-200));
  const frame=now=>{const p=Math.min(1,(now-start)/duration);angle=from+(to-from)*(1-(1-p)**3);view.draw(angle);
   if(p<1)animation=requestAnimationFrame(frame);else if(last.round.id===shown)msg.textContent='الرقم الفائز '+s.round.outcome+' · العائد ×10';};
  animation=requestAnimationFrame(frame);
 }
 paint();
}
async function sync(){
 if(reading||waiting||document.hidden)return;reading=true;
 try{const r=await voiceUpRoundSDK.request('/api/session');if(!r.ok)throw Error();update(await r.json())}
 catch{msg.textContent='تعذر تحديث الرصيد. جارٍ إعادة الاتصال';at=-Infinity;paint()}finally{reading=false}
}
spin.onclick=async()=>{
 paint();if(spin.disabled)return;
 const body=uncertain||{roundId:last.round.id,points:Number(amount.value),fruit:pick,tapId:crypto.randomUUID()};
 uncertain=body;waiting=true;paint();
 try{const r=await voiceUpRoundSDK.request('/api/enter',{method:'POST',body:JSON.stringify(body)});if(r.status>=500)throw Error();
 const data=await r.json();uncertain=null;
 if(r.ok){update(data.state);msg.textContent='تم تسجيل '+body.points+' COIN على '+body.fruit}
 else msg.textContent='لم يُقبل الرهان. تحقق من الوقت والرصيد.'}
 catch{msg.textContent='لم يصل تأكيد. تحقّق من الطلب نفسه.'}finally{waiting=false;paint();sync()}
};
amount.oninput=paint;document.addEventListener('visibilitychange',sync);setInterval(sync,1700);setInterval(paint,300);sync();
