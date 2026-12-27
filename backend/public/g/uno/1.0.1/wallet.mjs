const badge=document.createElement('output');
badge.dir='ltr';
badge.setAttribute('aria-label','رصيد حساب VoiceUp');
badge.style.cssText='position:fixed;z-index:2147483000;top:6px;left:7px;max-width:55vw;overflow:hidden;white-space:nowrap;pointer-events:none;border:1px solid #fbd77c77;border-radius:20px;padding:5px 10px;background:#180e28ee;color:#ffdf88;font:bold 13px system-ui;box-shadow:0 2px 8px #0004';
badge.textContent='— COIN';
document.body.append(badge);
let busy=false;
async function refreshBalance(){
  if(busy||document.hidden)return;
  busy=true;
  try{
    const r=await fetch('/arcade/wallet',{credentials:'same-origin',mode:'same-origin',redirect:'error',cache:'no-store',signal:AbortSignal.timeout(8000)});
    if(!r.ok)throw Error();
    const value=await r.json();
    if(value.currency!=='COIN'||!Number.isFinite(value.balance))throw Error();
    badge.textContent=value.balance.toLocaleString('en-US',{maximumFractionDigits:6})+' COIN';
  }catch{badge.textContent='— COIN'}finally{busy=false}
}
document.addEventListener('visibilitychange',refreshBalance);
setInterval(refreshBalance,15000);
refreshBalance();
