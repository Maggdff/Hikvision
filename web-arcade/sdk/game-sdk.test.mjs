import { test } from 'node:test';
import assert from 'node:assert/strict';
import {
  ArcadeOrigin,
  decodeArcadeBrowserEvent,
  encodeArcadeEvent,
  parseArcadeCatalog,
  postArcadeEventToParent,
} from './game-sdk.mts';

const game = { slug: 'golden-dragon', title: 'التنين الذهبي', version: 'V08.1' };
const trusted = 'https://games.voiceup.example';
const gameOrigin = ArcadeOrigin.parse(trusted);

test('catalog preserves metadata order; metadata cannot inject a URL', () => {
  const second = { slug: 'lucky-fruit', title: 'الفواكه المحظوظة', version: 'V9' };
  const catalog = parseArcadeCatalog({
    sdkVersion: 1,
    games: [{ ...game, url: 'https://unapproved.invalid' }, second],
  });
  assert.deepEqual(catalog, { sdkVersion: 1, games: [game, second] });
  assert.ok(Object.isFrozen(catalog.games));
  assert.ok(Object.isFrozen(catalog.games[0]));
  assert.deepEqual(parseArcadeCatalog({ sdkVersion: 1, games: [] }).games, []);
});

test('catalog rejects duplicate, malformed and unsupported metadata', () => {
  for (const input of [
    null,
    { sdkVersion: 2, games: [] },
    { sdkVersion: '1', games: [] },
    { sdkVersion: 1, games: {} },
    { sdkVersion: 1, games: [game, game] },
    { sdkVersion: 1, games: [{ ...game, slug: '../../golden-dragon' }] },
    { sdkVersion: 1, games: [{ ...game, slug: 'golden-dragon\n' }] },
    { sdkVersion: 1, games: [{ ...game, title: ' ' }] },
    { sdkVersion: 1, games: [{ ...game, version: '/V08.1' }] },
  ]) assert.throws(() => parseArcadeCatalog(input), TypeError);
});

test('game URL must remain on one explicitly configured HTTPS origin', () => {
  assert.equal(gameOrigin.value, trusted);
  assert.equal(gameOrigin.allows(`${trusted}:443/play`), true);
  assert.equal(gameOrigin.allows(`${trusted}/play?lang=ar`), true);
  for (const url of [
    'http://games.voiceup.example/play',
    'https://games.voiceup.example:444/play',
    'https://games.voiceup.example.evil.invalid/play',
    'https://other.voiceup.example/play',
    'https://user@games.voiceup.example/play',
    'https://@games.voiceup.example/play',
    'https://games.voiceup.example./play',
    'file:///play/index.html',
    '//games.voiceup.example/play',
  ]) assert.equal(gameOrigin.allows(url), false, url);
  const custom = ArcadeOrigin.parse(`${trusted}:8443/`);
  assert.equal(custom.allows(`${trusted}:8443/play`), true);
  assert.equal(custom.allows(`${trusted}/play`), false);
  for (const url of [`${trusted}/foo/..`, `${trusted}?`, `${trusted}#`, `${trusted}:0`, `${trusted}:65536`]) {
    assert.throws(() => ArcadeOrigin.parse(url), TypeError);
  }
});

test('browser bridge permits only validated UI events from the pinned window', () => {
  const source = {};
  const event = { source, origin: trusted, data: encodeArcadeEvent('ready'), isTrusted: true };
  const parse = (input) => decodeArcadeBrowserEvent(input, gameOrigin, source);
  assert.equal(parse(event), 'ready');
  assert.equal(parse({ ...event, data: encodeArcadeEvent('close') }), 'close');
  assert.equal(parse({ ...event, source: {} }), null);
  assert.equal(parse({ ...event, origin: `${trusted}.evil.invalid` }), null);
  assert.equal(parse({ ...event, isTrusted: false }), null);
  for (const data of [
    {},
    '{',
    '[]',
    '{"sdkVersion":2,"type":"ready"}',
    '{"sdkVersion":1,"type":"setWinner"}',
    '{"sdkVersion":1,"type":"close","payload":{}}',
    ' '.repeat(256) + event.data,
  ]) assert.equal(parse({ ...event, data }), null);
});

test('game sends only an allowlisted UI event to the exact parent target origin', () => {
  const messages = [];
  const child = { parent: { postMessage: (...args) => messages.push(args) } };
  assert.equal(postArcadeEventToParent('ready', gameOrigin, child), true);
  assert.deepEqual(messages, [[encodeArcadeEvent('ready'), trusted]]);
  const top = {};
  top.parent = top;
  assert.equal(postArcadeEventToParent('close', gameOrigin, top), false);
  assert.throws(() => encodeArcadeEvent('setWinner'), TypeError);
});
