/* 只在自己的電腦上作用，GitHub Pages 上不做任何事。
   從硬碟開啟（file://）時，若預覽服務正在執行就自動轉過去，因為瀏覽器不允許從硬碟執行 Unity WebGL。 */
(() => {
  const fromDisk = location.protocol === "file:";
  if (!fromDisk && location.hostname !== "localhost") return;

  const top = document.querySelector(".top");
  if (top) {
    const help = document.createElement("a");
    help.href = "docs/guide.html";
    help.textContent = "使用說明";
    help.style.cssText = "font-size:.95rem;color:var(--soft)";
    top.append(help);
  }
  if (!fromDisk || !window.VZ_PREVIEW) return;

  const page = location.pathname.split("/").pop() || "index.html";
  let tip;
  function probe() {
    const img = new Image(); // 用圖片測試服務是否存在，不受跨來源限制
    img.onload = () => location.replace(window.VZ_PREVIEW + page + location.search);
    img.onerror = () => {
      if (!tip && top) {
        tip = document.createElement("p");
        tip.textContent = "目前只能瀏覽大廳。雙擊 Auto Inbox On.bat 或 Preview.bat 後，這裡會自動切換成可操作的預覽。";
        tip.style.cssText = "padding:.7rem 1.1rem;border-radius:.5rem;background:#17210a;color:#e4efd2;font-size:.95rem;align-self:flex-start";
        top.after(tip);
      }
      setTimeout(probe, 3000);
    };
    img.src = window.VZ_PREVIEW + "hub/favicon.svg?" + Date.now();
  }
  probe();
})();
