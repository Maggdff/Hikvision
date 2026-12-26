(()=>{
  let ws,last,reconnect,closed=false;
  const subs=new Set(), pending=new Map();
  const publish=value=>{last=value;for(const s of subs)s(value);};
  function open(){
    if(ws||closed||!subs.size)return;
    ws=new WebSocket(new URL('/ws',location.href).href.replace(/^http/,'ws'));
    ws.onmessage=event=>{
      const x=JSON.parse(event.data);
      if(x.type==='state'){publish(x.snapshot);return;}
      const waiter=pending.get(x.id);
      if(!waiter)return;
      pending.delete(x.id);clearTimeout(waiter.timer);
      if(x.type==='ack')waiter.resolve();else waiter.reject(Error(x.code||'fixture_failure'));
    };
    ws.onclose=()=>{
      ws=null;
      if(last)publish({...last,connected:false});
      for(const p of pending.values()){clearTimeout(p.timer);p.reject(Error('fixture_disconnected'));}
      pending.clear();
      if(!closed&&subs.size)reconnect=setTimeout(open,400);
    };
  }
  window.voiceUpCatGlobalTransport={
    subscribe(f){closed=false;subs.add(f);if(last)f(last);open();
      return ()=>{subs.delete(f);if(!subs.size){closed=true;clearTimeout(reconnect);ws?.close();}};},
    action(action){
      if(ws?.readyState!==WebSocket.OPEN)return Promise.reject(Error('fixture_disconnected'));
      const id=crypto.randomUUID();
      return new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>{pending.delete(id);reject(Error('fixture_timeout'));},5000);
        pending.set(id,{resolve,reject,timer});ws.send(JSON.stringify({type:'action',id,action}));
      });
    }
  };
})();
