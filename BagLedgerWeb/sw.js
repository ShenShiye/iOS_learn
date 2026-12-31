const CACHE = "bag-ledger-v3";
const FILES = [
  "./",
  "index.html",
  "style.css",
  "state.js",
  "ledger.js",
  "storage.js",
  "reports.js",
  "views.js",
  "forms.js",
  "app.js",
  "manifest.json",
  "icons/icon.png",
];
self.addEventListener("install", (event) =>
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) =>
        cache.addAll(FILES.map((path) => new Request(path, { cache: "reload" }))),
      ),
  ),
);
self.addEventListener("activate", (event) =>
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((k) => k.startsWith("bag-ledger-") && k !== CACHE)
            .map((k) => caches.delete(k)),
        ),
      ),
  ),
);
self.addEventListener("fetch", (event) => {
  if (
    event.request.method !== "GET" ||
    new URL(event.request.url).origin !== location.origin
  )
    return;
  event.respondWith(
    caches
      .open(CACHE)
      .then((cache) => cache.match(event.request))
      .then((hit) => hit || fetch(event.request)),
  );
});
