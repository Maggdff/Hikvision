import type pg from 'pg';
import { badRequest,conflict,forbidden,notFound,HttpError } from '../errors.js';
import { ENGINES } from '../games/registry.js';
import { arcadeSdkVersion } from './catalog.js';
import type { ArcadeArtifact,ArcadeArtifactStore } from './admin-artifacts.js';

type Staff={uid:string;role:'owner'|'manager'};
type Db=Pick<pg.Pool,'query'>;
type RecordBody=Record<string,unknown>;
export const arcadeKinds=[...Object.keys(ENGINES),'golden-dragon','lucky-fruit','royal-gem-wheel','dragon-hunters'];
function keys(b:unknown,fields:string[]):RecordBody{
  if(!b||typeof b!=='object'||Array.isArray(b)||Object.keys(b).some(k=>!fields.includes(k)))throw badRequest('invalid_fields');
  return b as RecordBody;
}
function slugOK(s:string){if(!arcadeKinds.includes(s)&&!(s.length<=48&&/^web-[a-z][a-z0-9]*(-[a-z0-9]+)*$/.test(s)))throw badRequest('unknown_arcade_game');}
function versionOK(v:unknown):string{if(typeof v!=='string'||!/^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/.test(v))throw badRequest('invalid_version');return v;}
function requireOwner(actor:Staff){if(actor.role!=='owner')throw forbidden('owner_required');}
const releaseRow=(r:Record<string,any>):ArcadeArtifact=>({slug:r.game_slug,version:r.version,sdkVersion:r.sdk_version,entryPath:r.entry_path,sha256:r.sha256});
const lookupRelease=async(c:Db,slug:string,version:string,lock=false)=>{
  const r=await c.query('SELECT * FROM arcade_releases WHERE game_slug=$1 AND version=$2'+(lock?' FOR UPDATE':''),[slug,version]);
  if(!r.rows[0])throw notFound('unknown_release');
  return r.rows[0];
};

