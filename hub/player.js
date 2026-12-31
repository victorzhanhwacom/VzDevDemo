/* 播放頁：用 iframe 載入 demos/<id>/index.html，不修改 Unity 輸出的任何檔案 */
(() => {
  const query = new URLSearchParams(location.search);
  const id = query.get("demo");
  const demo = (window.VZ_DEMOS || []).find(d => d.id === id);

  function fail(title, text) {
    const box = document.createElement("div");
    box.className = "msg";
    box.innerHTML = '<h2></h2><p></p><a class="go" href="./">返回大廳</a>';
    box.children[0].textContent = title;
    box.children[1].textContent = text;
    document.querySelector("iframe")?.remove();
    document.body.append(box);
  }

  document.querySelector("header").hidden = query.get("header") === "0"; // 從新分頁或新視窗開啟時不顯示
  if (!demo) return fail("找不到這個 Demo", "連結可能已經更改，請從大廳重新選擇。");
  document.title = demo.title + " | VzDevDemo";
  document.getElementById("name").textContent = demo.title;
  if (location.protocol === "file:")
    return fail("需要透過網站開啟", "瀏覽器不允許直接從硬碟執行 Unity WebGL。請雙擊 install.bat 或 preview.bat，這個頁面會自動接著開啟。");

  /* 靜態 API：攔截 iframe 內的 fetch / XMLHttpRequest，路徑符合 mockApi 就直接回傳 JSON，其餘照常連線。
     在 iframe load 時安裝，此時 Unity 引擎還沒啟動，一定早於 C# 的第一個請求。 */
  function installMock(win, table) {
    const hit = u => {
      const path = new URL(u, win.location.href).pathname;
      return Object.hasOwn(table, path) ? JSON.stringify(table[path]) : null;
    };
    const realFetch = win.fetch;
    win.fetch = function (input, init) {
      const body = hit(input instanceof win.Request ? input.url : input);
      return body === null
        ? realFetch.call(win, input, init)
        : Promise.resolve(new win.Response(body, { headers: { "Content-Type": "application/json" } }));
    };
    const open = win.XMLHttpRequest.prototype.open;
    win.XMLHttpRequest.prototype.open = function (method, u, ...rest) {
      const body = hit(u);
      return body === null
        ? open.call(this, method, u, ...rest)
        : open.call(this, "GET", "data:application/json," + encodeURIComponent(body), ...rest);
    };
  }

  /* 有些瀏覽器不允許註冊 ServiceWorker，Unity loader 會把它當成啟動錯誤，場景已經在跑，載入條卻不會消失。
     進度停在 100% 超過 4 秒就替它隱藏。只適用 Unity 預設範本，其他範本不受影響。 */
  function clearStuckBar(doc) {
    const bar = doc.getElementById("unity-loading-bar"), full = doc.getElementById("unity-progress-bar-full");
    if (!bar || !full) return;
    let seconds = 0;
    const timer = setInterval(() => {
      if (bar.style.display === "none") return clearInterval(timer);
      seconds = full.style.width === "100%" ? seconds + 1 : 0;
      if (seconds > 4) { bar.style.display = "none"; clearInterval(timer); }
    }, 1000);
  }

  /* Unity PWA 範本的 ServiceWorker 會一直回傳舊 build。載入前先移除它與它的快取，只處理 demos/ 底下的內容。
     UnityCache 是 Unity loader 自己的快取，會向伺服器確認新舊，保留可省下重複下載。 */
  async function dropOldBuilds() {
    const base = new URL("demos/", location.href).href;
    if (navigator.serviceWorker)
      for (const r of await navigator.serviceWorker.getRegistrations()) if (r.scope.startsWith(base)) await r.unregister();
    if (!window.caches) return;
    for (const name of await caches.keys()) {
      if (name.startsWith("UnityCache")) continue;
      const cache = await caches.open(name);
      for (const r of await cache.keys()) if (r.url.startsWith(base)) await cache.delete(r);
    }
  }

  const frame = document.createElement("iframe");
  frame.title = demo.title;
  frame.allow = "fullscreen; autoplay; gamepad; clipboard-read; clipboard-write; xr-spatial-tracking";
  const page = "demos/" + encodeURIComponent(demo.id) + "/index.html";

  dropOldBuilds().catch(() => {}).then(() => fetch(page, { method: "HEAD" })).then(r => {
    if (!r.ok) return fail("Demo 檔案不存在", "找不到 " + page + "，請確認 projects 與 demos 裡的資料夾名稱完全相同（含大小寫）。");
    frame.onload = () => {
      if (demo.mockApi) installMock(frame.contentWindow, demo.mockApi);
      frame.contentWindow.focus(); // 讓鍵盤操作直接進入 Unity
      clearStuckBar(frame.contentDocument);
    };
    frame.src = page;
    document.body.append(frame);
    const full = document.getElementById("full");
    if (document.fullscreenEnabled) {
      full.hidden = false;
      full.onclick = () => frame.requestFullscreen().then(() => frame.contentWindow.focus());
    }
  }).catch(() => fail("無法連線", "請檢查網路後重新整理頁面。"));
})();
