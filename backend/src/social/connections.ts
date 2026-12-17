import type pg from 'pg';
import { badRequest, conflict, forbidden, notFound, tooManyRequests } from '../errors.js';
import type { VoiceProvider } from '../voice.js';

type Kind = 'call'|'bond'|'guardian';
interface Entry {
  id: string;
  kind: Kind;
  sender_uid: string;
  receiver_uid: string;
  status: 'pending'|'active'|'closed';
  created_at: Date;
  accepted_at: Date|null;
  expires_at: Date|null;
}
const live = "status <> 'closed' AND (expires_at IS NULL OR expires_at > now())";
const finish = "status='closed',closed_at=now(),cleanup_pending=(kind='call' AND status='active')";

function view(row: Entry, uid: string) {
  return {
    id: row.id, kind:row.kind, status:row.status, incoming:uid===row.receiver_uid,
    peerUid: row.sender_uid===uid ? row.receiver_uid : row.sender_uid,
    createdAt:row.created_at, acceptedAt:row.accepted_at, expiresAt:row.expires_at,
  };
}

export class Connections {
  constructor(private pool: pg.Pool, private voice: VoiceProvider) {}

  // Lock identities in a stable order even for crossed calls or competing invitations.
  private async locked<T>(a:string,b:string, fn:(c:pg.PoolClient)=>Promise<T>) {
    const c=await this.pool.connect();
    try {
      await c.query('BEGIN');
      for(const uid of [a,b].sort()) {
        await c.query("SELECT pg_advisory_xact_lock(hashtext('private-connection'),hashtext($1))",[uid]);
      }
      const allowed=await c.query(
        `SELECT 1 FROM follows f JOIN follows r
          ON r.follower_uid=f.followee_uid AND r.followee_uid=f.follower_uid
         WHERE f.follower_uid=$1 AND f.followee_uid=$2
           AND NOT EXISTS(SELECT 1 FROM dm_blocks WHERE
             (blocker_uid=$1 AND blocked_uid=$2) OR (blocker_uid=$2 AND blocked_uid=$1))`,[a,b]);
      if(!allowed.rowCount) throw forbidden('connection_unavailable');
      const result=await fn(c);
      await c.query('COMMIT');
      return result;
    } catch(e) {
      await c.query('ROLLBACK');
      throw e;
    } finally {c.release();}
  }

  async list(uid:string) {
    const rows=await this.pool.query<Entry>(
      `SELECT * FROM private_connections WHERE (sender_uid=$1 OR receiver_uid=$1)
       AND ${live} ORDER BY (kind='call') DESC, created_at DESC`,[uid]);
    return {items:rows.rows.map(row=>view(row,uid))};
  }

  async request(uid:string, peer:string, kind:unknown) {
    if(uid===peer || (kind!=='call' && kind!=='bond' && kind!=='guardian'))throw badRequest('invalid_connection');
    return this.locked(uid,peer,async c=>{
      const pair=[uid,peer];
      await c.query(`UPDATE private_connections SET ${finish} WHERE status <> 'closed' AND expires_at<=now()
        AND (sender_uid=ANY($1) OR receiver_uid=ANY($1))`,[pair]);
      const matching=await c.query<Entry>(
        `SELECT * FROM private_connections WHERE kind=$1 AND ${live}
         AND (sender_uid=ANY($2) OR receiver_uid=ANY($2)) FOR UPDATE`,[kind,pair]);
      const duplicate=matching.rows.find(r=>r.sender_uid===uid && r.receiver_uid===peer);
      if(duplicate)return view(duplicate,uid);
      if(matching.rows.some(row=>kind==='call'||row.status==='active'||row.sender_uid===uid||row.receiver_uid===uid && row.sender_uid===peer)){
        throw conflict('connection_busy');
      }
      const attempts=await c.query(
        `SELECT count(*)::int AS n FROM private_connections WHERE sender_uid=$1
         AND created_at>now()-interval '1 minute'`,[uid]);
      if(attempts.rows[0].n>=5)throw tooManyRequests('rate_limited');
      const inserted=await c.query<Entry>(
        `INSERT INTO private_connections(sender_uid,receiver_uid,kind,expires_at)
          VALUES($1,$2,$3,now()+CASE WHEN $3='call' THEN interval '40 seconds' ELSE interval '24 hours' END)
          RETURNING *`,[uid,peer,kind]);
      return view(inserted.rows[0]!,uid);
    });
  }

  private async member(uid:string,id:string) {
    const r=await this.pool.query<Entry>(`SELECT * FROM private_connections
      WHERE id=$1 AND (sender_uid=$2 OR receiver_uid=$2) AND ${live}`,[id,uid]);
    if(!r.rows[0])throw notFound('connection_gone');
    return r.rows[0];
  }

