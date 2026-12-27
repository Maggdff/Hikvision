/* The build fills in an exact asset allowlist and version for this game. */
const config = self.ARCADE_CACHE;
const scope = new URL(self.registration.scope);
const prefix = 'voiceup-assets:' + scope.pathname + ':';
const current = prefix + config.revision;
const assets = new Set(config.files.map(file => new URL(file, scope).href));

self.addEventListener('install', event => event.waitUntil(self.skipWaiting()));
self.addEventListener('activate', event => event.waitUntil((async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith(prefix) && name !== current) await caches.delete(name);
  }
  await self.clients.claim();
})()));
self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET' || !assets.has(request.url) ||
      request.headers.has('range') || request.headers.has('authorization')) return;
  event.respondWith(assetResponse(request));
});

async function assetResponse(request) {
    const cache = await caches.open(current).catch(() => null);
    const saved = await cache?.match(request).catch(() => null);
    if (saved) return saved;
    const response = await fetch(request);
    if (cache && response.ok && response.type === 'basic' &&
        !/\b(?:no-store|private)\b/i.test(response.headers.get('cache-control') || '')) {
      await cache.put(request, response.clone()).catch(() => {});
    }
    return response;
}

self.addEventListener('message', event => {
  if (event.data?.type !== 'cache-loaded-assets' || !Array.isArray(event.data.urls)) return;
  const urls = [...new Set(event.data.urls)].filter(url => assets.has(url)).slice(0, 150);
  event.waitUntil(Promise.allSettled(urls.map(url =>
    assetResponse(new Request(url, { credentials: 'same-origin' })))));
});
