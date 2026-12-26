import { createHash,randomUUID } from 'node:crypto';
import { mkdir,open,readFile,link,unlink } from 'node:fs/promises';
import { join } from 'node:path';
import { badRequest,conflict } from '../errors.js';

export interface ArcadeArtifact { slug:string; version:string; sdkVersion:number; entryPath:string; sha256:string }
export interface ArcadeArtifactStore {
  put(release:ArcadeArtifact,bytes:Buffer):Promise<void>;
  confirm(release:ArcadeArtifact):Promise<boolean>;
}
export const arcadeUploadLimit=8*1024*1024;
const digest=(bytes:Buffer)=>createHash('sha256').update(bytes).digest('hex');

/** Quarantine only. Never unpacks, hosts or executes uploaded content. Approval must be
 * injected independently by the operator's reviewed build pipeline, not by a request.
 * Storage root must be private, non-web-served, and controlled by the service account. */
export class FileArcadeArtifactStore implements ArcadeArtifactStore {
  private readonly reviewed:ReadonlyMap<string,Readonly<ArcadeArtifact>>;
  constructor(private readonly root:string, reviewed:readonly ArcadeArtifact[]){
    const entries=new Map<string,Readonly<ArcadeArtifact>>();
    for(const r of reviewed){
      const key=JSON.stringify([r.slug,r.version]);
      if(entries.has(key)||!/^[0-9a-f]{64}$/.test(r.sha256))throw Error('invalid_review_manifest');
      entries.set(key,Object.freeze({...r}));
    }
    this.reviewed=entries;
  }
  private approved(r:ArcadeArtifact){
    const item=this.reviewed.get(JSON.stringify([r.slug,r.version]));
    return !!item&&r.sha256===item.sha256&&r.entryPath===item.entryPath&&r.sdkVersion===item.sdkVersion;
  }
  async put(r:ArcadeArtifact, bytes:Buffer){
    if(!Buffer.isBuffer(bytes)||bytes.byteLength<1||bytes.byteLength>arcadeUploadLimit)throw badRequest('invalid_artifact_size');
    if(!this.approved(r)||digest(bytes)!==r.sha256)throw conflict('artifact_not_approved');
    await mkdir(this.root,{recursive:true,mode:0o700});
    const target=join(this.root,r.sha256),tmp=join(this.root,'.stage-'+randomUUID());
    const fd=await open(tmp,'wx',0o400);
    try {
      try{await fd.writeFile(bytes);await fd.sync();}finally{await fd.close();}
      try{await link(tmp,target);}catch(err){if((err as NodeJS.ErrnoException).code!=='EEXIST')throw err;}
      if(!await this.confirm(r))throw conflict('artifact_unavailable');
    }finally{await unlink(tmp);}
  }
  async confirm(r:ArcadeArtifact){
    if(!this.approved(r))return false;
    try{return digest(await readFile(join(this.root,r.sha256)))===r.sha256;}
    catch(err){if((err as NodeJS.ErrnoException).code==='ENOENT')return false;throw err;}
  }
}
