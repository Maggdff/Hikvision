(() => {
  const subscribers = new Set();
  let latest, timer, polling = false, busy = false;
  async function request(path, options) {
    const response = await fetch('/arcade/coin'+path, {
      cache: 'no-store', credentials: 'same-origin', redirect: 'error',
      signal: AbortSignal.timeout(9000), ...options,
    });
    if (!response.ok) throw Error('cat_request_rejected');
    return response.json();
  }
  function publish(value) {
    latest = value;
    for (const callback of subscribers) callback(value);
  }
  async function refresh() {
    if (polling || busy || document.hidden || subscribers.size === 0) return;
    polling = true;
    try { publish(await request('')); }
    catch { if (latest) publish({...latest,connected:false}); }
    finally {polling=false;}
  }
  window.voiceUpCatGlobalTransport = {
    subscribe(callback) {
      subscribers.add(callback);
      if (latest) callback(latest);
      timer ??= setInterval(refresh, 1100);
      refresh();
      return () => {
        subscribers.delete(callback);
        if (subscribers.size === 0) {clearInterval(timer);timer=undefined;}
      };
    },
    async action(action) {
      if (busy || !latest?.connected) throw Error('cat_not_ready');
      busy = true;
      try {
        const snapshot = await request('/bet', {
          method:'POST', headers:{'Content-Type':'application/json','Idempotency-Key':crypto.randomUUID()},
          body:JSON.stringify(action),
        });
        publish(snapshot);
      } finally {busy=false;refresh();}
    },
  };
})();
