import { beforeAll,afterAll,it,expect,describe,vi } from 'vitest';
import { readFile,mkdtemp,rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
import type pg from 'pg';
import { FileArcadeArtifactStore } from '../src/arcade/admin-artifacts.js';
import { ArcadeAdmin } from '../src/arcade/admin.js';
import { buildApp,type AppDeps } from '../src/create-app.js';
import { ArcadeCatalog } from '../src/arcade/catalog.js';

const bytes=Buffer.from('independently reviewed release fixture');
const hash=createHash('sha256').update(bytes).digest('hex');
const a={slug:'wheel',version:'1.0',entryPath:'index.html',sdkVersion:1,sha256:hash};
const bytes2=Buffer.from('independently reviewed release fixture v2');
const b={...a,version:'2.0',sha256:createHash('sha256').update(bytes2).digest('hex')};
let dir:string;
beforeAll(async()=>{dir=await mkdtemp(join(tmpdir(),'arcade-review-'))});
afterAll(async()=>{if(dir) await rm(dir,{recursive:true,force:true})});

it('only accepts the exact preapproved package; cannot verify an uploaded digest alone',async()=>{
  const store=new FileArcadeArtifactStore(dir,[a]);
  await expect(store.confirm(a)).resolves.toBe(false);
  await expect(store.put(a,Buffer.from('different'))).rejects.toMatchObject({code:'artifact_not_approved'});
  await expect(store.put(b,bytes)).rejects.toMatchObject({code:'artifact_not_approved'});
  await store.put(a,bytes);
  await store.put(a,bytes); // idempotent
  expect(await store.confirm(a)).toBe(true);
  expect(await store.confirm({...a,entryPath:'other.html'})).toBe(false);
});

it('feature gating and existing console roles protect all management routes',async()=>{
  const pool={query:vi.fn(async(sql:string)=>sql.includes('reserve_public_id(')
    ? {rows:[{publicId:123456,roomPublicId:654321}],rowCount:1}
    : {rows:[],rowCount:0})} as unknown as pg.Pool;
  const deps:AppDeps={pool,consoleRoles:{help:'support',boss:'owner',password:'owner'},verifier:{verify:async(uid:string)=>({uid,signInProvider:uid==='password'?'password':'google.com'})},voice:{} as AppDeps['voice']};
  for(const [flag,uid,status] of [[false,'boss',404],[true,'help',403],[true,'password',403],[true,'boss',200]] as const){
    const app=buildApp({...deps,arcadeCatalogEnabled:flag});
    try {const result=await app.inject({url:'/v1/admin/arcade',headers:{authorization:'Bearer '+uid}});
      expect(result.statusCode).toBe(status);
    }finally{await app.close();}
  }
});

it('does not accept approval or upload without an independent artifact verifier',async()=>{
  const service=new ArcadeAdmin({} as pg.Pool);
  await expect(service.verify('wheel','1.0',{uid:'owner-a',role:'owner'})).rejects.toMatchObject({status:503,code:'artifact_pipeline_not_configured'});
  await expect(service.upload('wheel','1.0',bytes,{uid:'manager-b',role:'manager'})).rejects.toMatchObject({status:503,code:'artifact_pipeline_not_configured'});
});

const mod=process.env.ARCADE_PGLITE_MODULE;
describe.skipIf(!mod)('actual SQL lifecycle in a disposable Postgres database',()=>{
  let db:any,pool:pg.Pool,service:ArcadeAdmin;
  const mgr={uid:'staff1',role:'manager' as const},owner={uid:'staff2',role:'owner' as const};
  beforeAll(async()=>{
    const {PGlite}=await import(mod!);
    db=new PGlite();
    for(const migration of ['050_arcade_registry','052_arcade_sessions'])await db.exec(await readFile(new URL('../migrations/'+migration+'.sql',import.meta.url),'utf8'));
    await db.exec('CREATE TABLE console_audit(actor text,role text,action text,target text,status int); CREATE TABLE games(kind text,status text);');
    const query=async(text:string,values?:unknown[])=>{const r=await db.query(text,values);return {...r,rowCount:r.rows.length||r.affectedRows||0}};
    pool={query,connect:async()=>({query,release(){}})} as unknown as pg.Pool;
    service=new ArcadeAdmin(pool,new FileArcadeArtifactStore(join(dir,'test2'),[a,b]));
  });
  afterAll(async()=>{await db?.close()});
  it('stages, independently reviews, enables, orders, hides, rolls back and stops',async()=>{
    await service.register('wheel',{title:'عجلة الحظ'},mgr);
    for(const x of [a,b]){
      const body={version:x.version,entryPath:x.entryPath,sha256:x.sha256,sdkVersion:x.sdkVersion};
      await service.stage('wheel',body,mgr);
      await expect(service.verify('wheel',x.version,owner)).rejects.toMatchObject({code:'artifact_unavailable'});
      await service.upload('wheel',x.version,x===a?bytes:bytes2,mgr);
      await expect(service.verify('wheel',x.version,mgr)).rejects.toMatchObject({status:403});
      await expect(service.verify('wheel',x.version,{uid:'staff1',role:'owner'})).rejects.toMatchObject({status:403});
      await service.verify('wheel',x.version,owner);
    }
    const catalog=new ArcadeCatalog(pool);
    expect(await catalog.list()).toEqual([]);
    const noVerifier=new ArcadeAdmin(pool);
    await expect(noVerifier.control('wheel',{action:'release',version:'1.0',expected:null},owner)).rejects.toMatchObject({status:503});
    await service.control('wheel',{action:'release',version:'1.0',expected:null},owner);
    await service.control('wheel',{action:'enabled',value:true},mgr);
    await service.control('wheel',{action:'visible',value:true},mgr);
    await service.control('wheel',{action:'order',value:15},mgr);
    expect((await catalog.list())[0].version).toBe('1.0');
    await service.control('wheel',{action:'release',version:'2.0',expected:'1.0'},owner);
    await expect(service.control('wheel',{action:'release',version:'1.0',expected:'1.0'},owner)).rejects.toMatchObject({status:409});
    await service.control('wheel',{action:'release',version:'1.0',expected:'2.0'},owner);
    await service.control('wheel',{action:'visible',value:false},mgr);
    expect(await catalog.list()).toEqual([]);
    await service.control('wheel',{action:'enabled',value:false},mgr);
    await expect(service.control('wheel',{action:'winner',uid:'foo'},owner)).rejects.toMatchObject({status:400});
    const result=await service.list();
    expect(result.games[0]).toMatchObject({slug:'wheel',is_enabled:false,sort_order:15,session_users:0,active_version:'1.0'});
    expect((await db.query('select * from console_audit')).rows.length).toBeGreaterThan(8);
  });
});
