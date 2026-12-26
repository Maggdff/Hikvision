import type { FastifyInstance,FastifyRequest } from 'fastify';
import type pg from 'pg';
import { ArcadeAdmin } from './admin.js';
import { arcadeUploadLimit,type ArcadeArtifactStore } from './admin-artifacts.js';
import { badRequest,forbidden } from '../errors.js';
function staff(req:FastifyRequest){
  if(!req.uid||!(req.staffRole==='owner'||req.staffRole==='manager'))throw forbidden('staff_access_denied');
  return {uid:req.uid,role:req.staffRole};
}
export function registerArcadeAdmin(api:FastifyInstance,pool:pg.Pool,artifacts?:ArcadeArtifactStore){
  const svc=new ArcadeAdmin(pool,artifacts);
  type Game={Params:{slug:string}};
  type Release={Params:{slug:string;version:string}};
  const base='/admin/arcade';
  api.get(base,async req=>{staff(req);return svc.list()});
  api.post<Game>(base+'/:slug/register',async req=>{await svc.register(req.params.slug,req.body,staff(req));return {ok:true}});
  api.get<Game&{Querystring:{offset?:string}}>(base+'/:slug/releases',async req=>{
    staff(req);const offset=req.query.offset===undefined?0:/^\d{1,7}$/.test(req.query.offset)?Number(req.query.offset):-1;
    const rows=await svc.releases(req.params.slug,offset);
    return {rows:rows.slice(0,50),more:rows.length>50};
  });
  api.post<Game>(base+'/:slug/releases',async req=>{await svc.stage(req.params.slug,req.body,staff(req));return {ok:true}});
  api.put<Release>(base+'/:slug/releases/:version/artifact',{bodyLimit:arcadeUploadLimit},async req=>{
    const actor=staff(req);
    if(!Buffer.isBuffer(req.body)||req.headers['content-type']?.split(';')[0]!=='application/octet-stream')throw badRequest('invalid_artifact');
    await svc.upload(req.params.slug,req.params.version,req.body,actor);return {ok:true};
  });
  api.post<Release>(base+'/:slug/releases/:version/review',async req=>{await svc.verify(req.params.slug,req.params.version,staff(req));return {ok:true}});
  api.post<Game>(base+'/:slug/control',async req=>{await svc.control(req.params.slug,req.body,staff(req));return {ok:true}});
}
