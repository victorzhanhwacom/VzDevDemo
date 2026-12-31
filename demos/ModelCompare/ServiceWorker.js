/* VzDevDemo：取代 Unity PWA 範本的 ServiceWorker。
   Unity 的版本會永遠優先回傳第一次下載的檔案，更新 build 後使用者仍看到舊版。
   這一版不攔截任何請求，只清掉舊版留下的快取。由 add-demos.ps1 複製到每個 Demo。 */
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", e => e.waitUntil((async () => {
  for (const name of await caches.keys()) {
    if (name.startsWith("UnityCache")) continue; // Unity loader 自己的快取會向伺服器確認新舊，保留可省下載
    const cache = await caches.open(name);
    for (const r of await cache.keys()) if (r.url.startsWith(self.registration.scope)) await cache.delete(r);
  }
  await self.clients.claim();
})()));
