import wsPlugin from '@fastify/websocket';
import type { FastifyInstance, FastifyRequest } from 'fastify';
import type { WebSocket } from 'ws';
import { badRequest, forbidden, HttpError } from '../errors.js';
import type { ArcadeAccess } from './access.js';
import { parseCatRequest, type CatTableService } from '../games/cat-table.js';
import type { CoinArcadeService } from '../games/coin-arcade.js';
import type { ArcadeWallet } from './wallet.js';
import { ARCADE_SESSION_TTL_SECONDS, SS_COOKIE } from './access.js';

type Connection = {socket:WebSocket; poll:()=>Promise<void>; group:string; uid:string; closing:boolean};
const limited=(s:string)=>s.length<=128 && /^[A-Za-z0-9_-]+$/.test(s);
function reqOrigin(req:FastifyRequest) {
  if(req.protocol!=='https' && !(process.env.VERCEL==='1' && req.headers['x-forwarded-proto']==='https')) throw forbidden('arcade_transport_required');
  const origin=new URL('https://'+req.host).origin;
  if(origin!=='https://'+req.host) throw forbidden('arcade_transport_required');
  return origin;
}
const caught=(error:unknown)=>error instanceof HttpError ? error.code : 'arcade_request_failed';

/** Explicit staging option. All game pages must have separate trusted HTTPS origins. */
export function registerArcadeGateway(app:FastifyInstance,access:ArcadeAccess,wallet?:Pick<ArcadeWallet,'balance'>,
  coin?: { hunters?: import('../games/hunters.js').Hunters; rounds: CoinArcadeService; cat: CatTableService; assertEnabled(slug: string, uid: string): Promise<void> }) {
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
      // Android WebView.postUrl can serialize the initial native navigation's
      // opaque origin as "null". Only the single-use form may use this path.
      // The grant remains bound to the exact host, game and release.
      const h=req.headers;
      const nativeStart=h.origin==='null' && !h.referer &&
        (!h['sec-fetch-site'] || h['sec-fetch-site']==='none') &&
        (!h['sec-fetch-mode'] || h['sec-fetch-mode']==='navigate') &&
        (!h['sec-fetch-dest'] || h['sec-fetch-dest']==='document') &&
        /Android/i.test(h['user-agent']??'') && /; wv\)/i.test(h['user-agent']??'');
      if(h.origin && h.origin!==origin && !nativeStart) throw forbidden('arcade_origin_forbidden');
      const contentType=req.headers['content-type']??'';
      if(contentType.split(';')[0] !== 'application/x-www-form-urlencoded') throw badRequest('invalid_request');
      const session=await access.exchange(origin,req.body);
      return reply.header('Cache-Control','private, no-store').header('Referrer-Policy','no-referrer')
        .header('Set-Cookie',`${SS_COOKIE}=${session.token}; Secure; HttpOnly; SameSite=Strict; Path=/; Max-Age=${ARCADE_SESSION_TTL_SECONDS}`)
        .redirect(session.entryPath,303);
    });

    gateway.route({
      method:['GET','POST'], url:'/arcade/table', bodyLimit:4096,
      async handler(req,reply) {
        const origin=reqOrigin(req);
        if ((req.method==='POST' || req.headers.origin) && req.headers.origin!==origin)
          throw forbidden('arcade_origin_forbidden');
        reply.header('Cache-Control','private, no-store');
        const scope=await access.session(req.headers.cookie,origin);
        if(req.method==='POST') await access.action(scope,req.body);
        const game=await access.snapshot(scope);
        return {game,viewerUid:scope.uid,connected:true};
      },
    });

    if(wallet) gateway.get('/arcade/wallet',async(req,reply)=>{
      const origin=reqOrigin(req);
      if(req.headers.origin && req.headers.origin!==origin) throw forbidden('arcade_origin_forbidden');
      const scope=await access.session(req.headers.cookie,origin);
      await access.snapshot(scope);
      reply.header('Cache-Control','private, no-store');
      return wallet.balance(scope);
    });
    if (coin) {
      if(coin.hunters) gateway.route({method:['GET','POST'],url:'/arcade/hunt',bodyLimit:256,async handler(req,reply){
        const origin=reqOrigin(req);
        if((req.method==='POST'||req.headers.origin)&&req.headers.origin!==origin) throw forbidden('arcade_origin_forbidden');
        const scope=await access.coinSession(req.headers.cookie,origin);
        if(scope.gameId!=='dragon-hunters')throw forbidden('wrong_game');
        await coin.assertEnabled(scope.gameId,scope.uid);
        reply.header('Cache-Control','private, no-store');
        if(req.method==='POST'&&!req.body)throw badRequest('invalid_shot');
        return coin.hunters!.play(scope.uid,req.method==='POST'?req.body:undefined,req.headers['idempotency-key']);
      }});
      gateway.get('/arcade/coin', async (req, reply) => {
        const origin = reqOrigin(req);
        if (req.headers.origin && req.headers.origin !== origin) throw forbidden('arcade_origin_forbidden');
        const scope = await access.coinSession(req.headers.cookie, origin);
        reply.header('Cache-Control', 'private, no-store');
        if (scope.gameId === 'cat') return {
          connected: true, identity: { uid: scope.uid, mode: 'account' }, state: await coin.cat.state(scope.uid),
        };
        return coin.rounds.state(scope.gameId, scope.uid);
      });
      gateway.post('/arcade/coin/bet', { bodyLimit: 512 }, async (req, reply) => {
        const origin = reqOrigin(req);
        if (req.headers.origin !== origin) throw forbidden('arcade_origin_forbidden');
        const scope = await access.coinSession(req.headers.cookie, origin);
        await coin.assertEnabled(scope.gameId, scope.uid);
        if (!req.body || typeof req.body !== 'object' || Array.isArray(req.body)) throw badRequest('invalid_bet');
        const { roundId, selection, amount, type, item, group } = req.body as Record<string, unknown>;
        reply.header('Cache-Control', 'private, no-store');
        if (scope.gameId === 'cat') {
          const request = parseCatRequest(roundId, req.headers['idempotency-key']);
          if (!request) throw badRequest('invalid_bet');
          let state;
          switch (type) {
            case 'bet': state = await coin.cat.bet(scope.uid, item, amount, request); break;
            case 'betGroup': state = await coin.cat.betGroup(scope.uid, group, amount, request); break;
            case 'clear': state = await coin.cat.clear(scope.uid, request); break;
            default: throw badRequest('invalid_bet');
          }
          return { connected: true, identity: { uid: scope.uid, mode: 'account' }, state };
        }
        return coin.rounds.bet(scope.gameId, scope.uid, { roundId, selection, amount }, req.headers['idempotency-key']);
      });
    }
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
