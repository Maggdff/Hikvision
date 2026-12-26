export function arcadeSocketUrl(url) {
  return url.protocol==='https:' && !url.username && !url.password ? 'wss://'+url.host+'/arcade/socket' : null;
}
export function coherentSnapshot(next,previous,kind) {
  if(!next || typeof next.viewerUid!=='string' || next.connected!==true || !next.game ||
     next.game.kind!==kind || typeof next.game.id!=='string' ||
     !Number.isSafeInteger(next.game.version) || next.game.version<0) return false;
  return !previous || (previous.viewerUid===next.viewerUid && previous.game.id===next.game.id && previous.game.version<=next.game.version);
}
export function createArcadeTransport(url,kind,{Socket=globalThis.WebSocket,uuid=()=>crypto.randomUUID()}={}) {
  const socketUrl=arcadeSocketUrl(url);
  if(!socketUrl) throw new Error('arcade_https_required');
  const subscribers=new Set(), actions=new Map();
  let socket,retry,latest,attempt=0;
  const emit=snapshot=>{latest=snapshot;for(const f of subscribers) f(snapshot);};
  function rejectAll() {
    for(const p of actions.values()) {clearTimeout(p.timeout);p.reject(Error('arcade_disconnected'));}
    actions.clear();
  }
  function connect() {
    if(!subscribers.size || socket) return;
    const own=new Socket(socketUrl);socket=own;
    own.addEventListener('message',event=>{
      if(socket!==own || typeof event.data!=='string' || event.data.length>2_000_000) return;
      let msg;
      try {msg=JSON.parse(event.data);}catch{return;}
      if(msg?.type==='snapshot' && coherentSnapshot(msg.payload,latest,kind)){
        const changed=latest&&msg.payload.game.version>latest.game.version
        attempt=0; emit(msg.payload);
        if(changed&&typeof window!=='undefined')window.dispatchEvent(new CustomEvent('vu-played',{detail:msg.payload.game.status}))
        return;
      }
      if(msg?.type!=='ack' && msg?.type!=='error') return;
      const item=actions.get(msg.id);
      if(!item) return;
      clearTimeout(item.timeout);actions.delete(msg.id);
      if(msg.type==='ack') item.resolve(); else item.reject(new Error(msg.code??'arcade_request_failed'));
    });
    own.addEventListener('close',event=>{
      if(socket!==own) return;
      socket=undefined;rejectAll();
      if(latest) emit({...latest,connected:false});
      if(subscribers.size && event.code!==1008 && attempt<8){
        const delay=Math.min(8000,300*2**attempt++);
        retry=setTimeout(connect,delay);
      }
    });
  }
  const action=request=>{
    if(socket?.readyState!==1 || !latest?.connected) return Promise.reject(Error('arcade_disconnected'));
    return new Promise((resolve,reject)=>{
      const id=uuid();
      const timeout=setTimeout(()=>{actions.delete(id);reject(Error('arcade_timeout'));},6000);
      actions.set(id,{resolve,reject,timeout});
      try {socket.send(JSON.stringify({type:'action',id,action:request}));}
      catch(error) {clearTimeout(timeout);actions.delete(id);reject(error);}
    });
  };
  return {
    subscribe(f){subscribers.add(f);if(latest)f(latest);connect();return ()=>{subscribers.delete(f);if(!subscribers.size){clearTimeout(retry);const old=socket;socket=undefined;old?.close();rejectAll();}};},
    action,
    spin(version){return action({type:'spin',version});}
  };
}
