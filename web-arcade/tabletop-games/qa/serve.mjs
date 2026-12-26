/** Isolated test transport. Local synthetic players only. NOT shipped by Vite. */
import {createServer} from 'node:http';
import {readFile} from 'node:fs/promises';
import {extname,resolve,join} from 'node:path';
import {ludoEngine} from '../../../backend/dist/games/ludo.js';
import {carromEngine} from '../../../backend/dist/games/carrom.js';
const regs={ludo:ludoEngine,carrom:carromEngine}, now=()=>Date.now(),games={};const users=['QA-ONE','QA-TWO'];
for(const [k,e] of Object.entries(regs))games[k]={state:e.init(users,()=>.95),version:1};
const mime={'.html':'text/html','.js':'text/javascript','.css':'text/css','.json':'application/json','.webp':'image/webp','.png':'image/png'};
createServer(async(req,res)=>{
try{const url=new URL(req.url,'http://127.0.0.1'),parts=url.pathname.split('/'),k=parts[2], e=regs[k],g=games[k];if(!g)throw new Error('unknown fixture');
 const uid=url.searchParams.get('peer')==='2'?users[1]:users[0];
 if(parts[1]==='fixture'){
   if(req.method==='POST'){let data='';for await(const chunk of req)data+=chunk;const a=JSON.parse(data);if(a.version!==g.version){res.writeHead(409);res.end();return;}e.act(g.state,uid,a,()=>.95);g.version++;}
   res.writeHead(200,{'content-type':'application/json'});res.end(JSON.stringify({viewerUid:uid,connected:true,game:{id:'test-'+k,kind:k,version:g.version,status:e.finished(g.state)?'finished':'playing',board:e.view(g.state,uid),serverTimeMs:now(),deadlineMs:now()+30000}}));return;
 }
 const root=resolve('dist'), f=resolve(root,parts.slice(3).join('/')||'index.html');if(!f.startsWith(root+'/'))throw new Error('Invalid file');const buf=await readFile(f);res.writeHead(200,{'content-type':mime[extname(f)]||'application/octet-stream'});res.end(buf);
}catch{res.writeHead(400);res.end('Request failed');}}).listen(Number(process.env.PORT)||18849,'127.0.0.1');
