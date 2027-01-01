import { JSDOM } from 'jsdom';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import path from 'node:path';
import { deflateSync } from 'node:zlib';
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
  assetsBaseUrl: 'https://media.example.test',
  photoStore: {
    async put(key, bytes) {
      assert.match(key, /^store\/.+\.svga$/);
      assert(bytes.length > 16);
    },
    async remove() {},
    publicUrl(key) { return 'https://media.example.test/' + key; },
  },
  consoleRoles: { owner: 'owner', accountant: 'accountant', manager: 'manager' },
  verifier: {
    async verify(uid) {
      assert(['owner', 'accountant', 'manager', 'member'].includes(uid));
      return { uid, signInProvider: 'google.com' };
    },
  },
});
const { window } = new JSDOM(readFileSync(new URL('../backend/public/admin/index.html', import.meta.url), 'utf8'), { url: 'https://voiceup.example.test/admin/' });
globalThis.document = window.document;
let googleLogin;
globalThis.google = { accounts: { id: {
  initialize(options) {
    assert.equal(options.client_id, 'test-client');
    googleLogin = options.callback;
  },
  renderButton(element) { assert.equal(element.id, 'google-login'); },
  disableAutoSelect() {},
} } };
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
    if (url === '/api/config') return Response.json({ key: 'test', googleClientId: 'test-client' });
    if (url.startsWith('https://identitytoolkit.')) return Response.json({ idToken: identity });
    assert(url.startsWith('/v1/'));
    return http(base + url, options);
  };
  await import('../backend/public/admin/panel.js');
  await wait(() => googleLogin);
  async function enter(uid, section) {
    identity = uid;
    await googleLogin({ credential: 'test-google' });
    await wait(() => $('.grid'));
    $('[data-key="' + section + '"]').click();
    await wait(() => $(section==='appearance'?'#content article button':'#content .tools'));
  }
  async function save(receipt = 'تم الحفظ') {
    await $('#editor').onsubmit({ preventDefault() {} });
    assert(!$('dialog').open, $('#editor output').textContent);
    await wait(() => $('#notice').textContent === receipt);
    $('#logout').click();
  }
  async function createContent(section, values) {
    await enter('manager', section);
    $('.tools button:last-child').click();
    for (const [key, value] of Object.entries(values)) {
      const input = $('#editor').elements.namedItem(key);
      assert(input, key);
      input.value = value;
      input.dispatchEvent(new window.Event('change', { bubbles: true }));
    }
    assert($('#editor').checkValidity(), section);
    await save();
  }
  await enter('owner','appearance');
  $('#content .grid article:first-child button').click();
  $('#editor [name=enabled]').checked=true;
  $('#editor [name=title]').value='Welcome';
  await save();
  await enter('owner','appearance');
  $('#content .grid article:last-child button').click();
  $('#editor [name=live]').value='https://example.test/home.png';
  await save();
  await enter('owner','appearance');
  $('#content [name=accent]').value='#4499AA';
  $('#content [name=tab2]').value='Play';
  const publish=Array.from(document.querySelectorAll('#content button')).find(b=>b.textContent==='معاينة ونشر');
  assert(publish);
  publish.click();
  await save();
  const ui=await (await http(base+'/v1/appearance',{headers:{authorization:'Bearer member'}})).json();
  assert.equal(ui.navigation.live,'https://example.test/home.png');
  assert.equal(ui.launch.title,'Welcome');
  assert.equal(ui.navigation.patch.labels[2],'Play');
  assert.equal(ui.navigation.patch.accent,'#4499AA');
  await enter('owner','packages');
  await wait(()=>$('tbody button'));
  $('tbody button').click();
  $('#editor [name=coins]').value='32145';
  await save();
  assert.equal((await pool.query('SELECT coins FROM recharge_packages ORDER BY sort_order LIMIT 1')).rows[0].coins,32145);
  await createContent('giftSections', { id: 'special', nameAr: 'مختارات' });
  await createContent('storeSections', { id: 'new_mics', nameAr: 'ميكروفونات', kind: 'mic' });
  await createContent('frames', {
    id: 'new_mic', nameAr: 'ميكروفون', nameEn: 'Mic', sectionId: 'new_mics',
    priceCoins: '20', assetPath: 'mics/gold.svga',
  });
  assert.equal((await pool.query("SELECT section_id FROM frames WHERE id='new_mic'")).rows[0].section_id, 'new_mics');
  await enter('manager', 'storeSections');
  const section = [...document.querySelectorAll('article')].find((item) => item.textContent.includes('new_mics'));
  section.querySelector('button.secondary').click();
  const editor = $('#editor').elements;
  assert.equal(editor.namedItem('sectionId').value, 'new_mics');
  editor.namedItem('id').value = 'uploaded_mic';
  editor.namedItem('nameAr').value = 'مايك';
  editor.namedItem('nameEn').value = 'Uploaded mic';
  editor.namedItem('priceCoins').value = '45';
  editor.namedItem('minVip').value = '3';
  const file = editor.namedItem('upload');
  const movie = deflateSync(Buffer.concat([Buffer.from([10, 15]), Buffer.from('custom-svga-2.0')]));
  Object.defineProperty(file, 'files', { value: [new File([movie], 'mic.svga')] });
  file.dispatchEvent(new window.Event('change'));
  assert($('#editor').checkValidity());
  await save();
  const catalog = await http(base + '/v1/store/catalog', { headers: { authorization: 'Bearer member' } });
  const product = (await catalog.json()).items.find((item) => item.id === 'uploaded_mic');
  assert.equal(product.kind, 'mic');
  assert.equal(product.priceCoins, 45);
  assert.match(product.assetUrl, /^https:\/\/media\.example\.test\/store\/.+\.svga$/);
  assert.equal((await pool.query("SELECT min_vip FROM frames WHERE id='uploaded_mic'")).rows[0].min_vip, 3);
  await createContent('banners', { title: 'Season', pageTitle: 'News', pageBody: 'Hello' });
  await createContent('banners', { title: 'Link', destination: 'link', targetUrl: 'https://example.test/ad' });
  const ads = await pool.query("SELECT page_body,target_url FROM banners WHERE title IN ('Season','Link') ORDER BY title");
  assert.equal(ads.rows[0].target_url, 'https://example.test/ad');
  assert.equal(ads.rows[1].page_body, 'Hello');
  await createContent('notices', { name: 'Rose', giftId: 'rose', assetPath: 'notice/rose.svga' });
  await createContent('notices', { name: 'Win', kind: 'win', minWin: '250', assetPath: 'notice/win.svga' });
  assert.equal((await pool.query("SELECT id FROM room_notice_rules WHERE gift_id='rose' OR min_win=250")).rowCount, 2);
  await enter('manager', 'gifts');
  const rose = [...document.querySelectorAll('article')].find((x) => x.textContent.includes('rose'));
  rose.querySelector('button').click();
  $('#editor input[type=number]').value = '31';
  $('#editor select[name=sectionId]').value = 'special';
  await save();
  assert.equal(
    Number((await pool.query("SELECT price_coins FROM gifts WHERE id='rose'")).rows[0].price_coins),
    31,
  );
  assert.equal((await pool.query("SELECT section_id FROM gifts WHERE id='rose'")).rows[0].section_id, 'special');
  console.log('Sections, products, gifts, banners and notice rules verified in PostgreSQL');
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
  await enter('owner','users');
  const chargeButton=()=>[...document.querySelectorAll('td button')].find(b=>b.textContent==='شحن كوينز' && b.closest('tr').textContent.includes('member'));
  await wait(chargeButton);
  chargeButton().click();
  $('#editor input[name=amount]').value='700';
  $('#editor input[name=reason]').value='manual recharge';
  globalThis.confirm=msg=>msg.includes('700')&&msg.includes('member');
  await save('تم شحن 700 كوينز لحساب member · ID '+$('#editor h2').textContent.split('ID ')[1]+' · الرصيد الجديد 823');
  const wallet=await http(base+'/v1/wallet',{headers:{authorization:'Bearer member'}});
  assert.equal((await wallet.json()).balance,823);
  console.log('Owner credit from user row verified');
  for (const grant of [true, false]) {
    await enter('owner','users');
    const action=()=>[...document.querySelectorAll('td button')].find(b=>
      b.textContent===(grant?'منح VIP':'إلغاء VIP') && b.closest('tr').textContent.includes('member'));
    await wait(action);
    action().click();
    if (grant) {
      $('#editor select[name=vipLevel]').value='12';
      $('#editor input[name=durationDays]').value='7';
    }
    $('#editor input[name=reason]').value='VIP test';
    globalThis.confirm=msg=>msg.includes('member');
    await $('#editor').onsubmit({preventDefault(){}});
    assert(!$('dialog').open, $('#editor output').textContent);
    await wait(()=>$('#notice').textContent.includes('VIP') || $('#notice').textContent.includes('إلغاء عضوية'));
    const result=await pool.query("SELECT level FROM user_vip WHERE uid='member' AND expires_at>now()");
    assert.equal(result.rows[0]?.level,grant?12:undefined);
    $('#logout').click();
  }
  console.log('Owner VIP grant and revoke in users verified');
} finally {
  $('#logout').click();
  await app.close();
  await pool.end();
}
