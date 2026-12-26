/** Cookie-only connection for the four shared-round previews. Never accepts an identity or URL. */
(() => {
 const local=location.protocol==='http:'&&location.hostname==='127.0.0.1'
 if(!local&&location.protocol!=='https:')throw Error('arcade_https_required')
 const paths=new Map([['/api/session','GET'],['/api/enter','POST'],['/api/refill','POST']])
 const sdk=Object.freeze({
  socket(){
   return new WebSocket((local?'ws://':'wss://')+location.host+'/ws')
  },
  request(path:string,options:RequestInit={}){
   const method=options.method||'GET'
   if(paths.get(path)!==method)throw Error('arcade_request_denied')
   return fetch(path,{method,body:options.body,signal:options.signal,
    headers:method==='POST'?{'Content-Type':'application/json'}:{},
    credentials:'same-origin',mode:'same-origin',redirect:'error',referrerPolicy:'same-origin',cache:'no-store'})
  }
 })
 Object.defineProperty(window,'voiceUpRoundSDK',{value:sdk})
})()
