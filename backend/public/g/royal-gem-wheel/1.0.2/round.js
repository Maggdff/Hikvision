(()=>{
'use strict';
const slug=location.pathname.split('/')[2], base='/arcade/coin';
const valid=new Set(['wheel','golden-dragon','lucky-fruit','royal-gem-wheel']);
if(!valid.has(slug)||location.protocol!=='https:')throw Error('Invalid origin');
function project(data){
 if(data.slug!==slug||data.currency!=='COIN'||!Number.isFinite(Number(data.player.balance)))throw Error('Unexpected account data');
 const r=data.round, rows=data.player.history.map(x=>({roundId:Number(x.round_id),outcome:x.result,won:Number(x.payout)>0,delta:Number(x.payout)-Number(x.stake)}));
 const options=data.options;
 return {serverNow:data.serverTimeMs,revision:data.serverTimeMs,
  round:{...r,opensAt:r.closesAt-22000,phase:r.outcome===null?'open':'reveal',allowsRepeat:true,maxEntries:options.length,multipliers:Object.fromEntries(options.map(o=>[o.id,o.multiplier]))},
  player:{balance:Number(data.player.balance),entries:data.player.bets.map(x=>({fruit:x.selection,points:Number(x.amount)})),history:rows,dailyNet:rows.reduce((sum,x)=>sum+x.delta,0)},
  history:data.history.map(x=>({roundId:Number(x.round_id),outcome:x.result}))};
}
async function request(path,{body,signal,method='GET'}={}){
 const send=path==='/api/enter'&&method==='POST';
 if(!send&&(path!=='/api/session'||method!=='GET'))throw Error('Unsupported operation');
 const options={credentials:'same-origin',mode:'same-origin',cache:'no-store',redirect:'error',signal:signal||AbortSignal.timeout(9000)};
 if(send){
  const {roundId,fruit,points,tapId}=JSON.parse(body);
  if(!Number.isSafeInteger(points)||points<1||!Number.isSafeInteger(roundId)||!(/^[a-zA-Z0-9_-]{1,64}$/).test(tapId||''))throw Error('Invalid entry');
  Object.assign(options,{method:'POST',headers:{'Content-Type':'application/json','Idempotency-Key':tapId},body:JSON.stringify({roundId,selection:fruit,amount:String(points)})});
 }
 const res=await fetch(base+(send?'/bet':''),options);
 const data=await res.json();
 if(!res.ok){
  const code=({insufficient_funds:'insufficient_balance',betting_closed:'round_closed',stale_round:'round_closed'})[data.error]||data.error;
  return Response.json({ok:false,error:code},{status:res.status});
 }
 const state=project(data);
 return Response.json(send?{ok:true,state}:state);
}
window.voiceUpRoundSDK=Object.freeze({request});
})();
