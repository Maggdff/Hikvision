import { PGlite } from '@electric-sql/pglite';
import { readFile } from 'node:fs/promises';
import { strict as assert } from 'node:assert';
import { EconomyService } from '../../backend/dist/economy/service.js';
import { ArcadeWallet } from '../../backend/dist/arcade/wallet.js';

const db = new PGlite();
try {
  await db.exec(await readFile(new URL('../../backend/migrations/001_ledger.sql', import.meta.url),'utf8'));
  await db.exec(`
    BEGIN;
    INSERT INTO ledger_accounts(code, name, kind, currency) VALUES
      ('wallet:arcade-test-a', 'Fixture A', 'wallet_points', 'COIN'),
      ('wallet:arcade-test-b', 'Fixture B', 'wallet_points', 'COIN'),
      ('platform:purchase-test', 'Fixture source', 'platform', 'COIN');
    INSERT INTO ledger_transactions(idempotency_key,type) VALUES
      ('fixture:arcade-wallet-a','points_purchase'),('fixture:arcade-wallet-b','points_purchase');
    INSERT INTO ledger_entries(transaction_id,account_id,direction,amount) VALUES
      (1,3,'debit',125), (1,1,'credit',125), (2,3,'debit',70), (2,2,'credit',70);
    COMMIT;`);
  const economy = new EconomyService({query:(...args)=>db.query(...args)});
  const wallet = new ArcadeWallet(economy);
  assert.deepEqual(await wallet.balance({uid:'arcade-test-a'}),{currency:'COIN',balance:125});
  assert.deepEqual(await wallet.balance({uid:'arcade-test-b'}),{currency:'COIN',balance:70});
  assert.deepEqual(await wallet.balance({uid:'missing-test-user'}),{currency:'COIN',balance:0});
  assert.equal((await db.query('SELECT count(*)::int AS n FROM ledger_transactions')).rows[0].n,2);
  console.log('Existing COIN ledger: two fixture balances read correctly; no new transaction.');
} finally { await db.close(); }
