import wsPlugin from '@fastify/websocket';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import type { WebSocket } from 'ws';
import { badRequest, forbidden, HttpError } from '../errors.js';
import type { ArcadeAccess } from './access.js';
import type { ArcadeWallet } from './wallet.js';
import { ARCADE_SESSION_TTL_SECONDS, SS_COOKIE } from './access.js';

type Connection = {socket:WebSocket; poll:()=>Promise<void>; group:string; uid:string; closing:boolean};
const limited=(s:string)=>s.length<=128 && /^[A-Za-z0-9_-]+$/.test(s);
function reqOrigin(req:FastifyRequest) {
  if(req.protocol!=='https') throw forbidden('arcade_transport_required');
  const origin=new URL('https://'+req.host).origin;
  if(origin!=='https://'+req.host) throw forbidden('arcade_transport_required');
  return origin;
}
const caught=(error:unknown)=>error instanceof HttpError ? error.code : 'arcade_request_failed';

/** Explicit staging option. All game pages must have separate trusted HTTPS origins. */
export function registerArcadeGateway(app:FastifyInstance,access:ArcadeAccess,wallet?:Pick<ArcadeWallet,'balance'>) {
  void app.register(async gateway=>{
    await gateway.register(wsPlugin,{options:{maxPayload:4096,perMessageDeflate:false}});
    gateway.addContentTypeParser('application/x-www-form-urlencoded',{parseAs:'string',bodyLimit:2048},(_req,value,done)=>{
      try {
        const fields=new URLSearchParams(String(value));
        if([...fields.keys()].length!==3||['slug','version','grant'].some(k=>fields.getAll(k).length!==1)) return done(badRequest('invalid_request'));
        done(null,Object.fromEntries(fields));
      } catch { done(badRequest('invalid_request')); }
    });

    gateway.post('/arcade/session',{bodyLimit:2048},async (req,reply)=>{
      const origin=reqOrigin(req);
      if(req.headers.origin && req.headers.origin !== origin) throw forbidden('arcade_origin_forbidden');
      const contentType=req.headers['content-type']??'';
      if(contentType.split(';')[0] !== 'application/x-www-form-urlencoded') throw badRequest('invalid_request');
      const session=await access.exchange(origin,req.body);
      return reply.header('Cache-Control','private, no-store').header('Referrer-Policy','no-referrer')
        .header('Set-Cookie',`${SS_COOKIE}=${session.token}; Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age=${ARCADE_SESSION_TTL_SECONDS}`)
        .redirect(session.entryPath,303);
    });

    if(wallet) gateway.get('/arcade/wallet',async(req,reply)=>{
      const origin=reqOrigin(req);
      if(req.headers.origin && req.headers.origin!==origin) throw forbidden('arcade_origin_forbidden');
      const scope=await access.session(req.headers.cookie,origin);
      await access.snapshot(scope);
      reply.header('Cache-Control','private, no-store');
      return wallet.balance(scope);
    });
    const clients=new Set<Connection>();
    const roomCapacity=12, globalCapacity=300, perUserCapacity=3;
    gateway.addHook('preClose',async()=>{for(const client of clients) client.socket.close(1001,'server_stopping');});
    gateway.get('/arcade/socket',{
      websocket:true,
      preValidation:async(req)=>{
        const origin=reqOrigin(req);
        if(req.headers.origin!==origin) throw forbidden('arcade_origin_forbidden');
        await access.session(req.headers.cookie,origin);
      },
    },(socket,req)=>{
      const origin=reqOrigin(req);
      const cookie=req.headers.cookie;
      let pending=false;
      let polling=false;
      let previousVersion=-1;
      let nextAction=0;
      let pong=true;
      let client:Connection|undefined;
      let keepalive:ReturnType<typeof setInterval>|undefined;
      let timer:ReturnType<typeof setTimeout>|undefined;
      function emit(obj:unknown) {
        if(socket.readyState!==1) return;
        if(socket.bufferedAmount>512_000) { socket.close(1013,'disconnected'); return; }
        socket.send(JSON.stringify(obj));
      }
      function close(status=1008){
        if(client) client.closing=true;
        if(socket.readyState===1) socket.close(status,'arcade_session_ended');
      }
      const start=access.session(cookie,origin).then(scope=>{
        if(socket.readyState!==1) throw new Error('disconnected');
        const group=scope.gameId+':'+scope.contextId;
        if(clients.size>=globalCapacity || [...clients].filter(c=>c.uid===scope.uid).length>=perUserCapacity ||
           [...clients].filter(c=>c.group===group).length>=roomCapacity) { close(1013); throw new Error('capacity'); }
        client={socket,poll:()=>poll(),group,uid:scope.uid,closing:false};
        clients.add(client);
        return scope;
      });
      async function poll(force=false) {
        if(polling||socket.readyState!==1||client?.closing) return;
        polling=true;
        try{
          const cached=await start;
          // Revalidate expiration/revocation and active release. State is projected per recipient,
          // never forwarded from the actor’s action response to other participants.
          const scope=await access.session(cookie,origin);
          if(scope.uid!==cached.uid||scope.contextId!==cached.contextId||scope.version!==cached.version) return close();
          const game=await access.snapshot(scope);
          if(force || game.version!==previousVersion) {
            emit({type:'snapshot',payload:{game,viewerUid:scope.uid,connected:true}});
            previousVersion=game.version;
          }
        }catch(error) { close(error instanceof HttpError ? 1008 : 1011); }
        finally { polling=false; }
      }
      socket.on('message',(bytes,binary)=>{
        if(binary) return close(1003);
        let message: {id?:unknown;type?:unknown;action?:unknown};
        try { const input=JSON.parse(bytes.toString()); if(!input || typeof input!=='object' || Array.isArray(input)) return; message=input; }
        catch { return; }
        if(message.type==='sync') { void poll(true); return; }
        if(message.type!=='action' || typeof message.id!=='string' || !limited(message.id)) return;
        const id=message.id;
        if(pending||Date.now()<nextAction) {emit({type:'error',id,code:'busy'});return;}
        pending=true;nextAction=Date.now()+150;
        void (async()=>{
          try {
            const initial=await start;
            const scope=await access.session(cookie,origin);
            if(scope.uid!==initial.uid||scope.contextId!==initial.contextId||scope.version!==initial.version) return close();
            await access.action(scope,message.action);
            emit({type:'ack',id});
            if(client) for(const other of clients) if(other.group===client.group) void other.poll();
          } catch(error) {
            emit({type:'error',id,code:caught(error)});
            if(error instanceof HttpError && [401,403,404].includes(error.status)) void poll(true);
          } finally {pending=false;}
        })();
      });
      socket.on('error',()=>close(1011));
      socket.on('pong',()=>{pong=true;});
      socket.on('close',()=>{
        if(client) clients.delete(client);
        if(keepalive) clearInterval(keepalive);
        if(timer) clearTimeout(timer);
      });
      function next() {timer=setTimeout(()=>{void poll().finally(()=>{if(socket.readyState===1) next()});},2500);}
      void start.then(async()=>{
        keepalive=setInterval(()=>{if(!pong) socket.terminate(); else {pong=false;socket.ping();}},25_000);
        await poll(true);
        if(socket.readyState===1) next();
      }).catch(()=>close());
    });
  });
}
