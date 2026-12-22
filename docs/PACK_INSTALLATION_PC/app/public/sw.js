/* Cache static assets only. Authenticated API data and HTML must never be
   replayed across sessions or stores from a shared browser cache. */
const VERSION = 'tsenako-v2';
self.addEventListener('install', event => { event.waitUntil(self.skipWaiting()); });
self.addEventListener('activate', event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k.startsWith('tsenako-') && k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', event => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== location.origin) return;
  if (url.pathname.startsWith('/api/')) {
    event.respondWith(fetch(req));
    return;
  }
  if (url.pathname.startsWith('/_next/static/') || url.pathname.startsWith('/icon-')) {
    event.respondWith(caches.open(VERSION).then(async cache => {
      const hit = await cache.match(req);
      if (hit) return hit;
      const res = await fetch(req);
      if (res.ok) await cache.put(req, res.clone());
      return res;
    }));
    return;
  }
  if (req.mode === 'navigate') {
    event.respondWith(fetch(req).catch(() => new Response('<!doctype html><html lang="fr"><meta charset="utf-8"><title>Hors connexion</title><body><h1>Connexion indisponible</h1><p>Reconnecte-toi pour ouvrir Tsenako. Les scans déjà enregistrés sur cet appareil restent en attente.</p></body></html>', { status: 503, headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } })));
  }
});
