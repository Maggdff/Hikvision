import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { PGlite } from '../cat/preview/tools/arcade-local-preview/node_modules/@electric-sql/pglite/dist/index.js';
import { CoinArcadeService, coinArcadeTables } from '../../backend/dist/games/coin-arcade.js';

const db = new PGlite();
const root = new URL('../../backend/migrations/', import.meta.url);
const query = async (...args) => {
  const result = await db.query(...args);
  return { ...result, rowCount: result.rows.length || result.affectedRows || 0 };
};
try {
  await db.exec('CREATE TABLE rooms(id uuid PRIMARY KEY)');
  for (const file of ['001_ledger','013_games','015_game_kinds','016_game_coins','053_coin_arcade_rounds']) {
    await db.exec(await readFile(new URL(file+'.sql', root),'utf8'));
  }
  await db.exec(`BEGIN;
    INSERT INTO ledger_accounts(code,name,kind,currency) VALUES
      ('wallet:test-a','Test A','wallet_points','COIN'),
      ('wallet:test-b','Test B','wallet_points','COIN'),
      ('test:source','Test supply','platform','COIN');
    INSERT INTO ledger_transactions(idempotency_key,type) VALUES ('test:a','points_purchase'),('test:b','points_purchase');
    INSERT INTO ledger_entries(transaction_id,account_id,direction,amount)
    SELECT t.id,a.id,x.dir,100000
      FROM (VALUES ('test:a','wallet:test-a','credit'),('test:a','test:source','debit'),
        ('test:b','wallet:test-b','credit'),('test:b','test:source','debit')) x(ref,account,dir)
      JOIN ledger_transactions t ON t.idempotency_key=x.ref JOIN ledger_accounts a ON a.code=x.account;
    COMMIT;`);
  let now = 90001;
  const service = new CoinArcadeService({ connect: async () => ({query, release(){}}) }, () => now, () => 0);
  let expected = 100000;
  for (const [game, options] of Object.entries(coinArcadeTables)) {
    const roundId = Math.floor(now / 30000);
    const input = { roundId, selection:options[0].id, amount:'2345' };
    const first = await service.bet(game,'test-a',input,'first');
    assert.equal(Number(first.player.balance), expected-2345);
    assert.equal(first.round.outcome, null);
    assert.equal(Number((await service.bet(game,'test-a',input,'first')).player.balance), expected-2345);
    await assert.rejects(service.bet(game,'test-a',{...input,amount:'2346'},'first'),{ code:'request_id_mismatch' });
    await service.bet(game,'test-a',{...input, amount:'3'},'second');
    assert.deepEqual((await service.state(game,'test-b')).player.bets,[]);
    await assert.rejects(service.bet(game,'test-a',{...input,amount:'9999999'},'huge'),{ code:'insufficient_funds' });
    now += 22001;
    await assert.rejects(service.bet(game,'test-a',input,'late'),{ code:'betting_closed' });
    expected += 2348 * (options[0].multiplier-1);
    const [a,b] = [await service.state(game,'test-a'), await service.state(game,'test-b')];
    assert.equal(a.round.outcome,b.round.outcome);
    assert.equal(Number(a.player.balance),expected);
    assert.equal(Number(b.player.balance),100000);
    assert.equal(Number((await service.bet(game,'test-a', input,'first')).player.balance),expected);
    now += 8000;
    await assert.rejects(service.bet(game,'test-a',input,'stale'),{ code:'stale_round' });
    const count = (await query("SELECT count(*)::int AS n FROM ledger_transactions WHERE idempotency_key=$1",
      [JSON.stringify(['coin-arcade-payout',game,roundId,'test-a'])])).rows[0].n;
    assert.equal(count,1);
    console.log(game + ' pass: private bets, custom staking, stale rejection, one payout, shared result');
  }
} finally {
  await db.close();
}
