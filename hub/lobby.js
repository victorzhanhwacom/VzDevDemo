/* 大廳：讀取 VZ_DEMOS，畫出貨架，並把滑過／聚焦的 Demo 顯示在舞台上 */
(() => {
  const demos = window.VZ_DEMOS || [];
  if (!demos.length) return;

  const FILTER_FROM = 6;   // 幾個 Demo 以上才顯示標籤篩選
  const HOVER_DELAY = 140; // 毫秒；避免滑鼠掃過時大圖連續切換
  const $ = id => document.getElementById(id);
  const el = (tag, props, ...kids) => {
    const n = Object.assign(document.createElement(tag), props);
    n.append(...kids);
    return n;
  };
  // settings.json 的 openDemo：same 目前頁面、tab 新分頁、window 新視窗。後兩者不顯示播放頁的 header
  const mode = window.VZ_OPEN || "same";
  const url = d => "play.html?demo=" + encodeURIComponent(d.id) + (mode === "same" ? "" : "&header=0");
  function setOpen(a) {
    if (mode === "same") return;
    a.target = "_blank";
    if (mode === "window") a.onclick = e => {
      if (e.ctrlKey || e.shiftKey || e.metaKey) return;
      // 被瀏覽器擋下時不攔截，改由 target 開新分頁
      if (window.open(a.href, "_blank", `popup,width=${screen.availWidth},height=${screen.availHeight}`)) e.preventDefault();
    };
  }

  const layers = $("stage").children;
  const cards = new Map();
  let current, front = 0, timer;

  function select(d) {
    clearTimeout(timer);
    if (d === current) return;
    cards.get(current)?.classList.remove("on");
    cards.get(d).classList.add("on");
    current = d;

    $("title").textContent = d.title;
    $("summary").textContent = d.summary || "";
    $("open").href = url(d);
    $("facts").replaceChildren(...[["首次下載", d.size], ["圖形 API", d.graphics], ["更新", d.updated]]
      .filter(f => f[1])
      .map(([k, v]) => el("div", {}, el("dt", { textContent: k }), el("dd", { textContent: v }))));

    // 圖片解碼完才淡入；期間若又換了 Demo 就放棄這次
    const show = ok => {
      if (current !== d) return;
      layers[front].classList.remove("on");
      if (ok) { front = 1 - front; layers[front].src = d.cover; layers[front].classList.add("on"); }
    };
    if (!d.cover) return show(false);
    const img = new Image();
    img.src = d.cover;
    img.decode().then(() => show(true), () => show(false));
  }

  function card(d) {
    const blank = () => el("span", { className: "pic none", textContent: d.title.slice(0, 2) });
    const src = d.thumb || d.cover;
    let pic = blank();
    if (src) {
      const img = el("img", { alt: "", loading: "lazy", decoding: "async", src });
      pic = el("span", { className: "pic" }, img);
      img.onerror = () => pic.replaceWith(blank());
    }
    const a = el("a", { className: "card", href: url(d) }, pic,
      el("b", { textContent: d.title }),
      el("small", { textContent: (d.tags || []).join("、") }));
    setOpen(a);
    a.onpointerenter = e => { if (e.pointerType === "mouse") timer = setTimeout(select, HOVER_DELAY, d); };
    a.onpointerleave = () => clearTimeout(timer);
    a.onfocus = () => select(d);
    cards.set(d, a);
    return el("li", {}, a);
  }

  setOpen($("open"));
  const items = demos.map(card);
  $("shelf").append(...items);
  $("count").textContent = demos.length;
  $("list").hidden = $("act").hidden = false;
  select(demos[0]);

  // 左右方向鍵在縮圖間移動
  $("shelf").onkeydown = e => {
    const step = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
    if (!step) return;
    const seen = [...cards.values()].filter(a => !a.parentNode.hidden);
    const next = seen[seen.indexOf(document.activeElement) + step];
    if (next) { e.preventDefault(); next.focus(); }
  };

  const tags = [...new Set(demos.flatMap(d => d.tags || []))];
  if (demos.length >= FILTER_FROM && tags.length > 1) {
    const btns = ["全部", ...tags].map((t, i) => el("button", {
      type: "button", textContent: t, ariaPressed: String(!i),
      onclick() {
        btns.forEach(b => b.ariaPressed = String(b === this));
        let n = 0;
        demos.forEach((d, k) => { if (!(items[k].hidden = i > 0 && !(d.tags || []).includes(t))) n++; });
        $("count").textContent = n;
      }
    }));
    $("tags").append(...btns);
  }
})();
