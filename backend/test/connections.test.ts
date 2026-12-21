import {describe,it,expect,beforeAll,beforeEach,afterAll} from 'vitest';
import pg from 'pg';
import {buildApp} from '../src/create-app.js';
import {migrate} from '../src/db/migrate.js';
import {Connections} from '../src/social/connections.js';

const url=process.env.TEST_DATABASE_URL;
const suite=url?describe:describe.skip;
suite('mutual connections and private LiveKit admission',()=>{
  let pool:pg.Pool;
  let app:ReturnType<typeof buildApp>;
  const closed:string[]=[];
  const voice={
    publicUrl:'wss://test.invalid',
    async issueToken(p:{uid:string;roomId:string}){return p.roomId+'-'+p.uid;},
    async closeRoom(id:string){closed.push(id);},
    async removeParticipant(){}, async setCanPublish(){}, async muteParticipant(){}
  };
  beforeAll(async()=>{
    const admin=new pg.Client({connectionString:url});
    await admin.connect(); await admin.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;');await admin.end();
    await migrate(url!);pool=new pg.Pool({connectionString:url});
    app=buildApp({pool,voice,verifier:{async verify(uid:string){return {uid};}}});
  });
  beforeEach(async()=>{
    closed.length=0;
    await pool.query("TRUNCATE private_connections,dm_blocks,follows,games CASCADE");
    await pool.query("INSERT INTO follows(follower_uid,followee_uid) VALUES ('a','b'),('b','a'),('c','b'),('b','c')");
  });
  afterAll(async()=>{await app.close();await pool.end();});
  const api=(uid:string,method:'GET'|'POST'|'DELETE'|'PUT',url:string,body?:object)=>app.inject({method,url:'/v1'+url,headers:{authorization:'Bearer '+uid},payload:body});
  const path='/me/connections';
  const invite=(uid='a',peerUid='b',kind='call')=>api(uid,'POST',path,{kind,peerUid});
  const challenge=(uid='a',peerUid='b',kind='orbit')=>api(uid,'POST','/games/challenge',{peerUid,kind});
  it('keeps friend challenges private and outside public discovery and scores',async()=>{
    expect((await challenge('a','c')).statusCode).toBe(403);
    expect((await challenge('a','b','cat')).statusCode).toBe(400);
    const id=(await challenge()).json().id;
    expect(id).toBeTruthy();
    expect((await challenge()).json().id).toBe(id);
    expect((await challenge('c')).statusCode).toBe(409);
    const p='/games/'+id;
    expect((await api('b','GET',path)).json().items[0]).toMatchObject({kind:'challenge',status:'pending',incoming:true,id});
    expect((await api('c','GET',p)).statusCode).toBe(404);
    for(const suffix of ['join','cancel','start','leave']) expect((await api('c','POST',p+'/'+suffix)).statusCode).toBe(404);
    expect((await api('b','GET','/games')).json().games).toEqual([]);
    expect((await api('c','POST','/games/quick',{kind:'orbit'})).json().id).not.toBe(id);
    expect((await api('b','POST',p+'/join')).statusCode).toBe(204);
    expect((await api('a','GET',path)).json().items[0]).toMatchObject({status:'active',incoming:false});
    expect((await api('a','POST',p+'/start')).statusCode).toBe(204);
    const g=(await api('b','GET',p)).json();
    expect(g.privateGame).toBe(true);
    expect((await api('a','POST',p+'/action',{type:'resign',version:g.version})).json().winnerUid).toBe('b');
    expect((await api('b','GET','/games/standings')).json().totals.played).toBe(0);
    expect((await api('a','GET',path)).json().items).toEqual([]);
  });
  it('handles declining, expiry, concurrent invitations, and revocation after blocking',async()=>{
    const group=await Promise.all([challenge('a','b','chess'),challenge('c','b','domino')]);
    expect(group.map(r=>r.statusCode).sort()).toEqual([200,409]);
    const id=group.find(r=>r.statusCode===200)!.json().id;
    expect((await api('b','POST','/games/'+id+'/cancel')).statusCode).toBe(204);
    const old=(await challenge()).json().id;
    await pool.query("UPDATE games SET updated_at=now()-interval '121 seconds' WHERE id=$1",[old]);
    expect((await api('b','POST','/games/'+old+'/join')).statusCode).toBe(404);
    const current=(await challenge()).json().id;
    expect(current).not.toBe(old);
    expect((await api('a','PUT','/dm-blocks/b')).statusCode).toBe(204);
    expect((await api('b','GET',path)).json().items).toEqual([]);
    expect((await api('b','POST','/games/'+current+'/join')).statusCode).toBe(404);
    expect((await pool.query('SELECT status FROM games WHERE id=$1',[current])).rows[0].status).toBe('cancelled');
  });
  it('prevents self calls, non-mutual calls, stale IDs and unknown kinds',async()=>{
    expect((await invite('a','a')).statusCode).toBe(400);
    expect((await invite('a','c')).statusCode).toBe(403);
    expect((await invite('a','b','admin')).statusCode).toBe(400);
    expect((await api('b','POST',path+'/invalid/join')).statusCode).toBe(400);
  });
  it('issues participant-only audio credentials after explicit acceptance, closes on block',async()=>{
    const a=(await invite()).json();
    const p=path+'/'+a.id;
    expect((await api('a','POST',p+'/join')).statusCode).toBe(403);
    expect((await api('a','POST',p+'/accept')).statusCode).toBe(403);
    expect((await api('c','POST',p+'/accept')).statusCode).toBe(404);
    expect((await api('c','GET',path)).json().items).toEqual([]);
    expect((await api('b','POST',p+'/accept')).json()).toMatchObject({status:'active',incoming:true});
    expect((await api('a','POST',p+'/heartbeat')).json().status).toBe('active');
    expect((await api('a','POST',p+'/join')).json().token).toBe('private-'+a.id+'-a');
    expect((await api('b','POST',p+'/join')).json().token).toBe('private-'+a.id+'-b');
    expect((await api('c','POST',p+'/join')).statusCode).toBe(404);
    expect((await api('c','DELETE',p)).statusCode).toBe(404);
    expect((await api('a','PUT','/dm-blocks/b')).statusCode).toBe(204);
    expect(closed).toEqual(['private-'+a.id]);
    expect((await api('b','POST',p+'/join')).statusCode).toBe(404);
    expect((await invite('b','a')).statusCode).toBe(403);
  });
  it('serializes competing callers and retries without duplicating the ring',async()=>{
    const result=await Promise.all([invite(),invite('c')]);
    expect(result.map(x=>x.statusCode).sort()).toEqual([200,409]);
    const id=result.find(x=>x.statusCode===200)!.json().id;
    const uid=result[0]!.statusCode===200?'a':'c';
    expect((await invite(uid)).json().id).toBe(id);
    expect((await api('b','DELETE',path+'/'+id)).statusCode).toBe(204);
    expect(closed).toEqual([]);
  });
  it('expires abandoned calls even if one side keeps polling',async()=>{
    const id=(await invite()).json().id;
    await api('b','POST',path+'/'+id+'/accept');
    await pool.query("UPDATE private_connections SET receiver_seen=now()-interval '60 seconds'");
    await api('a','POST',path+'/'+id+'/heartbeat');
    expect((await api('a','POST',path+'/'+id+'/join')).statusCode).toBe(404);
    await new Connections(pool,voice).sweep();
    expect(closed).toEqual(['private-'+id]);
  });
  for(const kind of ['guardian','bond']){
    it(kind+' is consensual, exclusive and revoked when friendship ends',async()=>{
      const id=(await invite('a','b',kind)).json().id;
      const p=path+'/'+id;
      expect((await invite('c','b',kind)).statusCode).toBe(200);
      expect((await api('b','POST',p+'/accept')).statusCode).toBe(200);
      expect((await api('b','GET',path)).json().items).toHaveLength(1);
      expect((await api('a','POST',p+'/join')).statusCode).toBe(403);
      expect((await invite('c','b',kind)).statusCode).toBe(409);
      expect((await api('a','DELETE','/follows/b')).statusCode).toBe(204);
      expect((await api('b','GET',path)).json().items).toHaveLength(0);
    });
  }
});
