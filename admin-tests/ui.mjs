import { JSDOM } from 'jsdom';
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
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
const $ = (s) => document.querySelector(s);
window.HTMLDialogElement.prototype.close = function () {
  this.open = false;
};
window.HTMLDialogElement.prototype.showModal = function () {
  this.open = true;
};
const { extra } = await import('../backend/public/admin/tools.js');
const calls = [];
let session = false;
globalThis.fetch = async (url, opts = {}) => {
  calls.push([url, opts.method, opts.body]);
  if (url === '/api/config') return Response.json({ key: 'test', googleClientId: 'test-client' });
  if (url.startsWith('https://identitytoolkit.')) {
    assert(url.includes('accounts:signInWithIdp?'));
    const request = JSON.parse(opts.body);
    assert.equal(request.autoCreate, false);
    assert.equal(request.requestUri, 'https://voiceup.example.test/admin/');
    const body = new URLSearchParams(request.postBody);
    assert.equal(body.get('providerId'), 'google.com');
    assert.equal(body.get('id_token'), 'test-google');
    return Response.json({ idToken: 'local' });
  }
  assert.equal(opts.headers.Authorization, 'Bearer local');
  if (url === '/v1/admin/session')
    return session
      ? Response.json({
          role: 'owner',
          sections: ['gifts', 'reports', 'vip', 'events', 'settings', ...Object.keys(extra)],
        })
      : new Response(null, { status: 403 });
  if (opts.method === 'PUT') return new Response(null, { status: 204 });
  if (url === '/v1/admin/catalog')
    return Response.json({
      gifts: [
        {
          id: 'rose',
          nameAr: '<img onerror=x>',
          nameEn: 'Rose',
          active: true,
          priceCoins: 3,
          tier: 'large',
          sortOrder: 1,
        },
      ],
    });
  if (url === '/v1/admin/room-reports') return Response.json({ reports: [] });
  if (url === '/v1/vip')
    return Response.json({
      levels: [{ level: 1, perks: [] }],
      perkCatalog: [{ key: 'test', title: 'Test' }],
    });
  if (url === '/v1/events') return Response.json({ events: [] });
  if (url === '/v1/admin/settings') return Response.json({ settings: { friend_limit: 1 } });
  if (url.startsWith('/v1/admin/console/users?'))
    return Response.json({ rows: [{ uid: 'member', public_id: 123456, display_name: 'User' }] });
  if (url.startsWith('/v1/admin/console/'))
    return Response.json({ rows: [{ id: '1', status: 'pending', kind: 'uno', gift_id: 'rose', sends: 1 }] });
  throw Error(url);
};
await import('../backend/public/admin/panel.js');
const tick = () => new Promise((resolve) => setTimeout(resolve, 10));
await tick();
assert(!document.querySelector('#login input'));
const enter = () => googleLogin({ credential: 'test-google' });
await enter();
assert($('#panel').hidden);
session = true;
await enter();
await tick();
assert(!$('#panel').hidden);
for (const key of [...Object.keys(extra), 'vip', 'settings', 'reports', 'events', 'gifts']) {
  const b = $('[data-key="' + key + '"]');
  assert(!b.hidden);
  b.click();
  await tick();
  assert.equal($('#notice').textContent, '', key);
  assert($('#content').children.length, key);
  if (key === 'users') {
    const choices = [...document.querySelectorAll('tbody button')];
    assert(choices.some(b=>b.textContent==='شحن كوينز'));
    choices.find(b=>b.textContent==='منح رقم مميز').click();
    const input = $('dialog input[name=publicId]');
    input.value = '٧٧٧٧٧٧';
    input.oninput();
    assert.equal(input.value, '777777');
    await $('#editor').onsubmit({ preventDefault() {} });
    const saved = calls.find(([url, method]) => url === '/v1/admin/console/users/member' && method === 'PUT');
    assert.deepEqual(JSON.parse(saved[2]), { action: 'assignPublicId', current: 123456, publicId: 777777 });
    await tick();
  }
  if (key === 'vip') {
    $('article button.secondary').click();
    assert($('dialog').open);
    $('dialog').close();
  }
}
assert(!$('article img'));
$('article button').click();
assert($('dialog').open);
await $('#editor').onsubmit({ preventDefault() {} });
assert(
  calls.some(
    ([url, m, b]) => url === '/v1/admin/gifts/rose' && m === 'PUT' && JSON.parse(b).priceCoins === 3,
  ),
);
$('#logout').click();
assert($('#panel').hidden);
assert(!$('#content').children.length);
console.log('UI passed: rejected access, navigation, safe text, VIP editor, gift save, logout');
