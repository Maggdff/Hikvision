/** Disposable HTTPS integration fixture. Loopback only; no real users or remote database. */
import {createRequire} from 'node:module';
import {readFile,readdir} from 'node:fs/promises';
import {join,resolve} from 'node:path';
import {PGlite} from '../arcade-local-preview/node_modules/@electric-sql/pglite/dist/index.js';
import {randomInt} from 'node:crypto';
import {ArcadeAccess} from '../../backend/dist/arcade/access.js';
import {PgAccessStore} from '../../backend/dist/arcade/pg-access-store.js';
import {PgLaunchGrantStore} from '../../backend/dist/arcade/pg-launch-grants.js';
import {LaunchGrantService} from '../../backend/dist/arcade/launch-grants.js';
import {registerArcadeGateway} from '../../backend/dist/arcade/gateway.js';
import {ArcadeWallet} from '../../backend/dist/arcade/wallet.js';
import {EconomyService} from '../../backend/dist/economy/service.js';
import {GameService} from '../../backend/dist/games/service.js';
const require=createRequire(new URL('../../backend/package.json',import.meta.url));
const Fastify=require('fastify');
const root=resolve(import.meta.dirname,'../..');
const tls=process.argv[2];
if(!tls) throw new Error('supply temporary TLS certificate directory');
const https={key:await readFile(join(tls,'localhost.key')),cert:await readFile(join(tls,'localhost.crt'))};
const db=new PGlite();
const pool={query:(...x)=>db.query(...x).then(r=>({...r,rowCount:r.rows.length||r.affectedRows||0})),
connect:async()=>({query:(...x)=>pool.query(...x),release(){}})};
await db.exec('CREATE TABLE rooms(id uuid PRIMARY KEY); CREATE TABLE dm_blocks(blocker_uid text,blocked_uid text);');
for (const basename of ['001_ledger','013_games','015_game_kinds','017_public_games','039_private_games','042_arcade_registry','043_arcade_launch_grants','044_arcade_sessions'])
  await db.exec(await readFile(join(root,'backend/migrations',basename+'.sql'),'utf8'));
await db.exec(`INSERT INTO arcade_games(slug,engine_kind,title) VALUES ('wheel','wheel','Wheel');
 INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by)
 VALUES ('wheel','pilot-v2',1,'index.html',repeat('a',64),'creator');
 UPDATE arcade_releases SET state='verified',verified_by='reviewer',verified_at=now();
 UPDATE arcade_games g SET is_enabled=true,is_visible=true,active_release_id=r.id FROM arcade_releases r WHERE r.game_slug=g.slug;`);
await db.exec(`BEGIN;
  INSERT INTO ledger_accounts(code,name,kind,currency) VALUES
  ('wallet:preview-a','A','wallet_points','COIN'),('wallet:preview-b','B','wallet_points','COIN'),
  ('fixture:source','Fixture','platform','COIN');
  INSERT INTO ledger_transactions(idempotency_key,type) VALUES ('fixture:credit-a','points_purchase'),('fixture:credit-b','points_purchase');
  INSERT INTO ledger_entries(transaction_id,account_id,direction,amount)
  VALUES (1,3,'debit',125),(1,1,'credit',125),(2,3,'debit',70),(2,2,'credit',70);
  COMMIT;`);
const native=new GameService(pool,{},()=>randomInt(0x100000000)/0x100000000);
const players=['preview-a','preview-b'];
const id=(await native.create(players[0],null,'wheel')).id;
await native.join(players[1],id);
await native.start(players[0],id);
const app=Fastify({https,logger:false});
const origin='https://127.0.0.1:48113';
const access=new ArcadeAccess(new PgAccessStore(pool),new LaunchGrantService(new PgLaunchGrantStore(pool)),native,()=>origin);
registerArcadeGateway(app,access,new ArcadeWallet(new EconomyService(pool)));
const stageFiles=new Map();
async function index(dir,base) {
  for(const item of await readdir(dir,{withFileTypes:true})){
    const dest=base+item.name, file=join(dir,item.name);
    if(item.isFile()) stageFiles.set(dest,file);
    else if(item.isDirectory()) await index(file,dest+'/');
  }
}
const prefix='/g/wheel/pilot-v2/';
await index(join(root,'web-arcade/wheel/dist'),prefix);
stageFiles.set(prefix+'voiceup-arcade/boot.mjs',join(root,'web-arcade/browser/boot.mjs'));
stageFiles.set(prefix+'voiceup-arcade/transport.mjs',join(root,'web-arcade/browser/transport.mjs'));
const types={mjs:'text/javascript',js:'text/javascript',css:'text/css',html:'text/html',webp:'image/webp',woff2:'font/woff2'};
app.get('/g/*',async(req,reply)=>{
  const f=stageFiles.get(req.url);
  if(!f||req.host!=='127.0.0.1:48113')return reply.code(404).send();
  let bytes=await readFile(f);
  if(req.url===prefix+'index.html') bytes=String(bytes).replace(/<script\b[^>]*type="module"[^>]*>/,
    '<script type="module" src="./voiceup-arcade/boot.mjs"></script>$&');
  return reply.type(types[f.split('.').at(-1)]??'application/octet-stream')
   .header('Content-Security-Policy',"default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; frame-src 'none'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'; form-action 'none'; connect-src 'self' "+origin.replace(/^https/,'wss'))
   .header('Permissions-Policy','camera=(), microphone=(), geolocation=()')
   .header('Referrer-Policy','no-referrer').send(bytes);
});
app.get('/fixture/:uid',async(req,reply)=>{
  if(!players.includes(req.params.uid)||req.host!=='127.0.0.1:48113')return reply.code(404).send();
  const {grant}=await access.launch(req.params.uid,{slug:'wheel',version:'pilot-v2',contextId:id});
  if(!/^[A-Za-z0-9_-]{43}$/.test(grant))return reply.code(500).send();
  return reply.type('text/html').header('Cache-Control','no-store').send(
    '<form method="post" action="/arcade/session"><input name="slug" value="wheel"><input name="version" value="pilot-v2">'+
    '<input type="hidden" name="grant" value="'+grant+'"><button>Launch synthetic player</button></form>');
});
await app.listen({port:48113,host:'127.0.0.1'});
console.log(JSON.stringify({origin,port:48113,players}));
