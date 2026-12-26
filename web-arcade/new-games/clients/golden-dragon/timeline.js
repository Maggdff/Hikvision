export const TREASURES=Object.freeze(['ruby','emerald','pearl','crown','chalice','ingots','egg','diamond']);
export const STAKES=Object.freeze([10,25,50,100]);
export const LABELS=Object.freeze({ruby:'الياقوت',emerald:'الزمرد',pearl:'اللؤلؤ',crown:'التاج',chalice:'الكأس',ingots:'السبائك',egg:'البيضة الذهبية',diamond:'الماسة'});
export const COLORS=Object.freeze({ruby:0xf33f62,emerald:0x2ffdb4,pearl:0xffead2,crown:0xffca68,chalice:0xffbf76,ingots:0xffcf74,egg:0xe3a436,diamond:0xa9e6ff});
export const TAU=2*Math.PI;
const safe=Number.isSafeInteger,has=(x)=>typeof x==='string'&&TREASURES.includes(x);
export const clamp=(x,a=0,b=1)=>Math.max(a,Math.min(b,x));
const smooth=(x)=>{x=clamp(x);return x*x*(3-2*x);};
export function positionFor(id){
 const phi=-3*Math.PI/8+TREASURES.indexOf(id)*Math.PI/4;
 const x=Math.cos(phi)*3.5,z=-Math.sin(phi)*3.5;
 return {x,z,y:1.05,angle:Math.atan2(x,z)};
}
export function choreography(round,now,reduce=false){
 const idle={phase:'idle',angle:0,x:0,y:0,z:0,stageAngle:0,winner:null,fire:0,p:0};
 if(round?.phase!=='reveal'||!has(round.outcome)||now<round.closesAt)return idle;
 const p=clamp((now-round.closesAt)/(round.endsAt-round.closesAt));
 const winner=round.outcome;
 if(reduce)return {...idle,phase:'settled',winner,p};
 const dest=positionFor(winner);
 const angleEnd=TAU+((dest.angle+TAU)%TAU);
 if(p<.52){
  const t=p/.52, a=angleEnd*(1-(1-t)**1.52), r=1.43*smooth(t/.23);
  return {phase:'orbit',angle:a+.50*Math.sin(Math.PI*t),x:r*Math.sin(a),z:r*Math.cos(a),y:.65*Math.sin(t*Math.PI/2),stageAngle:0,winner:null,fire:0,p};
 }
 if(p<.79){
  const t=clamp((p-.52)/.27), r=1.43-.54*smooth(t), fire=smooth(t/.21)*smooth((1-t)/.28);
  return {phase:'fire',angle:angleEnd,x:r*Math.sin(angleEnd),z:r*Math.cos(angleEnd),y:.65-.32*smooth(t),stageAngle:0,winner,fire,p};
 }
 const q=smooth((p-.79)/.21),r=.89*(1-q);
 return {phase:'settled',angle:angleEnd+(TAU*2-angleEnd)*q,x:r*Math.sin(angleEnd),z:r*Math.cos(angleEnd),y:.33*(1-q),stageAngle:0,winner,fire:0,p};
}
export function validState(s){
 const r=s?.round,p=s?.player;
 const entry=(e)=>has(e?.fruit)&&safe(e.points)&&e.points>=10&&e.points%5===0;
 const row=(e)=>safe(e?.roundId)&&e.roundId>0&&has(e.outcome);
 return Boolean(safe(s?.serverNow)&&r&&safe(r.id)&&r.id>0&&safe(r.opensAt)&&safe(r.closesAt)&&safe(r.endsAt)&&r.opensAt<r.closesAt&&r.closesAt<r.endsAt&&
    ((r.phase==='open'&&r.outcome===null)||(r.phase==='reveal'&&has(r.outcome)))&&
    TREASURES.every(i=>safe(r.multipliers?.[i])&&r.multipliers[i]>=1&&r.multipliers[i]<=100)&&safe(r.maxEntries)&&r.maxEntries>=1&&r.maxEntries<=8&&
    p&&safe(p.balance)&&p.balance>=0&&safe(p.dailyNet)&&Array.isArray(p.entries)&&p.entries.length<=r.maxEntries&&p.entries.every(entry)&&new Set(p.entries.map(x=>x.fruit)).size===p.entries.length&&
    Array.isArray(p.history)&&p.history.every(e=>row(e)&&safe(e.delta)&&typeof e.won==='boolean')&&Array.isArray(s.history)&&s.history.every(row));
}
export function acceptSnapshot(old, next, trustworthy=true){
 if(!old)return true;
 if(next.round.id<old.round.id||next.serverNow<old.serverNow)return false;
 if(next.round.id!==old.round.id)return true;
 if(old.round.phase==='reveal'&&next.round.phase!=='reveal')return false;
 if(old.round.outcome&&next.round.outcome!==old.round.outcome)return false;
 if(trustworthy&&next.serverNow===old.serverNow&&safe(old.revision)&&safe(next.revision)&&next.revision<old.revision)return false;
 return !old.player.entries.some(e=>!next.player.entries.some(n=>n.fruit===e.fruit&&n.points>=e.points));
}

export function roundReadout(round,now,online){
 if(!online||!round||!Number.isFinite(now))return {mode:'offline',text:'—',hint:'جارٍ الاتصال'};
 if(now>=round.endsAt)return {mode:'waiting',text:'—',hint:'الجولة التالية'};
 if(round.phase==='reveal'&&now>=round.closesAt)return {mode:'reveal',text:'00:00',hint:'كشف النتيجة'};
 if(round.phase==='open'&&now<round.closesAt){
  const total=Math.max(1,Math.ceil((round.closesAt-now)/1000));
  return {mode:'open',text:String(Math.floor(total/60)).padStart(2,'0')+':'+String(total%60).padStart(2,'0'),hint:'وقت الاختيار'};
 }
 return {mode:'waiting',text:'—',hint:'مزامنة الجولة'};
}
