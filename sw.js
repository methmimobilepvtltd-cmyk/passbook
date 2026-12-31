// Opens the app at once from the phone, then checks for a newer version in the background.
// Keeps only the app's own files. Customer data is never stored.
const CACHE = 'methmi-passbook-2';
const FILES = ['./', 'config.js', 'jsqr.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png'];
const base = self.registration.scope;
const urls = FILES.map(f => new URL(f, base).href);
// A shop Wi-Fi login page must never be saved in place of the app.
const good = async (key, r) => {
  if (!r.ok || r.redirected) return false;
  const mark = key === urls[0] ? 'PASSBOOK_CONFIG' : key === urls[1] ? 'SUPABASE_URL' : key === urls[2] ? 'jsQR' : null;
  return !mark || (await r.clone().text()).includes(mark);
};
self.addEventListener('install', e => e.waitUntil((async () => {
  const c = await caches.open(CACHE);
  await Promise.all(urls.map(async u => { const r = await fetch(u, { cache: 'no-cache' }); if (!(await good(u, r))) throw new Error(u); await c.put(u, r); }));
  await self.skipWaiting();
})()));
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('methmi-passbook-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
async function refresh(key, old) {
  const r = await fetch(key, { cache: 'no-cache' });
  if (!(await good(key, r))) return r;
  const c = await caches.open(CACHE);
  if (old && (key === urls[0] || key === urls[1])) {
    const [a, b] = await Promise.all([old.text(), r.clone().text()]);
    if (a === b) return r;
    await c.put(key, r.clone());
    for (const w of await self.clients.matchAll({ type: 'window' })) w.postMessage('new-version');
    return r;
  }
  await c.put(key, r.clone());
  return r;
}
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET') return;
  const u = new URL(e.request.url); u.search = ''; u.hash = '';
  let key = u.href;
  if (key === base + 'index.html') key = base;
  if (!urls.includes(key)) return; // everything else goes straight to the internet
  e.respondWith((async () => {
    const hit = await (await caches.open(CACHE)).match(key);
    if (!hit) return refresh(key);
    e.waitUntil(refresh(key, hit.clone()).catch(() => {}));
    return hit;
  })());
});
