// Opens the app at once from the phone, then checks for a newer version in the background.
// Keeps only the app's own files. Customer data is never stored; a receipt sent from the
// Share menu waits here only until the app opens it.
const CACHE = 'methmi-passbook-3', LIBS = 'methmi-lib-1', SHARE = 'mmpb-share';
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
async function receive(req) {
  try {
    const d = await req.formData(), f = d.getAll('file').find(x => x && x.size);
    const text = ['title', 'text', 'url'].map(k => d.get(k)).filter(x => typeof x === 'string' && x).join('\n');
    if (f || text) await (await caches.open(SHARE)).put('shared-receipt', new Response(f || text, { headers: { 'content-type': f ? f.type || 'application/octet-stream' : 'text/plain', 'x-name': encodeURIComponent(f?.name || ''), 'x-at': String(Date.now()) } }));
  } catch { /* the page then asks for the file */ }
  return Response.redirect(base + '#/receipt', 303);
}
// The receipt reader is big, so it is kept after the first use.
async function libFile(req) {
  const c = await caches.open(LIBS), hit = await c.match(req.url);
  if (hit) return hit;
  const r = await fetch(req);
  if (r.ok && !r.redirected && !/text\/html/.test(r.headers.get('content-type') || '')) await c.put(req.url, r.clone());
  return r;
}
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url); u.search = ''; u.hash = '';
  if (e.request.method === 'POST' && u.href === base + 'share-receipt') return e.respondWith(receive(e.request));
  if (e.request.method !== 'GET') return;
  if (u.href.startsWith(base + 'lib/')) return e.respondWith(libFile(e.request));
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
