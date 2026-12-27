/** Http loopback fixture, not a production route; only synthetic COIN ledger. */
import {createServer} from 'node:http';
import {randomBytes} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {createRequire} from 'node:module';
import {join} from 'node:path';
import {createFixture,fixturePlayers} from './fixture.mjs';
const require=createRequire(new URL('../arcade-local-preview/package.json',import.meta.url));
const {WebSocketServer}=require('ws');
import {fileURLToPath} from 'node:url';
const base=fileURLToPath(new URL('../../../../review/cat/',import.meta.url));
const lookup=new Map();
async function inventory(dir,path=''){
  for(const entry of await readdir(dir,{withFileTypes:true})){
    const file=join(dir,entry.name);
    if(entry.isFile())lookup.set(path+'/'+entry.name,file);
    else if(entry.isDirectory())await inventory(file,path+'/'+entry.name);
  }
}
await inventory(base);
lookup.set('/sandbox-transport.js',fileURLToPath(new URL('./transport.js',import.meta.url)));
const port=Number(process.env.CAT_PREVIEW_PORT||48128);
const origin='http://127.0.0.1:'+port;
const start=Date.now();
const debased=Math.floor(start/30000)*30000+5000; // 17s to reveal, safe test fixture.
const f=await createFixture({clock:()=>debased+(Date.now()-start)});
const keys=new Map(fixturePlayers.map(uid=>[randomBytes(18).toString('base64url'),uid]));
const contentType={js:'text/javascript',mjs:'text/javascript',png:'image/png',jpg:'image/jpeg',svg:'image/svg+xml',webp:'image/webp',woff2:'font/woff2',css:'text/css',html:'text/html',wav:'audio/wav',mp3:'audio/mpeg'};
const web=createServer(async(req,res)=>{
  try{
    if(req.headers.host!=='127.0.0.1:'+port){res.writeHead(404).end();return;}
    const path=new URL(req.url,origin).pathname;
    const login=path.match(/^\/preview\/(a|b)$/);
    if(req.method==='POST'&&login&&req.headers.origin===origin){
      const key=[...keys].find(([,uid])=>uid==='sample-'+login[1])?.[0];
      if(!key){res.writeHead(404).end();return;}
      res.writeHead(303,{'Location':'/?game=cat','Set-Cookie':'catfixture='+key+'; HttpOnly; SameSite=Strict; Path=/; Max-Age=1800','Cache-Control':'no-store'}).end();
      return;
    }
    if(req.method!=='GET'){res.writeHead(404).end();return;}
    if(path==='/preview'){
      res.writeHead(200,{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store',
        'Content-Security-Policy':"default-src 'none'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'"})
       .end('<!doctype html><html lang="ar" dir="rtl"><meta charset="utf-8"><title>تجربة القط الجشع</title><h1>الطاولة العامة: تجربة محلية</h1><p>رصيد افتراضي فقط.</p><form method="post" action="/preview/a"><button>دخول اللاعب التجريبي أ</button></form><form method="post" action="/preview/b"><button>دخول اللاعب التجريبي ب</button></form></html>');
      return;
    }
    const index=path==='/'||path==='/index.html';
    const file=lookup.get(index?'/index.html':path);
    if(!file){res.writeHead(404).end();return;}
    const bytes=await readFile(file);
    const body=bytes;
    res.writeHead(200,{'content-type':contentType[file.split('.').at(-1)]||'application/octet-stream','cache-control':/\.(png|jpe?g|webp|svg|woff2|wav|mp3|css)$/i.test(file)?'no-cache':'no-store',
      'permissions-policy':'camera=(), microphone=(), geolocation=()',
      'content-security-policy':"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self' ws://127.0.0.1:"+port+"; frame-ancestors 'none'; object-src 'none'; base-uri 'none';"}).end(body);
  }catch{res.writeHead(500).end();}
});
const wss=new WebSocketServer({noServer:true,maxPayload:1024,perMessageDeflate:false});
web.on('upgrade',(req,socket,head)=>{
  if(req.url!=='/ws'||req.headers.host!=='127.0.0.1:'+port||req.headers.origin!==origin||wss.clients.size>=8){socket.destroy();return;}
  const token=req.headers.cookie?.match(/(?:^|; )catfixture=([A-Za-z0-9_-]{24})(?:;|$)/)?.[1];
  const uid=Date.now()-start<1800000&&keys.get(token);
  if(!uid){socket.destroy();return;}
  wss.handleUpgrade(req,socket,head,ws=>{ws.fixtureUid=uid;wss.emit('connection',ws);});
});
const send=(ws,obj)=>{if(ws.readyState===1&&ws.bufferedAmount<65536)ws.send(JSON.stringify(obj));};
const publish=async ws=>{if(ws.readyState!==1)return;
  const state=await f.state(ws.fixtureUid);
  send(ws,{type:'state',snapshot:{state,identity:{uid:ws.fixtureUid,mode:'synthetic'},connected:true}});
};
const broadcast=()=>Promise.all([...wss.clients].map(publish));
let refreshing=false;
const timer=setInterval(()=>{
  if(Date.now()-start>=1800000){for(const ws of wss.clients)ws.close(1008);return;}
  if(refreshing)return;refreshing=true;
  // Advance/settle the common table even before any viewers arrive.
  (wss.clients.size ? broadcast() : f.state(fixturePlayers[0])).catch(()=>{}).finally(()=>{refreshing=false});
},600);
timer.unref();
wss.on('connection',ws=>{
  let pending=false,last=0;
  ws.on('error',()=>{});
  ws.on('message',(body,binary)=>{
    if(binary)return;
    let x;try{x=JSON.parse(body.toString());}catch{return;}
    if(!x||x.type!=='action'||typeof x.id!=='string')return;
    const id=x.id;
    if(pending||Date.now()-last<120){send(ws,{type:'error',id,code:'busy'});return;}
    pending=true;last=Date.now();
    void f.action(ws.fixtureUid,x.action,id).then(async()=>{
      send(ws,{type:'ack',id}); await broadcast();
    }).catch(e=>send(ws,{type:'error',id,code:e.code??'fixture_failure'})).finally(()=>{pending=false});
  });
  publish(ws).catch(()=>ws.close(1011));
});
web.listen(port,'127.0.0.1',()=>console.log(JSON.stringify({origin,players:fixturePlayers.map(uid=>[null,uid])})));
function shutdown(){clearInterval(timer);for(const ws of wss.clients)ws.terminate();web.close();void f.close().then(()=>process.exit(0));}
process.once('SIGTERM',shutdown);process.once('SIGINT',shutdown);
