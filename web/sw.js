// Спершу мережа, щоб оновлення приходили одразу; без інтернету - збережена копія.
const CACHE = 'doba';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (e) => e.waitUntil(self.clients.claim()));
self.addEventListener('fetch', (e) => {
  const r = e.request;
  if (r.method !== 'GET' || !r.url.startsWith('http')) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    try {
      const fresh = await fetch(r);
      if (fresh.ok) e.waitUntil(cache.put(r, fresh.clone()));
      return fresh;
    } catch (err) {
      const saved = await cache.match(r, { ignoreSearch: true });
      if (saved) return saved;
      throw err;
    }
  })());
});
