(() => {
  let ws, last, retry;
  const observers = new Set(), pending = new Map();
  const notify = snap => {last=snap; for(const observer of observers) observer(snap)};
  function start() {
    if (ws && (ws.readyState===0 || ws.readyState===1)) return;
    ws=new WebSocket(new URL('/ws',location.href).href.replace(/^http/,'ws'));
    ws.addEventListener('message',event=>{
      const x=JSON.parse(event.data);
      if(x.type==='snapshot') notify(x.payload);
      else if(pending.has(x.id)){
        const job=pending.get(x.id); pending.delete(x.id);
        if(x.type==='ack') job.resolve(); else job.reject(Error(x.code));
      }
    });
    ws.addEventListener('close',()=>{
      if(last) notify({...last,connected:false});
      for(const p of pending.values()) p.reject(Error('connection_lost'));
      pending.clear();
      if(observers.size) retry=setTimeout(start,300);
    });
  }
  window.voiceUpWheelTransport = {
    subscribe(fn){
      observers.add(fn); if(last) fn(last); start();
      return ()=>{observers.delete(fn); if(!observers.size){clearTimeout(retry);ws?.close();}};
    },
    spin(version){
      if(ws?.readyState!==1) return Promise.reject(Error('not_connected'));
      const id=crypto.randomUUID();
      return new Promise((resolve,reject)=>{pending.set(id,{resolve,reject});ws.send(JSON.stringify({type:'spin',id,version}));});
    }
  };
})();
