import { describe, it, expect, beforeAll, beforeEach, afterAll } from 'vitest';
import pg from 'pg';
import { buildApp } from '../src/create-app.js';
import { migrate } from '../src/db/migrate.js';
import type { TokenVerifier } from '../src/auth.js';
import type { VoiceProvider } from '../src/voice.js';

const url = process.env.TEST_DATABASE_URL;
const d = url ? describe : describe.skip;
class FakeVerifier implements TokenVerifier { async verify(t: string) { return { uid: t }; } }
class FakeVoice implements VoiceProvider {
  publicUrl = 'wss://fake';
  async issueToken(p: { uid: string }) { return p.uid; }
  async setCanPublish() {} async muteParticipant() {} async removeParticipant() {} async closeRoom() {}
}

d('public games outside rooms (Postgres)', () => {
  let pool: pg.Pool; let app: ReturnType<typeof buildApp>;
  beforeAll(async () => {
    const a = new pg.Client({ connectionString: url }); await a.connect();
    await a.query('DROP SCHEMA public CASCADE; CREATE SCHEMA public;'); await a.end();
    await migrate(url!); pool = new pg.Pool({ connectionString: url, max: 10 });
  });
  afterAll(async () => { await app?.close(); await pool?.end(); });
  beforeEach(async () => {
    await pool.query('TRUNCATE games CASCADE');
    app = buildApp({ pool, verifier: new FakeVerifier(), voice: new FakeVoice() });
  });
  const call = (uid: string, method: 'GET' | 'POST', path: string, body?: object) =>
    app.inject({ method, url: `/v1${path}`, headers: { authorization: `Bearer ${uid}` }, payload: body });

  it('plays orbit through matchmaking with versioned moves and a public result',async()=>{
    const match=async (uid:string)=>(await call(uid,'POST','/games/quick',{kind:'orbit'})).json().id;
    const id=await match('sun');
    expect(await match('moon')).toBe(id);
    const path='/games/'+id;
    expect((await call('sun','POST',path+'/start')).statusCode).toBe(403);
    let game=(await call('sun','GET',path)).json();
    const first=game.board.turnUid;
    expect((await call(first,'POST',path+'/action',{type:'drop',column:1})).statusCode).toBe(409);
    for(const column of [0,0,1,1,2,2,3]) {
      const r=await call(game.board.turnUid,'POST',path+'/action',{type:'drop',column,version:game.version});
      expect(r.statusCode).toBe(200);
      game=r.json();
    }
    expect(game.status).toBe('finished');
    expect(game.winnerUid).toBe(first);
    expect((await call(first,'GET','/games/standings')).json().recent[0]).toMatchObject({kind:'orbit',result:'win'});
  });
  it('matches exactly two chess players and resumes a duplicate request', async () => {
    const quick=(u:string)=>call(u,'POST','/games/quick',{kind:'chess'});
    const ids = await Promise.all(['aa','bb','cc','dd','aa'].map(quick));
    expect(ids.map(x=>x.statusCode)).toEqual([200,200,200,200,200]);
    expect(ids[0]!.json().id).toBe(ids[4]!.json().id);
    expect(new Set(ids.map(x=>x.json().id)).size).toBe(2);
    const list=(await call('aa','GET','/games')).json().games;
    expect(list.map((g: {players:number})=>g.players)).toEqual([2,2]);
    expect((await call('aa','POST','/games/quick',{kind:'cat'})).statusCode).toBe(400);
    expect((await call('aa','POST','/games/quick',{kind:'wheel'})).statusCode).toBe(400);
    expect((await call('aa','POST','/games/quick',{kind:'ludo'})).statusCode).toBe(409);
  });
  it('excludes blocked peers and room results from matching and public standings',async()=>{
    const quick=(u:string)=>call(u,'POST','/games/quick',{kind:'chess'});
    const first=(await quick('host')).json().id;
    await pool.query("INSERT INTO dm_blocks(blocker_uid,blocked_uid) VALUES ('host','blocked')");
    expect((await call('blocked','GET','/games')).json().games).toEqual([]);
    expect((await call('blocked','POST','/games/'+first+'/join')).statusCode).toBe(403);
    const other=(await quick('blocked')).json().id;
    expect(other).not.toBe(first);
    expect((await quick('guest')).json().id).toBe(first);
    const available=(await call('guest','GET','/games')).json().games;
    expect(available[0]).toMatchObject({id:first,joined:true,players:2,max:2});
    expect(available[1]).toMatchObject({id:other,joined:false});
    expect((await call('host','POST','/games/'+first+'/start')).statusCode).toBe(403);
    const current=(await call('host','GET','/games/'+first)).json();
    expect((await call('host','POST','/games/'+first+'/action',{type:'resign',version:0})).statusCode).toBe(409);
    expect((await call('host','POST','/games/'+first+'/action',{type:'resign',version:current.version})).statusCode).toBe(200);
    const roomId=(await call('guest','POST','/rooms',{title:'مباراة خاصة'})).json().id;
    await pool.query("INSERT INTO games(kind,room_id,host_uid,winner_uid,status) VALUES ('chess',$1,'host','host','finished')",[roomId]);
    const stats=(await call('guest','GET','/games/standings')).json();
    expect(stats.totals).toEqual({played:1,wins:1,variety:1,weekly:1});
    expect(stats.leaders).toEqual([{uid:'guest',wins:1}]);
    expect(stats.recent[0].result).toBe('win');
    expect(stats.recent[0].state).toBeUndefined();
    await pool.query("UPDATE games SET updated_at=now()-interval '8 days' WHERE id=$1",[first]);
    expect((await call('guest','GET','/games/standings')).json().leaders).toEqual([]);
  });
  it('anyone can open a public table, others find and join it, play without any room', async () => {
    const gid = (await call('uid-h', 'POST', '/games', { kind: 'chess' })).json().id as string;
    expect((await call('uid-h', 'POST', '/games', { kind: 'uno' })).statusCode).toBe(409); // طاولة واحدة لكل مضيف
    const list = (await call('uid-b', 'GET', '/games')).json().games as any[];
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({ id: gid, kind: 'chess', status: 'lobby', players: 1, max: 2 });
    expect((await call('uid-b', 'POST', `/games/${gid}/join`)).statusCode).toBe(204);
    expect((await call('uid-h', 'POST', `/games/${gid}/start`)).statusCode).toBe(403);
    const g = (await call('uid-b', 'GET', `/games/${gid}`)).json();
    expect(g.roomId).toBeNull();
    expect(g.status).toBe('playing');
    expect((await call('uid-h', 'POST', `/games/${gid}/cancel`)).statusCode).toBe(403);
    expect((await call('uid-h','POST','/games/'+gid+'/action',{type:'resign',version:g.version})).statusCode).toBe(200);
    expect((await call('uid-b', 'GET', '/games')).json().games).toHaveLength(0);
  });
  it('room-bound games still work and are not listed publicly', async () => {
    const rid = (await call('uid-h', 'POST', '/rooms', { title: 'غرفة الألعاب' })).json().id as string;
    await call('uid-h', 'POST', `/rooms/${rid}/join`);
    expect((await call('uid-h', 'POST', `/rooms/${rid}/games`, { kind: 'uno' })).statusCode).toBe(201);
    expect((await call('uid-b', 'GET', '/games')).json().games).toHaveLength(0);
  });
  it('creates one public domino table across concurrent requests, and applies a move once', async () => {
    const created = await Promise.all([1, 2].map(() => call('host', 'POST', '/games', { kind: 'domino' })));
    expect(created.map(r => r.statusCode).sort()).toEqual([201, 409]);
    const path = '/games/' + created.find(r => r.statusCode === 201)!.json().id;
    expect((await call('peer', 'POST', path + '/join')).statusCode).toBe(204);
    expect((await call('host', 'POST', path + '/start')).statusCode).toBe(403);
    await pool.query("UPDATE games SET turn_deadline=now()-interval '1 second' WHERE id=$1",[path.split('/').pop()]);
    const guest = (await call('guest', 'GET', path)).json();
    expect(guest.board.hand).toEqual([]);
    const uid = guest.board.turnUid;
    const current = (await call(uid, 'GET', path)).json();
    const move = {type: 'play', tile: current.board.hand[0].tile, side: 'right', version: current.version};
    const responses = await Promise.all([1, 2].map(() => call(uid, 'POST', path + '/action', move)));
    expect(responses.map(r => r.statusCode).sort()).toEqual([200, 409]);
    const after = (await call(uid, 'GET', path)).json();
    expect(after.version).toBe(current.version + 1);
    expect(after.board.chain).toHaveLength(1);
    expect(after.board.hand).toHaveLength(6);
  });
});