export class ArcadeAdmin{
  constructor(private readonly db:pg.Pool,private readonly artifacts?:ArcadeArtifactStore){}
  async list(){
    const games=await this.db.query(`SELECT g.slug,g.title,g.is_visible,g.is_enabled,g.sort_order,g.settings,r.version AS active_version,
      (SELECT count(*)::int FROM games old WHERE old.kind=g.engine_kind AND old.status='finished') AS legacy_finished,
      (SELECT count(DISTINCT s.uid)::int FROM arcade_sessions s
        WHERE s.game_id=g.slug AND s.release_version=r.version AND s.expires_at>now()) AS session_users
      FROM arcade_games g LEFT JOIN arcade_releases r ON r.id=g.active_release_id ORDER BY g.sort_order,g.slug`);
    return {games:games.rows,known:arcadeKinds,artifactPipeline:!!this.artifacts};
  }
  async releases(s:string,offset=0){
    slugOK(s);
    if(!Number.isSafeInteger(offset)||offset<0||offset>1_000_000)throw badRequest('invalid_offset');
    return (await this.db.query(`SELECT version,sdk_version,entry_path,sha256,state,created_by,created_at,verified_by,verified_at
      FROM arcade_releases WHERE game_slug=$1 ORDER BY created_at DESC,id DESC LIMIT 51 OFFSET $2`,[s,offset])).rows;
  }
  private async change<T>(actor:Staff,action:string,target:object,fn:(c:pg.PoolClient)=>Promise<T>){
    if(!actor.uid||!['owner','manager'].includes(actor.role))throw forbidden();
    const c=await this.db.connect();
    try{
      await c.query('BEGIN');
      const value=await fn(c);
      await c.query('INSERT INTO console_audit(actor,role,action,target,status) VALUES($1,$2,$3,$4,$5)',[actor.uid,actor.role,'arcade:'+action,JSON.stringify(target),200]);
      await c.query('COMMIT');return value;
    }catch(e){
      await c.query('ROLLBACK');
      const code=(e as {code?:string}).code;
      if(code==='23505')throw conflict('duplicate_release_or_game');
      if(code==='23503')throw conflict('game_or_release_unavailable');
      throw e;
    }finally{c.release();}
  }
  async register(s:string,body:unknown,actor:Staff){
    slugOK(s);
    if(!arcadeKinds.includes(s))requireOwner(actor);
    const {title}=keys(body,['title']);
    if(typeof title!=='string'||!title.trim()||[...title.trim()].length>120)throw badRequest('invalid_title');
    await this.change(actor,'register',{slug:s},c=>c.query('INSERT INTO arcade_games(slug,engine_kind,title) VALUES($1,$1,$2)',[s,title.trim()]));
  }
  async stage(s:string,body:unknown,actor:Staff){
    slugOK(s);
    const r=keys(body,['version','sdkVersion','entryPath','sha256']), v=versionOK(r.version);
    if(typeof r.entryPath!=='string'||r.entryPath.length>255||!/^([A-Za-z0-9_-][A-Za-z0-9._-]*\/)*[A-Za-z0-9_-][A-Za-z0-9._-]*\.html$/.test(r.entryPath)||
      r.sdkVersion!==arcadeSdkVersion||typeof r.sha256!=='string'||!/^[a-f0-9]{64}$/.test(r.sha256))throw badRequest('invalid_release');
    await this.change(actor,'stage',{slug:s,version:v},c=>c.query(
      'INSERT INTO arcade_releases(game_slug,version,sdk_version,entry_path,sha256,created_by) VALUES($1,$2,$3,$4,$5,$6)',
      [s,v,r.sdkVersion,r.entryPath,r.sha256,actor.uid]));
  }
  private store(){if(!this.artifacts)throw new HttpError(503,'artifact_pipeline_not_configured');return this.artifacts;}
  async upload(s:string,v:string,bytes:Buffer,actor:Staff){
    slugOK(s); versionOK(v);
    const store=this.store();
    await this.change(actor,'upload',{slug:s,version:v},async c=>{
      const r=await lookupRelease(c,s,v,true);
      if(r.state!=='draft')throw conflict('immutable_release');
      await store.put(releaseRow(r),bytes);
    });
  }
  async verify(s:string,v:string,actor:Staff){
    slugOK(s);versionOK(v);requireOwner(actor);
    const store=this.store();
    await this.change(actor,'verify',{slug:s,version:v},async c=>{
      const r=await lookupRelease(c,s,v,true);
      if(r.created_by===actor.uid)throw forbidden('independent_review_required');
      if(r.state!=='draft')throw conflict('immutable_release');
      if(!await store.confirm(releaseRow(r)))throw conflict('artifact_unavailable');
      await c.query("UPDATE arcade_releases SET state='verified',verified_by=$3,verified_at=clock_timestamp() WHERE game_slug=$1 AND version=$2",[s,v,actor.uid]);
    });
  }
  async control(s:string,body:unknown,actor:Staff){
    slugOK(s);
    const b=keys(body,['action','version','expected','value']);
    if(typeof b.action!=='string'||!['release','enabled','visible','order','presentation'].includes(b.action))throw badRequest('invalid_action');
    const action=b.action;
    keys(body,action==='release'?['action','version','expected']:['action','value']);
    if(action==='release'){requireOwner(actor);versionOK(b.version);if(b.expected!==null)versionOK(b.expected);}
    if(['enabled','visible'].includes(action)&&typeof b.value!=='boolean')throw badRequest('invalid_value');
    if(action==='order'&&(!Number.isSafeInteger(b.value)||Number(b.value)<0||Number(b.value)>10_000))throw badRequest('invalid_order');
    if(action==='presentation'){
      const v=keys(b.value,['effects','sound']);
      if(typeof v.effects!=='boolean'||typeof v.sound!=='boolean')throw badRequest('invalid_presentation');
    }
    await this.change(actor,action,{slug:s,...b},async c=>{
      const game=(await c.query(`SELECT g.*,r.version AS active_version FROM arcade_games g LEFT JOIN arcade_releases r ON r.id=g.active_release_id
        WHERE g.slug=$1 FOR UPDATE OF g`,[s])).rows[0];
      if(!game)throw notFound('unknown_arcade_game');
      if(action==='release'||(action==='enabled'&&b.value===true)){
        if(action==='release'&&b.expected!==game.active_version)throw conflict('release_changed');
        const v=action==='release'?String(b.version):game.active_version;
        if(!v)throw conflict('no_active_release');
        const r=await lookupRelease(c,s,v);
        if(r.state!=='verified'||r.sdk_version!==arcadeSdkVersion)throw conflict('unverified_release');
        if(!await this.store().confirm(releaseRow(r)))throw conflict('artifact_unavailable');
        if(action==='release'){await c.query('UPDATE arcade_games SET active_release_id=$2,updated_at=now() WHERE slug=$1',[s,r.id]);return;}
      }
      const column=({enabled:'is_enabled',visible:'is_visible',order:'sort_order',presentation:'settings'} as Record<string,string>)[action];
      await c.query('UPDATE arcade_games SET '+column+'=$2,updated_at=now() WHERE slug=$1',[s,action==='presentation'?JSON.stringify(b.value):b.value]);
    });
  }
}
