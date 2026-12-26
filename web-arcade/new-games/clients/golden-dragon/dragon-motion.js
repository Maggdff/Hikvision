/* Motion cues only. Outcomes and reveal clocks are still server-authoritative via timeline.js. */
import {choreography,clamp,TAU} from './timeline.js';
const smooth=t=>{t=clamp(t);return t*t*(3-2*t);};
const range=(p,a,b)=>smooth((p-a)/(b-a));
const blend=(a,b,u)=>a+(b-a)*u;
export function dragonMotion({round,now,elapsed=0,reduce=false,targetX=.5}){
  const seq=choreography(round,now,reduce);
  const p=seq.p||0, aim=clamp((targetX-.5)*1.32,-.67,.67);
  if(reduce)return {...seq,time:0,turn:0,lift:0,zoom:1,roar:0,slide:0,cycle:0,fire:0};
  const drift=.061*Math.sin(elapsed/2080+.35)+.022*Math.sin(elapsed/6310+1.1);
  const restingJaw=.025+.035*Math.max(0,Math.sin(elapsed/1630+.8))**4;
  if(seq.phase==='idle')return {...seq,time:elapsed,turn:drift,lift:0,zoom:1,roar:restingJaw,slide:0,cycle:0};
  if(seq.phase==='orbit'){
    const q=clamp(p/.52),arc=Math.sin(q*Math.PI);
    const tilt=TAU*smooth(q),wind=range(q,0,.16)*(1-range(q,.61,1));
    const aimed=range(q,.51,1),intake=range(q,.38,.91);
    return {...seq,time:elapsed,turn:blend(drift,aim,aimed)+.66*Math.sin(tilt)*wind,
      lift:.58*arc**1.35,zoom:1+.047*arc**2,
      roar:blend(restingJaw,.73,intake),slide:.74*Math.sin(tilt)*wind,cycle:tilt};
  }
  if(seq.phase==='fire'){
    const q=clamp((p-.52)/.27);
    const follow=Math.sin(q*Math.PI)**2,recovery=range(q,.51,1);
    return {...seq,time:elapsed,turn:aim,lift:.075*follow,zoom:1+.024*follow+.028*seq.fire,
      roar:clamp(blend(.73,.42,recovery)+.25*seq.fire),slide:aim*.16*follow,cycle:TAU};
  }
  const settle=range(p,.79,1);
  return {...seq,time:elapsed,turn:blend(aim,drift,settle),lift:0,zoom:1,
    roar:blend(.42,restingJaw,settle),slide:0,cycle:TAU};
}
