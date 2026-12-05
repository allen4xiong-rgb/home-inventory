const prefix = 'xiaojia-offline-';
const cacheName = prefix + '18';
const covers = ['107357801', '104055892', '105976910', '101830692', '107758260', '105954861', '106662107'];
const core = [
  './index.html', './app.webmanifest', './recipe-nutrition.js',
  './icons/pantry-180.png', './icons/pantry-192.png', './icons/pantry-512.png', './icons/hungry-bun.png', './icons/brand-header.png',
  ...covers.map(id => './featured/' + id + '.jpg')
];

self.addEventListener('install', event => {
  event.waitUntil(caches.open(cacheName).then(cache => cache.addAll(core)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', event => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(names.filter(name => name.startsWith(prefix) && name !== cacheName).map(name => caches.delete(name)));
    await self.clients.claim();
  })());
});

function isRecipeImage(url) {
  return url.protocol === 'https:' && [
    'i2.chuimg.com', 'tokyo-kitchen.icook.network', 'cp1.douguo.com', 'n.sinaimg.cn'
  ].includes(url.hostname);
}

async function cachePhoto(request) {
  const cache = await caches.open(cacheName);
  const saved = await cache.match(request);
  if (saved) return saved;
  const response = await fetch(request);
  if (response.ok || response.type === 'opaque') await cache.put(request, response.clone());
  return response;
}

async function restoreCoreCache() {
  const cache = await caches.open(cacheName);
  const missing = (await Promise.all(core.map(async asset => await cache.match(asset) ? null : asset))).filter(Boolean);
  if (missing.length) await cache.addAll(missing);
}

self.addEventListener('message', event => {
  if (event.data?.type !== 'CACHE_PHOTOS' || !Array.isArray(event.data.urls)) return;
  const photoRequests = event.data.urls.slice(0, 40).map(address => {
    const url = new URL(address, self.registration.scope);
    if (!isRecipeImage(url)) return undefined;
    return cachePhoto(new Request(url, { mode: 'no-cors', credentials: 'omit', referrerPolicy: 'no-referrer' }));
  });
  event.waitUntil(Promise.allSettled([restoreCoreCache(), ...photoRequests]));
});

self.addEventListener('fetch', event => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);

  if (url.origin === self.location.origin) {
    const home = new URL(self.registration.scope);
    if (url.pathname === home.pathname || url.pathname === new URL('index.html', home).pathname) {
      event.respondWith((async () => {
        const cache = await caches.open(cacheName);
        try {
          const response = await fetch(request, { signal: AbortSignal.timeout(2500) });
          if (!response.ok) throw Error('Page unavailable');
          await cache.put('./index.html', response.clone());
          return response;
        } catch {
          return await cache.match('./index.html') || Response.error();
        }
      })());
    } else if (core.some(asset => new URL(asset, self.registration.scope).pathname === url.pathname)) {
      event.respondWith(caches.open(cacheName).then(cache => cache.match(request)).then(saved => saved || fetch(request)));
    }
  } else if (request.destination === 'image' && isRecipeImage(url)) {
    event.respondWith(cachePhoto(request));
  }
});
