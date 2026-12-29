import { createHash, randomBytes } from 'node:crypto';
import { badRequest, notFound, HttpError } from '../errors.js';
import type { GameService } from '../games/service.js';
import type { LaunchGrantService, LaunchGrantScope } from './launch-grants.js';

export const ARCADE_SESSION_TTL_SECONDS=1800;
export const SS_COOKIE='__Host-voiceup_arcade';
export const ARCADE_SLUG=/^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
export const ARCADE_VERSION=/^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/;
export const COIN_ARCADE_CONTEXT='00000000-0000-0000-0000-000000000000';
const uuid=/^[\da-f]{8}(?:-[\da-f]{4}){3}-[\da-f]{12}$/i;
const tokenRE=/^[A-Za-z0-9_-]{43}$/;

export type Release={slug:string; kind:string; version:string; entryPath:string};
export interface SessionScope extends LaunchGrantScope {contextId:string}
export interface AccessStore {
  release(slug:string,version:string):Promise<Release|null>;
  issueSession(digest:string,scope:SessionScope,ttlSeconds:number):Promise<void>;
  findSession(digest:string,origin:string):Promise<SessionScope|null>;
  removeSession(digest:string,origin:string):Promise<void>;
}

const shapes:Record<string,Record<string,readonly string[]>>={
  wheel:{spin:[]},
  chess:{move:['from','to','promotion'],resign:[],offerDraw:[],acceptDraw:[]},
  orbit:{drop:['column'],pull:['column'],resign:[]},
  domino:{play:['tile','side'],draw:[],pass:[]},
  uno:{play:['card','color'],draw:[],pass:[]},
  ludo:{roll:[],move:['piece'],resign:[]},
  carrom:{shoot:['x','angle','power'],resign:[]},
};
const digest=(token:string)=>createHash('sha256').update(token,'ascii').digest('hex');
const obj=(x:unknown): Record<string,unknown> =>
  typeof x==='object' && x!==null && !Array.isArray(x) ? x as Record<string,unknown> : {};
const missing=()=>notFound('game_not_found');
const noSession=()=>new HttpError(401,'arcade_session_required');

export function arcadeOriginFor(zone:string): (slug:string)=>string {
  if (zone.startsWith('vercel:')) {
    const pins = new Map<string,string>();
    for (const item of zone.slice(7).split(',')) {
      const match = /^(cat|wheel|dragon-hunters|golden-dragon|lucky-fruit|royal-gem-wheel|chess|orbit|uno|domino|ludo|carrom)=([a-z0-9][a-z0-9-]{0,61}[a-z0-9]\.vercel\.app)$/.exec(item);
      if (!match || match[0] !== item || pins.has(match[1]!) || [...pins.values()].includes(match[2]!))
        throw new Error('invalid_arcade_zone');
      pins.set(match[1]!, match[2]!);
    }
    return slug => {
      const host = pins.get(slug) ?? (slug==='dragon-hunters' && pins.get('cat')==='voiceup-cat-9637.vercel.app' ? 'voiceup-dragon-hunters-9637.vercel.app' : undefined);
      if (!host) throw missing();
      return 'https://' + host;
    };
  }
  const base=new URL(zone);
  if(base.protocol!=='https:' || base.origin!==zone || !base.hostname.includes('.')) throw new Error('invalid_arcade_zone');
  return slug=>{
    if(slug.length>48 || !ARCADE_SLUG.test(slug)) throw missing();
    return 'https://'+slug+'.'+base.host;
  };
}

