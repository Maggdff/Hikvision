export function coherentSnapshot(next,previous,kind) {
  if(!next || typeof next.viewerUid!=='string' || next.connected!==true || !next.game ||
     next.game.kind!==kind || typeof next.game.id!=='string' ||
     !Number.isSafeInteger(next.game.version) || next.game.version<0) return false;
  return !previous || (previous.viewerUid===next.viewerUid && previous.game.id===next.game.id && previous.game.version<=next.game.version);
}
export function createArcadeTransport(url,kind) {
  if(url.protocol!=='https:' || url.origin!==location.origin)throw Error('arcade_https_required');
  const subscribers=new Set();
  let latest, timer, polling=false,sending=false,failures=0;
  function publish(value){ latest=value; for(const f of subscribers)f(value); }
  async function update(action){
    const response=await fetch('/arcade/table',{
      method:action?'POST':'GET',credentials:'same-origin',mode:'same-origin',
      cache:'no-store',redirect:'error',signal:AbortSignal.timeout(9000),
      ...(action?{headers:{'Content-Type':'application/json'},body:JSON.stringify(action)}:{})
    });
    const payload=await response.json();
    if(!response.ok)throw Error(payload.error||'arcade_request_failed');
    if(!coherentSnapshot(payload,latest,kind))return;
    const changed=latest && payload.game.version>latest.game.version;
    failures=0;
    if(!latest?.connected || changed)publish(payload);
    if(changed)window.dispatchEvent(new CustomEvent('vu-played',{detail:payload.game.status}));
  }
  function schedule(ms){
    clearTimeout(timer);
    if(subscribers.size&&!document.hidden)timer=setTimeout(poll,ms);
  }
  async function poll(){
    if(polling||sending||!subscribers.size||document.hidden)return;
    polling=true;
    try{await update()}catch{
      failures++;
      if(latest?.connected)publish({...latest,connected:false});
    }finally{polling=false;schedule(Math.min(8000,1100*2**Math.min(3,failures)))}
  }
  const wake=()=>schedule(0);
  return {
    subscribe(f){
      subscribers.add(f);if(latest)f(latest);
      document.addEventListener('visibilitychange',wake);wake();
      return ()=>{subscribers.delete(f);if(!subscribers.size){clearTimeout(timer);document.removeEventListener('visibilitychange',wake)}};
    },
    async action(request){
      if(sending||!latest?.connected||request.version!==latest.game.version)throw Error('arcade_disconnected');
      sending=true;
      try{await update(request)}finally{sending=false;schedule(0)}
    }
  };
}