  async accept(uid:string,id:string) {
    const entry=await this.member(uid,id);
    if(entry.receiver_uid!==uid)throw forbidden('recipient_only');
    return this.locked(uid,entry.sender_uid,async c=>{
      const r=await c.query<Entry>(
        `UPDATE private_connections SET status='active',accepted_at=now(),sender_seen=now(),receiver_seen=now(),
           expires_at=CASE WHEN kind='call' THEN now()+interval '45 seconds' ELSE NULL END
          WHERE id=$1 AND receiver_uid=$2 AND status='pending' AND expires_at>now() RETURNING *`,[id,uid]);
      if(!r.rows[0])throw conflict('connection_gone');
      if(entry.kind!=='call') {
        await c.query(`UPDATE private_connections SET ${finish} WHERE kind=$1 AND status='pending'
          AND (sender_uid=ANY($2) OR receiver_uid=ANY($2))`,[entry.kind,[entry.sender_uid,uid]]);
      }
      return view(r.rows[0],uid);
    });
  }

  async join(uid:string,id:string) {
    const row=await this.member(uid,id);
    if(row.kind!=='call'||row.status!=='active')throw forbidden('call_not_accepted');
    const peer=row.sender_uid===uid?row.receiver_uid:row.sender_uid;
    return this.locked(uid,peer,async c=>{
      const check=await c.query(`SELECT 1 FROM private_connections WHERE id=$1
        AND status='active' AND expires_at>now() FOR UPDATE`,[id]);
      if(!check.rowCount)throw notFound('connection_gone');
      const token=await this.voice.issueToken({roomId:'private-'+id,uid,canPublish:true});
      return {url:this.voice.publicUrl,token};
    });
  }

  async heartbeat(uid:string,id:string) {
    const row=await this.member(uid,id);
    if(row.kind!=='call')throw badRequest('invalid_connection');
    if(row.status==='pending')return view(row,uid);
    const sender=row.sender_uid===uid;
    const r=await this.pool.query<Entry>(
      `UPDATE private_connections SET ${sender?'sender_seen':'receiver_seen'}=now(),
       expires_at=least(now(),${sender?'receiver_seen':'sender_seen'})+interval '45 seconds'
       WHERE id=$1 AND status='active' AND expires_at>now() RETURNING *`,[id]);
    if(!r.rows[0])throw notFound('connection_gone');
    return view(r.rows[0],uid);
  }

  private async closeMedia(id:string) {
    try {
      await this.voice.closeRoom('private-'+id);
      await this.pool.query('UPDATE private_connections SET cleanup_pending=false WHERE id=$1',[id]);
    } catch {
      // A failed media cleanup is retried by the presence sweep.
    }
  }

  async end(uid:string,id:string) {
    const rows=await this.pool.query(
      `UPDATE private_connections SET ${finish} WHERE id=$1 AND status<>'closed'
       AND (sender_uid=$2 OR receiver_uid=$2) RETURNING cleanup_pending`,[id,uid]);
    if(!rows.rowCount)throw notFound('connection_gone');
    if(rows.rows[0].cleanup_pending)await this.closeMedia(id);
  }

  async revoke(a:string,b:string) {
    const c=await this.pool.connect();
    let rows;
    try {
      await c.query('BEGIN');
      for(const who of [a,b].sort()) {
        await c.query("SELECT pg_advisory_xact_lock(hashtext('private-connection'),hashtext($1))",[who]);
      }
      await c.query(`UPDATE games SET status='cancelled' WHERE status IN ('lobby','playing') AND
        ((host_uid=$1 AND private_peer=$2) OR (host_uid=$2 AND private_peer=$1))`,[a,b]);
      rows=await c.query(
      `UPDATE private_connections SET ${finish} WHERE status<>'closed' AND
        ((sender_uid=$1 AND receiver_uid=$2) OR (sender_uid=$2 AND receiver_uid=$1))
        RETURNING id,cleanup_pending`,[a,b]);
      await c.query('COMMIT');
    } catch(e) {
      await c.query('ROLLBACK');
      throw e;
    } finally { c.release(); }
    await Promise.all(rows.rows.filter(r=>r.cleanup_pending).map(r=>this.closeMedia(r.id)));
  }

  async sweep() {
    await this.pool.query(`UPDATE games SET status='cancelled' WHERE private_peer IS NOT NULL AND status IN ('lobby','playing')
      AND updated_at <= now()-CASE WHEN status='lobby' THEN interval '2 minutes' ELSE interval '30 minutes' END`);
    await this.pool.query(`UPDATE private_connections SET ${finish} WHERE status<>'closed' AND expires_at<=now()`);
    const rows=await this.pool.query('SELECT id FROM private_connections WHERE cleanup_pending ORDER BY closed_at LIMIT 40');
    await Promise.all(rows.rows.map(r=>this.closeMedia(r.id)));
    await this.pool.query("DELETE FROM private_connections WHERE closed_at<now()-interval '24 hours' AND NOT cleanup_pending");
  }
}
