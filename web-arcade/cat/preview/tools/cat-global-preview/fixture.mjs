import {randomInt} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {PGlite} from '../arcade-local-preview/node_modules/@electric-sql/pglite/dist/index.js';
import {CatTableService,CYCLE_MS} from '../../../../../backend/dist/games/cat-table.js';
const fixtureError=(code)=>Object.assign(new Error(code),{code});
export const fixturePlayers=['sample-a','sample-b'];
export const currencyLabel='synthetic';
export async function createFixture({now,clock,draw=()=>randomInt(0x100000000)/0x100000000}={}) {
  const db=new PGlite(); // in-memory only; never reads DATABASE_URL or app credentials
  let clockMs=now??Date.now();
  const ms=clock??(()=>clockMs);
  await db.exec('CREATE TABLE rooms(id uuid PRIMARY KEY)');
  // Isolated tables for the win notice hooks added in main. No active rule.
  await db.exec(`CREATE TABLE room_presence(uid text,room_id uuid,last_seen timestamptz);
    CREATE TABLE user_vip(uid text,entry_mode text,expires_at timestamptz);
    CREATE TABLE room_notice_rules(id serial,kind text,active boolean,min_win integer,priority integer,asset_path text);
    CREATE TABLE room_notices(source_key text UNIQUE,room_id uuid,kind text,actor_uid text,amount integer,asset_path text,created_at timestamptz);`);
  for(const name of ['001_ledger','013_games','015_game_kinds','016_game_coins','017_public_games']){
    await db.exec(await readFile(new URL('../../backend/migrations/'+name+'.sql',import.meta.url),'utf8'));
  }
  await db.exec(`BEGIN;
    INSERT INTO ledger_accounts(code,name,kind,currency) VALUES
      ('wallet:sample-a','Synthetic A','wallet_points','COIN'),
      ('wallet:sample-b','Synthetic B','wallet_points','COIN'),
      ('fixture:source','Synthetic source','platform','COIN');
    INSERT INTO ledger_transactions(idempotency_key,type) VALUES
      ('fixture:a','points_purchase'),('fixture:b','points_purchase');
    INSERT INTO ledger_entries(transaction_id,account_id,direction,amount)
    SELECT t.id,a.id, e.dir,1000
    FROM (VALUES ('fixture:a','wallet:sample-a','credit'),('fixture:b','wallet:sample-b','credit'),
    ('fixture:a','fixture:source','debit'),('fixture:b','fixture:source','debit')) e(ikey,akey,dir)
    JOIN ledger_transactions t ON t.idempotency_key=e.ikey JOIN ledger_accounts a ON a.code=e.akey;
    COMMIT;`);
  const query=async(...args)=>{const r=await db.query(...args);return {...r,rowCount:r.rows.length||r.affectedRows||0};};
  let actionTime;
  const service=new CatTableService({connect:async()=>({query,release(){}})},draw,()=>actionTime??ms());
  const assertFixtureUser=uid=>{if(!fixturePlayers.includes(uid)) throw fixtureError('fixture_user_only');};
  let pending=Promise.resolve();
  const serial=fn=>{const next=pending.then(fn); pending=next.catch(()=>{});return next;};
  const seen=new Map(); // retry dedupe only in this disposable, single-worker fixture
  return {
    state(uid){return serial(()=>{ assertFixtureUser(uid);return service.state(uid); });},
    action(uid,action,requestId){return serial(async()=>{
      assertFixtureUser(uid);
      if(!action||typeof action!=='object'||Array.isArray(action))throw fixtureError('invalid_action');
      if(typeof requestId!=='string'||!/^[A-Za-z0-9_-]{1,64}$/.test(requestId))throw fixtureError('invalid_request');
      const {type,roundId,item,group,amount}=action;
      if(!['bet','betGroup','clear'].includes(type)||!Number.isSafeInteger(roundId)||
          (type==='bet'&&!Number.isSafeInteger(item))||
          (type==='betGroup'&&!['veg','meat'].includes(group))||
          (type!=='clear'&&!Number.isSafeInteger(amount)))throw fixtureError('invalid_action');
      const key=uid+':'+requestId;
      const signature=JSON.stringify([type,roundId,item,group,amount]);
      if(seen.has(key)){
        if(seen.get(key)!==signature)throw fixtureError('request_id_mismatch');
        return service.state(uid);
      }
      const receivedAt=ms();
      if(Math.floor(receivedAt/CYCLE_MS)!==roundId)throw fixtureError('stale_round');
      // The same arrival time is used by the original authority while dispatch runs;
      // no clock or result can be supplied from the browser.
      actionTime=receivedAt;
      try{
        const result=type==='bet'? await service.bet(uid,item,amount) :
          type==='betGroup' ? await service.betGroup(uid,group,amount) : await service.clear(uid);
        if(result.roundId!==roundId)throw fixtureError('stale_round');
        seen.set(key,signature);
        // Retain all successful IDs until this disposable session ends.
        return result;
      } finally {actionTime=undefined;}
    });},
    settlementCount(uid,roundId){
      return serial(async()=>Number((await query('SELECT count(*)::int AS count FROM ledger_transactions WHERE idempotency_key=$1',
        [`cat:${roundId}:${uid}:payout`])).rows[0].count));
    },
    advance(delta){if(clock||!Number.isSafeInteger(delta)||delta<0)throw fixtureError('invalid_fixture_clock');clockMs+=delta;},
    close(){return serial(()=>db.close());}
  };
}
