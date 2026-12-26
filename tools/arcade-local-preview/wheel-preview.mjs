import {createServer} from 'node:http';
import {randomInt,randomBytes} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {join,resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {PGlite} from '@electric-sql/pglite';
import {WebSocketServer} from 'ws';

const root=resolve(process.argv[2]??join(import.meta.dirname,'../..'));
const backend=join(root,'backend');
const {GameService}=await import(pathToFileURL(join(backend,'dist/games/service.js')));
const {ArcadeWheel}=await import(pathToFileURL(join(backend,'dist/arcade/wheel.js')));
const db=new PGlite();
await db.exec('CREATE TABLE rooms(id uuid PRIMARY KEY); CREATE TABLE dm_blocks(blocker_uid text,blocked_uid text);');
for(const path of ['013_games','015_game_kinds','017_public_games','039_private_games']) await db.exec(await readFile(join(backend,'migrations',path+'.sql'),'utf8'));
const sql=async(...args)=>{const r=await db.query(...args);return {...r,rowCount:r.rows.length||r.affectedRows||0}};
const service=new GameService({query:sql,connect:async()=>({query:sql,release(){}})}, {},()=>randomInt(0x100000000)/0x100000000);
const players=['Player1','Player2'];
const {id}=await service.create(players[0],null,'wheel');
await service.join(players[1],id);
await service.start(players[0],id);
const arcade=new ArcadeWheel(service);
const previewKeys=new Map(players.map(uid=>[randomBytes(18).toString('base64url'),uid]));
const port=48112;
const origin='http://127.0.0.1:'+port;
const scopes=new Map(players.map(uid=>[uid,{uid,gameId:'wheel',version:'preview',contextId:id,origin}]));
const wss=new WebSocketServer({noServer:true, maxPayload:2048});
let queued=Promise.resolve();
function serial(job){const task=queued.then(job);queued=task.catch(()=>{});return task;}
async function fileMap(dir,base=''){
  const out=new Map();
  for(const item of await readdir(dir,{withFileTypes:true})) {
    if(item.isFile()) out.set(base+'/'+item.name,join(dir,item.name));
    else if(item.isDirectory()) for(const [a,b] of await fileMap(join(dir,item.name),base+'/'+item.name)) out.set(a,b);
  }
  return out;
}
const files=await fileMap(join(root,'web-arcade/wheel/dist'));
const types={js:'text/javascript',css:'text/css',html:'text/html',webp:'image/webp',ogg:'audio/ogg',mp3:'audio/mpeg',png:'image/png',woff2:'font/woff2',svg:'image/svg+xml'};
const s=createServer(async(req,res)=>{
  try{
    const path=new URL(req.url,origin).pathname;
    const index=path==='/' || path==='/index.html';
    const f=files.get(index?'/index.html':path) ?? (path==='/preview-transport.js'?join(import.meta.dirname,'wheel-preview-transport.js'):undefined);
    if(!f || req.method!=='GET'){res.writeHead(404).end();return;}
    let bytes=await readFile(f);
    if(index) bytes=String(bytes).replace('<meta charset=','<script src="/preview-transport.js"></script>\n<meta charset=');
    res.writeHead(200,{'content-type':types[f.split('.').at(-1)]||'application/octet-stream','cache-control':'no-store','referrer-policy':'no-referrer'}).end(bytes);
  } catch { res.writeHead(500).end(); }
});
s.on('upgrade',(req,socket,head)=>{
  if(req.url!=='/ws' || req.headers.origin!==origin){socket.destroy();return;}
  const key=req.headers.cookie?.match(/(?:^|; )preview=([A-Za-z0-9_-]{24})(?:;|$)/)?.[1];
  const uid=previewKeys.get(key);
  if(!uid){socket.destroy();return;}
  wss.handleUpgrade(req,socket,head,ws=>{ws.viewer=uid;wss.emit('connection',ws);});
});
async function snapshot(ws){
  if(ws.readyState===1) ws.send(JSON.stringify({type:'snapshot',payload:{game:await arcade.snapshot(scopes.get(ws.viewer)),viewerUid:ws.viewer,connected:true}}));
}
async function broadcast(){for(const ws of wss.clients) await snapshot(ws);}
wss.on('connection',ws=>{
  ws.on('error',()=>{});
  serial(()=>snapshot(ws)).catch(()=>ws.close(1011));
  ws.on('message',bytes=>{serial(async()=>{
    let req;
    try {
      req=JSON.parse(bytes.toString());
      if(req?.type!=='spin' || typeof req.id!=='string' || req.id.length>36) return;
      await arcade.spin(scopes.get(ws.viewer),{version:req.version});
      ws.send(JSON.stringify({type:'ack',id:req.id}));
      await broadcast();
    } catch(err) { if(req?.id && ws.readyState===1) ws.send(JSON.stringify({type:'error',id:req.id,code:err.code??'preview_error'})); }
  }).catch(()=>ws.close(1011));});
});
const timer=setInterval(()=>{if(wss.clients.size) serial(broadcast).catch(()=>{});},1000);
timer.unref();
s.listen(port,'127.0.0.1',()=>console.log(JSON.stringify({origin,id,players:[...previewKeys]})));

