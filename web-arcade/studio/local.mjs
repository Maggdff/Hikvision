// Local QA only. No application URL, database, wallets, Firebase or remote clients.
import {createServer} from 'node:http'
import {readFile} from 'node:fs/promises'
import {randomInt} from 'node:crypto'
import {WebSocketServer} from '../../backend/node_modules/ws/wrapper.mjs'
import {ENGINES} from '../../backend/dist/games/registry.js'
const games=new Map(),rng=()=>randomInt(0x100000000)/0x100000000
const seats=['Alice','Bob']
const server=createServer(async(req,res)=>{
 try{
  const url=new URL(req.url,'http://127.0.0.1')
  const m=url.pathname.match(/^\/g\/([a-z]+)\/review\/([\w./-]*)$/)
  if(!m||!games.has(m[1])||m[2].includes('..'))throw Error()
  const file=m[2]||'index.html'
  const mime={html:'text/html; charset=utf-8',js:'text/javascript',mjs:'text/javascript',css:'text/css',svg:'image/svg+xml',woff2:'font/woff2',png:'image/png',webp:'image/webp',glb:'model/gltf-binary',json:'application/json'}
  let data=await readFile(new URL('../review/'+m[1]+'/'+file,import.meta.url))
  if(file==='voiceup-arcade/boot.mjs')data=Buffer.from(`import {createArcadeTransport} from './transport.mjs'
   const kind=location.pathname.split('/')[2],user=location.search==='?b'?'Bob':'Alice'
   class QA extends WebSocket{constructor(){super('ws://'+location.host+'/'+kind+'/'+user)}}
   const t=createArcadeTransport(new URL('https://localhost/'),kind,{Socket:QA})
   t.subscribe(s=>window.qaState=s)
   window.voiceUpArcadeTransport=window.voiceUpWheelTransport=window.voiceUpGameTransport=t`)
  res.writeHead(200,{'content-type':mime[file.split('.').pop()]||'application/octet-stream','Permissions-Policy':'camera=(), microphone=()'}).end(data)
 }catch{res.writeHead(404).end()}
})
const wss=new WebSocketServer({server,maxPayload:4096})
for(const [kind,engine] of Object.entries(ENGINES)){
 if(kind==='cat')continue
 const state=engine.init(seats,rng)
 games.set(kind,{engine,state,v:1,end:Date.now()+Math.max(30000,engine.turnMs),peers:new Map()})
}
function publish(g){
 const e=g.engine,s=g.state,done=e.finished(s)
 for(const [ws,uid] of g.peers){
  if(ws.readyState!==1)continue
  const game={id:e.kind,kind:e.kind,version:g.v,hostUid:seats[0],status:done?'finished':'playing',board:e.view(s,uid),winnerUid:e.winner(s)??null,deadlineMs:done?null:g.end,serverTimeMs:Date.now()}
  ws.send(JSON.stringify({type:'snapshot',payload:{connected:true,viewerUid:uid,game}}))
 }
}
function advance(g){g.v++;g.end=Date.now()+Math.max(30000,g.engine.turnMs);publish(g)}
wss.on('connection',(ws,r)=>{
 const [,kind,uid]=r.url.split('/'),g=games.get(kind)
 if(!g||!seats.includes(uid)||r.headers.origin!=='http://127.0.0.1:'+server.address().port)return ws.close(1008)
 if(!g.peers.size)g.end=Date.now()+Math.max(30000,g.engine.turnMs)
 g.peers.set(ws,uid);ws.on('close',()=>g.peers.delete(ws));publish(g)
 ws.on('message',bytes=>{
  let id
  try{
   const msg=JSON.parse(bytes);id=msg.id
   if(msg.type!=='action'||msg.action.version!==g.v||Date.now()>=g.end)throw Error()
   const updated=structuredClone(g.state)
   g.engine.act(updated,uid,msg.action,rng);g.state=updated
   advance(g);ws.send(JSON.stringify({type:'ack',id}))
  }catch{ws.send(JSON.stringify({type:'error',id,code:'invalid'}))}
 })
})
setInterval(()=>{for(const g of games.values())if(g.peers.size&&g.end<=Date.now()&&!g.engine.finished(g.state)){g.engine.timeout(g.state,rng);advance(g)}},250).unref()
server.listen(0,'127.0.0.1',()=>console.log('http://127.0.0.1:'+server.address().port))

