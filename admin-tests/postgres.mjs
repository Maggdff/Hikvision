import { JSDOM } from 'jsdom';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { buildApp } from '../backend/dist/create-app.js';
import { migrate } from '../backend/dist/db/migrate.js';
const pg = createRequire(new URL('../backend/package.json', import.meta.url))('pg');
const url = process.env.TEST_DATABASE_URL;
assert(url && new URL(url).hostname === '127.0.0.1' && process.env.STAGE_PG_DIR);
const pool = new pg.Pool({ connectionString: url });
const app = buildApp({
  pool,
  voice: {},
  consoleRoles: { owner: 'owner', accountant: 'accountant', manager: 'manager' },
  requireAdminMfa: true,
  verifier: {
    async verify(uid) {
      assert(['owner', 'accountant', 'manager', 'member'].includes(uid));
      return { uid, mfa: true };
    },
  },
});
const { window } = new JSDOM(readFileSync(new URL('../backend/public/admin/index.html', import.meta.url), 'utf8'));
globalThis.document = window.document;
globalThis.Option = window.Option;
window.HTMLDialogElement.prototype.close = function () {
  this.open = false;
};
window.HTMLDialogElement.prototype.showModal = function () {
  this.open = true;
};
const $ = (s) => document.querySelector(s);
async function wait(test) {
  for (let i = 0; i < 500; i++) {
    if (test()) return;
    await new Promise((resolve) => setTimeout(resolve, 25));
  }
  throw Error('page timed out ' + $('#notice').textContent + ' ' + $('output').textContent);
}
try {
  const { data_directory } = (await pool.query('show data_directory')).rows[0];
  assert.equal(
    path.normalize(data_directory).toLowerCase(),
    path.normalize(process.env.STAGE_PG_DIR).toLowerCase(),
  );
  assert.equal((await pool.query("SELECT to_regclass('public.gifts') AS tbl")).rows[0].tbl, null);
  await migrate(url);
  const base = await app.listen({ host: '127.0.0.1', port: 0 });
  const http = globalThis.fetch;
  let identity = 'manager';
  globalThis.fetch = (url, options) => {
    if (url === '/api/config') return Response.json({ key: 'test' });
    if (url.startsWith('https://identitytoolkit.')) return Response.json({ idToken: identity });
    assert(url.startsWith('/v1/'));
    return http(base + url, options);
  };
  await import('../backend/public/admin/panel.js');
  async function enter(uid, section) {
    identity = uid;
    await $('#login').onsubmit({ preventDefault() {} });
    await wait(() => $('.grid'));
    $('[data-key="' + section + '"]').click();
    await wait(() => $('#content .tools'));
  }
  async function save() {
    await $('#editor').onsubmit({ preventDefault() {} });
    assert(!$('dialog').open, $('#editor output').textContent);
    await wait(() => $('#notice').textContent === 'تم الحفظ');
    $('#logout').click();
  }
  await enter('manager', 'gifts');
  const rose = [...document.querySelectorAll('article')].find((x) => x.textContent.includes('rose'));
  rose.querySelector('button').click();
  $('#editor input[type=number]').value = '31';
  await save();
  assert.equal(
    Number((await pool.query("SELECT price_coins FROM gifts WHERE id='rose'")).rows[0].price_coins),
    31,
  );
  console.log('gift rose 10 -> 31 verified in PostgreSQL');
  assert.equal((await http(base + '/v1/me', { headers: { authorization: 'Bearer member' } })).status, 200);
  await enter('accountant', 'requests');
  $('.tools button:last-child').click();
  const fields = document.querySelectorAll('#editor input');
  for (const [i, value] of ['member', '123', 'integration test'].entries()) fields[i].value = value;
  await save();
  assert.equal((await pool.query('SELECT count(*) FROM ledger_entries')).rows[0].count, '0');
  await enter('owner', 'requests');
  await wait(() => $('td button'));
  $('td button').click();
  await save();
  const ledger = (
    await pool.query(
      'SELECT direction,sum(amount) amount FROM ledger_entries GROUP BY direction ORDER BY direction',
    )
  ).rows;
  assert.deepEqual(
    ledger.map((x) => [x.direction, Number(x.amount)]),
    [
      ['credit', 123],
      ['debit', 123],
    ],
  );
  console.log('accountant request -> zero postings -> owner approval -> balanced 123/123');
} finally {
  $('#logout').click();
  await app.close();
  await pool.end();
}