/** Firebase identity is accepted solely from the native authenticated route. */
export class ArcadeAccess {
  constructor(
    private readonly store:AccessStore,
    private readonly grants:Pick<LaunchGrantService,'issue'|'redeem'>,
    private readonly games:Pick<GameService,'get'|'action'>,
    private readonly originFor:(slug:string)=>string,
    private readonly coinGames: ReadonlySet<string> = new Set(),
  ) {}
  async launch(uid:string,input:unknown) {
    const {slug,version,contextId}=obj(input);
    const release=await this.release(slug,version);
    if(typeof contextId!=='string' || !uuid.test(contextId)) throw badRequest('invalid_id');
    const origin=this.originFor(release.slug);
    await this.authorize(uid,contextId,release);
    const {token:grant}=await this.grants.issue({uid,gameId:release.slug,version:release.version,origin,contextId});
    return {gameId:release.slug,version:release.version,origin,grant,entryPath:this.path(release)};
  }
  async exchange(serverOrigin:string,input:unknown) {
    const {slug,version,grant}=obj(input);
    const release=await this.release(slug,version);
    if(serverOrigin!==this.originFor(release.slug)) throw missing();
    const claim=await this.grants.redeem(grant,{gameId:release.slug,version:release.version,origin:serverOrigin});
    if(!claim?.contextId || !uuid.test(claim.contextId)) throw noSession();
    await this.authorize(claim.uid,claim.contextId,release);
    const token=randomBytes(32).toString('base64url');
    await this.store.issueSession(digest(token),{...claim,contextId:claim.contextId},ARCADE_SESSION_TTL_SECONDS);
    return {token,entryPath:this.path(release)};
  }
  async session(cookie:unknown,origin:string) {
    if(typeof cookie!=='string' || cookie.length>4096) throw noSession();
    const matches=cookie.split(';').map(s=>s.trim()).filter(s=>s.startsWith(SS_COOKIE+'='));
    const token=matches[0]?.slice(SS_COOKIE.length+1);
    if(matches.length!==1 || !token || !tokenRE.test(token)) throw noSession();
    const scope=await this.store.findSession(digest(token),origin);
    if(!scope || scope.origin!==origin || this.originFor(scope.gameId)!==origin) throw noSession();
    await this.release(scope.gameId,scope.version);
    return scope;
  }
  async snapshot(scope:SessionScope) {
    const release=await this.release(scope.gameId,scope.version);
    if(scope.contextId===COIN_ARCADE_CONTEXT)throw missing();
    return this.board(scope.uid,scope.contextId,release.kind);
  }
  async action(scope:SessionScope,input:unknown) {
    const release=await this.release(scope.gameId,scope.version);
    const {type,version}=obj(input);
    if(scope.contextId===COIN_ARCADE_CONTEXT || !Object.hasOwn(shapes,release.kind))throw missing();
    const actions=shapes[release.kind]!;
    if(typeof type!=='string' || !Object.hasOwn(actions,type) || typeof version!=='number' ||
      !Number.isSafeInteger(version) || version<0) throw badRequest('invalid_action');
    const props=actions[type]!;
    const a:Record<string,unknown>={type,version};
    for(const [k,v] of Object.entries(obj(input))) {
      if(k==='type'||k==='version') continue;
      if(!props.includes(k) || (v!==null && typeof v!=='string' && typeof v!=='number') ||
      (typeof v==='string' && v.length>48) || (typeof v==='number' && !Number.isFinite(v))) throw badRequest('invalid_action');
      a[k]=v;
    }
    return this.games.action(scope.uid,scope.contextId,a,{requiredKind:release.kind});
  }
  private async authorize(uid:string, contextId:string, release:Release) {
    if (contextId===COIN_ARCADE_CONTEXT) {
      if (!this.coinGames.has(release.slug) || release.entryPath!=='coin.html') throw missing();
      return;
    }
    if (!Object.hasOwn(shapes,release.kind) || release.entryPath==='coin.html') throw missing();
    await this.board(uid,contextId,release.kind);
  }
  async coinSession(cookie:unknown,origin:string) {
    const scope=await this.session(cookie,origin);
    if(scope.contextId!==COIN_ARCADE_CONTEXT || !this.coinGames.has(scope.gameId)) throw noSession();
    const release=await this.release(scope.gameId,scope.version);
    await this.authorize(scope.uid,scope.contextId,release);
    return scope;
  }
  private async board(uid:string,id:string,kind:string) {
    const game=await this.games.get(uid,id,{requiredKind:kind});
    if(game.kind!==kind || !game.lobbyPlayers.includes(uid) || game.status==='cancelled') throw missing();
    return game;
  }
  private async release(slug:unknown,version:unknown) {
    if(typeof slug!=='string'||slug.length>48||!ARCADE_SLUG.test(slug) ||
       (!Object.hasOwn(shapes,slug) && !this.coinGames.has(slug)) || typeof version!=='string'||!ARCADE_VERSION.test(version)) throw missing();
    const got=await this.store.release(slug,version);
    if(!got || got.slug!==slug || got.kind!==slug || got.version!==version ||
       !/^([A-Za-z0-9_-][A-Za-z0-9._-]*\/)*[A-Za-z0-9_-][A-Za-z0-9._-]*[.]html$/.test(got.entryPath)) throw missing();
    return got;
  }
  private path(r:Release) {return `/g/${r.slug}/${r.version}/${r.entryPath}`;}
}
