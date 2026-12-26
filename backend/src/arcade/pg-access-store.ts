import type pg from 'pg';
import type { AccessStore, Release, SessionScope } from './access.js';
import { arcadeSdkVersion } from './catalog.js';

export class PgAccessStore implements AccessStore {
  constructor(private readonly db:Pick<pg.Pool,'query'>) {}
  async release(slug:string,version:string) {
    const r=await this.db.query<Release>(`
      SELECT g.slug,g.engine_kind AS kind,r.version,r.entry_path AS "entryPath"
        FROM arcade_games g JOIN arcade_releases r
          ON r.id=g.active_release_id AND r.game_slug=g.slug
       WHERE g.slug=$1 AND r.version=$2 AND g.is_enabled AND g.is_visible
         AND r.state='verified' AND r.sdk_version=$3`,[slug,version,arcadeSdkVersion]);
    return r.rows[0]??null;
  }
  async issueSession(digest:string,s:SessionScope,ttl:number) {
    await this.db.query(`INSERT INTO arcade_sessions
      (digest,game_id,release_version,uid,origin,match_id,expires_at)
      VALUES($1,$2,$3,$4,$5,$6,clock_timestamp()+$7::int*interval '1 second')`,[digest,s.gameId,s.version,s.uid,s.origin,s.contextId,ttl]);
  }
  async findSession(digest:string,origin:string) {
    const r=await this.db.query<SessionScope>(`
      SELECT game_id AS "gameId",release_version AS version,uid,origin,match_id AS "contextId"
        FROM arcade_sessions
       WHERE digest=$1 AND origin=$2 AND expires_at > clock_timestamp()
    `,[digest,origin]);
    return r.rows[0]??null;
  }
  async removeSession(digest:string,origin:string) {
    await this.db.query('DELETE FROM arcade_sessions WHERE digest=$1 AND origin=$2',[digest,origin]);
  }
}
