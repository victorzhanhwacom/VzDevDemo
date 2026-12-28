<div align="center">

<a href="https://victorzhanhwacom.github.io/VzDevDemo/"><img src="docs/images/lobby.webp" alt="VzDevDemo 大廳" width="100%"></a>

# VzDevDemo

**在瀏覽器裡直接開啟的 Unity WebGL Demo 大廳**<br>
把 build 丟進 Inbox，就會自動出現在大廳。

[**進入大廳**](https://victorzhanhwacom.github.io/VzDevDemo/)　｜　[HTML 版使用說明](https://victorzhanhwacom.github.io/VzDevDemo/docs/guide.html)

</div>

![流程：Unity Build、丟進 Inbox、自動處理、本機預覽、發佈上線](docs/images/flow.webp)

**目錄**：[第一次使用](#第一次使用)　[新增 Demo](#新增-demo)　[說明文字與標籤](#說明文字與標籤)　[封面與縮圖](#封面與縮圖)　[預覽與埠號](#預覽與埠號)　[發佈](#發佈)　[更新與移除](#更新與移除)　[沒有後端怎麼辦](#沒有後端怎麼辦)　[Unity Build 設定](#unity-build-設定)　[檔案與移植](#檔案與移植)　[疑難排解](#疑難排解)

## 第一次使用

雙擊 **`Auto Inbox On.bat`**，只需要做一次。之後登入 Windows 會自動啟動，在背景做三件事：

![偵測 Inbox、偵測 projects、提供本機預覽](docs/images/auto-start.webp)

工作列會有一個最小化的視窗，點開可以看進度，關掉就會停止。要永久停用，雙擊 `Auto Inbox Off.bat`。

使用 Windows 內建的 PowerShell 和 Edge（或 Chrome），不需要安裝其他東西。

## 新增 Demo

1. 把 Unity 輸出的 WebGL 資料夾整包丟進 **`Inbox/`**，一次多個或 zip 都可以。
2. 等 Windows 通知，每個約需 30 秒到 4 分鐘。
3. 需要時修改 `projects/<名稱>/info.json` 的說明文字與標籤。
4. 雙擊 **`index.html`** 檢查。
5. 雙擊 **`Publish.bat`** 發佈。

![自動偵測視窗顯示處理進度](docs/images/inbox-window.webp)

| 工具自動完成 | 判斷方式 |
|---|---|
| **名稱** | 使用資料夾名稱。`Build`、`WebGL` 這類通用名稱會改用 Unity 的 Product Name |
| **封面與縮圖** | 在背景試跑 Demo 並截圖 |
| **說明與標籤** | 先套用機房管理平台的預設內容，之後可以修改 |
| **大小與日期** | 依 `Build` 資料夾計算；日期為加入或更新當天 |
| **靜態 API** | 試跑時呼叫到自家後端的路徑，會先設定回傳 `{}` |
| **檢查** | 超過 100 MB、沒開 Decompression Fallback、連到外部網址、Console 印出 token 都會提醒 |

> [!NOTE]
> `Inbox` 裡的資料夾會被搬走，不是複製。想保留原始檔，請用複製貼上放進去。

## 說明文字與標籤

每個 Demo 在 `projects/` 有自己的資料夾。改完 `info.json` 存檔，重新整理預覽頁就會看到。

```text
projects/
  MyDemo/
    info.json     標題、說明、標籤、順序
    cover.webp    封面 1920×1080
    thumb.webp    縮圖 720×405
```

![大廳畫面，以編號標示各欄位的位置](docs/images/lobby-fields.webp)

| 編號 | 欄位 | 用途 |
|:---:|---|---|
| **1** | `title` | 顯示名稱 |
| **2** | `summary` | 說明文字，建議一到兩句話 |
| **3** | `graphics`、`updated` | 圖形 API 與更新日期，留空就不顯示；下載大小由工具計算 |
| **4** | `cover`、`thumb` 圖檔 | 不用寫在 json 裡，放進同一個資料夾就會使用 |
| **5** | `tags` | 標籤。累積到 6 個 Demo 時，首頁會出現標籤篩選 |
| | `order` | 數字越大排越前面，最大的是首頁預設大圖。新的 Demo 會自動排第一 |
| | `mockApi` | 靜態 API 回應，見[沒有後端怎麼辦](#沒有後端怎麼辦) |

### 修改預設內容

新的 Demo 會先套用 `settings.json` 裡的 `defaults`。改了只影響之後新增的 Demo。

```json
{
  "previewPort": 8123,
  "openDemo": "same",
  "defaults": {
    "summary": "以 3D 數位孿生呈現的機房管理平台。…",
    "tags": ["DCIM", "數位孿生", "機房管理"],
    "graphics": "WebGPU / WebGL 2"
  }
}
```

> [!IMPORTANT]
> `hub/demos.js` 由工具自動產生，請不要直接修改，改了也會被蓋掉。

## 封面與縮圖

- **換成自己的圖**：把 1920×1080 的 `cover.png`（或 jpg）放進該專案的 `projects` 資料夾，會優先於自動截圖。
- **重新自動截圖**：刪掉 `cover` 和 `thumb`，再把 build 放進 Inbox 一次。

## 預覽與埠號

自動偵測開著時，**雙擊 `index.html`** 就會自動轉到本機預覽，大廳和 Demo 都能實際操作，只有這台電腦看得到。

![播放頁，上方有返回大廳與全螢幕按鈕](docs/images/player.webp)

自動偵測沒開時，頁面會出現提示。雙擊 `Preview.bat` 後會自動切換過去。

![大廳上方的提示：目前只能瀏覽大廳](docs/images/offline.webp)

### 開啟 Demo 的方式

編輯 `settings.json` 的 `openDemo`，存檔後重新整理大廳即可。要讓線上版也套用，再執行一次 `Publish.bat`。

| 設定值 | 點擊「開啟 Demo」或縮圖時 | 上方 header |
|---|---|---|
| `"same"` | 在目前頁面開啟（預設） | 顯示 |
| `"tab"` | 開新分頁 | 不顯示 |
| `"window"` | 開獨立的新視窗；被瀏覽器阻擋時改開新分頁 | 不顯示 |

### 更換埠號

編輯 `settings.json` 的 `previewPort`，可用 1024 到 65535，存檔後自動生效。

## 發佈

在本機確認沒問題後，雙擊 **`Publish.bat`**。它會列出變更，輸入 `Y` 才會 commit 並 push，網站幾分鐘後更新。

![發佈視窗列出變更並詢問是否發佈](docs/images/publish-window.webp)

它會上傳這個資料夾的所有變更，包含你手動改過的檔案。

> [!WARNING]
> repo 是公開的，推上去就很難真正收回。發佈前請確認說明文字、截圖與 build 裡沒有不該公開的客戶名稱、token 或帳號。

## 更新與移除

| 想做的事 | 做法 |
|---|---|
| **更新 build** | 用同樣的資料夾名稱再放進 Inbox。標題、說明、標籤和封面都會保留，舊版移到 `Inbox/_old` |
| **暫時隱藏** | 把 `demos/<名稱>` 移到別處，設定會留著 |
| **移除** | 刪除 `projects/<名稱>` 資料夾，build 會自動移到 `Inbox/_old`。已經發佈過的，再執行一次 `Publish.bat`，線上才會移除 |
| **救回** | 把 `Inbox/_old` 裡的 build 放回 Inbox。說明文字要重新填寫，除非先從資源回收筒還原 `projects/<名稱>` |
| **釋放空間** | `Inbox/_old` 不會自動清除，確定不需要時可以直接刪除 |

## 沒有後端怎麼辦

GitHub Pages 只能放靜態檔案。Demo 若在啟動時呼叫自家 API，會收到 404，可能停在載入畫面。`mockApi` 會代替後端回應，不需要改 C# 或重新 build。

| 沒有設定：停在「系統載入中…」 | 設定 `mockApi`：正常進入場景 |
|---|---|
| <img src="docs/images/api-404.webp" alt="Demo 停在系統載入中"> | <img src="docs/images/api-mock.webp" alt="Demo 正常顯示 3D 機房"> |

工具會先幫你填上空的回應。Demo 需要真實資料時，在該專案的 `info.json` 補上內容：

```json
"mockApi": {
  "/api/Sys/frontend-config": {},
  "/api/Rack/list": { "code": 200, "data": [ { "id": 1, "name": "A01" } ] }
}
```

- 路徑要完全相符，不含網域與 `?` 後面的參數。
- GET、POST 等方法都會得到同一份內容。
- 只有從大廳開啟時有效；直接開 `demos/<名稱>/index.html` 會照常連線。

## Unity Build 設定

位置：Player Settings 的 Publishing Settings。

| 設定 | 值 | 原因 |
|---|---|---|
| Compression Format | **Gzip 或 Brotli** | 減少下載量 |
| Decompression Fallback | **開啟** | GitHub Pages 無法設定 `Content-Encoding` 標頭 |
| Enable Native C/C++ Multithreading | **關閉** | 多執行緒需要 COOP／COEP 標頭，GitHub Pages 無法設定 |

GitHub 不接受超過 100 MB 的單一檔案，Pages 網站總量上限為 1 GB。

## 檔案與移植

| 檔案 | 負責 |
|---|---|
| `Inbox/` | 放新的 build，內容不會上傳 |
| `projects/` | 各專案的設定與圖片，**平常只會改這裡** |
| `demos/` | 各專案的 Unity build，保持原始輸出 |
| `settings.json` | 開啟方式、預覽埠號與預設說明文字 |
| `index.html`、`play.html` | 大廳與播放頁 |
| `hub/base.css`、`lobby.css` | 樣式。品牌色是 `base.css` 的 `--go` |
| `tools/` | 自動化工具的程式 |

要用在另一個 repo：複製整個資料夾（不含 `.git`），清空 `demos/`、`projects/`、`Inbox/_old` 和 `Inbox/_state`，再把 `index.html` 裡的網站名稱和 `og:image` 網址改掉。

## 疑難排解

<details>
<summary><b>放進 Inbox 沒有反應</b></summary>

確認工作列有「VzDevDemo Inbox 自動偵測」視窗；沒有的話再雙擊一次 `Auto Inbox On.bat`。處理紀錄在 `Inbox/_state/log.txt`。

</details>

<details>
<summary><b>改了 info.json 但沒有更新</b></summary>

多半是格式有誤，例如少了逗號或引號。自動偵測視窗會指出是哪個檔案，修正前大廳會維持原本的內容，`Publish.bat` 也不會發佈。

</details>

<details>
<summary><b>顯示埠號已被使用</b></summary>

在 `settings.json` 換一個 `previewPort`，例如 8200。

</details>

<details>
<summary><b>處理到一半視窗被關掉</b></summary>

不會遺失，下次啟動時會接著完成。

</details>

<details>
<summary><b>顯示「失敗」</b></summary>

通常是資料夾正被檔案總管、Unity 或防毒軟體使用。關閉後雙擊 `Publish.bat` 重試，它會先處理 Inbox。

</details>

<details>
<summary><b>顯示「Demo 檔案不存在」</b></summary>

`projects` 和 `demos` 的資料夾名稱不同。GitHub Pages 會區分大小寫，Windows 不會。

</details>

<details>
<summary><b>Demo 停在載入畫面</b></summary>

按 F12 看 Network，找出 404 的 API 路徑，加進該專案的 `mockApi`。

</details>

<details>
<summary><b>發佈後還是舊畫面</b></summary>

等幾分鐘後按 Ctrl+F5 重新整理。

</details>

---

字體 Red Hat Display（SIL OFL 1.1），圖示 Lucide（ISC）與 Tabler Icons（MIT）。
