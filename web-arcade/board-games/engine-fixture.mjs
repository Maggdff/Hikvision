// Loopback fixture only: synthetic players; imports original game engines.
import {createServer} from 'node:http';import {readFile} from 'node:fs/promises';import {fileURLToPath} from 'node:url';
import {chessEngine} from '../../backend/dist/games/chess.js';import {orbitEngine} from '../../backend/dist/games/orbit.js';
const sessions=new Map(Object.entries({chess:chessEngine,orbit:orbitEngine}).map(([id,e])=>[id,{e,state:e.init(['Alice','Bob'],()=>.6),v:1}]));
const staticFiles=new Set(['index.html','entry.js','board.js','model.js','style.css','assets/Plex.woff2',...['w','b'].flatMap(s=>[...'kqrbnp'].map(p=>'assets/'+s+p+'.svg'))]);
const server=createServer(async(req,res)=>{
 try{
 const url=new URL(req.url,'http://127.0.0.1'),kind=url.searchParams.get('kind'),uid=url.searchParams.get('viewer');
 const file=url.pathname.slice(1);
 if(req.method==='GET'&&staticFiles.has(file)){
  const types={svg:'image/svg+xml',js:'text/javascript',html:'text/html',css:'text/css',woff2:'font/woff2'};res.writeHead(200,{'content-type':types[file.split('.').pop()]});
  let bytes=await readFile(new URL('./dist/'+file,import.meta.url));
  if(file==='index.html')bytes=bytes.toString().replace('<head>','<head><script src="fixture.js"></script>');
  return res.end(bytes);
 }
 if(file==='fixture.js')return res.writeHead(200,{'content-type':'text/javascript'}).end(`let timer,last,fn;const query=location.search;let pulling=false;async function sync(){if(pulling)return;pulling=true;try{const r=await fetch('/state'+query);if(r.ok){const s=await r.json();if(fn)fn(s);}}finally{pulling=false;}}window.voiceUpArcadeTransport={subscribe(f){fn=f;sync();timer=setInterval(sync,100);return()=>clearInterval(timer);},async action(a){const r=await fetch('/action'+query,{method:'POST',body:JSON.stringify(a)});if(!r.ok)throw Error(await r.text());await sync();}};`);
 if(!sessions.has(kind)||!['Alice','Bob'].includes(uid))return res.writeHead(404).end();
 const t=sessions.get(kind);
 if(file==='action'&&req.method==='POST'){const parts=[];for await(const bytes of req){parts.push(bytes);if(parts.length>5)throw Error('oversize')}const a=JSON.parse(Buffer.concat(parts));if(t.v!==a.version)throw Error('stale');t.e.act(t.state,uid,a,()=>.6);t.v++;}
 else if(file!=='state'||req.method!=='GET')return res.writeHead(404).end();
 const now=Date.now();res.writeHead(200,{'content-type':'application/json','cache-control':'no-store'}).end(JSON.stringify({game:{id:kind,kind,version:t.v,board:t.e.view(t.state,uid),status:t.e.finished(t.state)?'finished':'playing',deadlineMs:now+30000,serverTimeMs:now},viewerUid:uid,connected:true}));
 }catch(e){res.writeHead(400).end(String(e.message))}
});
server.listen(0,'127.0.0.1',()=>console.log('http://127.0.0.1:'+server.address().port));
