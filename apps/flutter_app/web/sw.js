const SHELL_CACHE = 'lpu-notes-shell-v4';
const NETWORK_FIRST_PATHS = new Set([
  '/',
  '/index.html',
  '/main.dart.js',
  '/flutter.js',
  '/flutter_bootstrap.js',
  '/assets/FontManifest.json',
]);
const IMMUTABLE_ASSETS = /\.(wasm|png|svg|ico|woff2)$/i;

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(SHELL_CACHE).then((cache) =>
      cache.addAll(['/manifest.json', '/lpu_cache_bridge.js']).catch(() => {})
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
  if (
    url.origin !== self.location.origin ||
    url.pathname.includes('/v1/materials/') ||
    url.pathname.startsWith('/__/')
  ) {
    return;
  }

  // Always network-first for HTML navigation, unhashed JS entrypoints, & icon font subsets
  if (
    req.mode === 'navigate' ||
    NETWORK_FIRST_PATHS.has(url.pathname) ||
    url.pathname.endsWith('.js') ||
    url.pathname.endsWith('.otf') ||
    url.pathname.endsWith('.ttf')
  ) {
    event.respondWith(
      fetch(req, { cache: 'no-cache' })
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

  // Cache-first for heavy WASM binaries, fonts, and static image icons
  if (IMMUTABLE_ASSETS.test(url.pathname)) {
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
