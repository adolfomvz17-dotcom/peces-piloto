// PECES · service worker: guarda la app en el celular para que abra sin internet.
// Los datos NO pasan por aquí: la app los guarda en IndexedDB y los envía a Supabase cuando hay señal.
const VERSION = "peces-v2";
const APP = [
  "./", "./index.html", "./manifest.webmanifest",
  "./vendor/supabase.js",
  "./icons/icon-192.png", "./icons/icon-512.png", "./icons/maskable-512.png", "./icons/apple-touch-icon.png"
];
const FUENTES = "peces-fuentes";

self.addEventListener("install", ev => {
  ev.waitUntil(caches.open(VERSION).then(c => c.addAll(APP)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", ev => {
  ev.waitUntil(
    caches.keys()
      .then(ks => Promise.all(ks.filter(k => k !== VERSION && k !== FUENTES).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

// Primero la red (para recibir mejoras), pero si no responde en 4 s o no hay señal, usa la copia guardada.
async function redPrimero(req) {
  const cache = await caches.open(VERSION);
  try {
    const res = await Promise.race([
      fetch(req),
      new Promise((_, rej) => setTimeout(() => rej(new Error("lento")), 4000))
    ]);
    if (res && res.ok) cache.put(req.mode === "navigate" ? "./index.html" : req, res.clone());
    return res;
  } catch (e) {
    return (await cache.match(req.mode === "navigate" ? "./index.html" : req, { ignoreSearch: true }))
        || (await cache.match("./index.html"))
        || Response.error();
  }
}

// Copia guardada primero; se actualiza por detrás.
async function cachePrimero(req, nombre) {
  const cache = await caches.open(nombre);
  const hit = await cache.match(req);
  const red = fetch(req).then(res => { if (res && (res.ok || res.type === "opaque")) cache.put(req, res.clone()); return res; }).catch(() => null);
  return hit || (await red) || Response.error();
}

self.addEventListener("fetch", ev => {
  const req = ev.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.hostname.endsWith("supabase.co")) return;              // datos y sesión: los maneja la app
  if (url.hostname === "fonts.googleapis.com" || url.hostname === "fonts.gstatic.com") {
    ev.respondWith(cachePrimero(req, FUENTES)); return;
  }
  if (url.origin !== self.location.origin) return;
  if (req.mode === "navigate" || url.pathname.endsWith("/index.html") || url.pathname.endsWith("/")) {
    ev.respondWith(redPrimero(req)); return;
  }
  ev.respondWith(cachePrimero(req, VERSION));
});
