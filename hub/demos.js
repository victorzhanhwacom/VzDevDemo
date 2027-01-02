// 自動產生，請勿修改。要改標題、說明、標籤或順序，請編輯 projects/<名稱>/info.json
window.VZ_PREVIEW = "http://localhost:8123/VzDevDemo/"; // 雙擊 index.html 時會轉到這裡，埠號在 settings.json
window.VZ_OPEN = "tab"; // 開啟 Demo 的方式，在 settings.json 的 openDemo
window.VZ_MOTION = { zoom: 9, seconds: 10, direction: "random" }; // 大廳背景推鏡，在 settings.json 的 background
window.VZ_DEMOS = [
Object.assign({ id: "DcimModelLibrary", size: "0.8 MB", cover: "projects/DcimModelLibrary/cover.webp", thumb: "projects/DcimModelLibrary/thumb.webp" }, {
  "title": "DCIM 模型庫",
  "summary": "機櫃、上架設備與機房設施的 3D 模型目錄。用型號或廠牌搜尋，直接在瀏覽器裡旋轉、開門、量尺寸。",
  "tags": ["DCIM", "3D 模型"],
  "graphics": "WebGL 2",
  "order": 4,
  "updated": "2027-01-02",
  "mockApi": {}
}),
Object.assign({ id: "ModelCompare", size: "138 MB", cover: "projects/ModelCompare/cover.webp", thumb: "projects/ModelCompare/thumb.webp" }, {
  "title": "ModelCompare",
  "summary": "將Revit模型與Blender模型進行比較，並提供差異分析與視覺化呈現。",
  "tags": ["Model", "Revit"],
  "graphics": "WebGPU / WebGL 2",
  "order": 3,
  "updated": "2026-12-31",
  "mockApi": {}
}),
Object.assign({ id: "DCIM_TransGloble", size: "42 MB", cover: "projects/DCIM_TransGloble/cover.webp", thumb: "projects/DCIM_TransGloble/thumb.webp" }, {
  "title": "全球人壽DCIM",
  "summary": "資料中心機房 3D 監控場景。俯瞰整層機櫃、管線與隔間，並從側欄切換電力、溫濕度、空調、消防、監視器與門禁。",
  "tags": ["DCIM", "數位孿生"],
  "graphics": "WebGPU / WebGL 2",
  "order": 1,
  "updated": "2026-12-28",
  "mockApi": {
    "/api/Sys/frontend-config": {}
  }
})
];
