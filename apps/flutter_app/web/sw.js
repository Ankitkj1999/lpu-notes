const SHELL_CACHE = 'lpu-notes-shell-v1';
const STATIC_EXTENSIONS = /\.(js|mjs|wasm|css|png|svg|ico|woff2|ttf|otf|json)$/i;

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(SHELL_CACHE).then((cache) =>
      cache.addAll(['/', '/manifest.json', '/lpu_cache_bridge.js']).catch(() => {})
    )
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys().then((keys) =>
      Promise.all(
        keys.filter((k) => k !== SHELL_CACHE).map((k) => caches.delete(k))
      )
    ).then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;

  const url = new URL(req.url);
  // Never cache authenticated PDF streams or Firebase/API mutating calls in SW HTTP cache
  if (
    url.origin !== self.location.origin ||
    url.pathname.includes('/v1/materials/') ||
    url.pathname.startsWith('/__/')
  ) {
    return;
  }

  // Network-first for HTML navigation & flutter_bootstrap.js so new releases apply quickly
  if (req.mode === 'navigate' || url.pathname === '/flutter_bootstrap.js') {
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(SHELL_CACHE).then((c) => c.put(req, copy));
          }
          return res;
        })
        .catch(() => caches.match(req).then((r) => r || caches.match('/')))
    );
    return;
  }

  // Cache-first for static assets, CanvasKit/Skwasm WASM binaries, fonts, and bundled assets
  if (STATIC_EXTENSIONS.test(url.pathname)) {
    event.respondWith(
      caches.match(req).then((cached) => {
        if (cached) return cached;
        return fetch(req).then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(SHELL_CACHE).then((c) => c.put(req, copy));
          }
          return res;
        });
      })
    );
  }
});
