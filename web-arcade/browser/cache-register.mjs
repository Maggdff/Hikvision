if (isSecureContext && 'serviceWorker' in navigator) {
  const worker = new URL('./asset-cache.js', import.meta.url);
  navigator.serviceWorker.register(worker, {
    scope: new URL('./', worker).pathname,
    updateViaCache: 'none',
  }).then(() => navigator.serviceWorker.ready).then(registration => {
    function cacheLoadedAssets() {
      const urls = performance.getEntriesByType('resource').map(entry => entry.name);
      registration.active?.postMessage({ type: 'cache-loaded-assets', urls });
    }
    cacheLoadedAssets();
    if (document.readyState !== 'complete') window.addEventListener('load', cacheLoadedAssets, { once: true });
  }).catch(() => {
    // The game can continue using normal HTTP caching if the WebView disallows workers.
  });
}
