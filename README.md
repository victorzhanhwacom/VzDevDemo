<div align="center">

<a href="https://victorzhanhwacom.github.io/VzDevDemo/"><img src="docs/images/lobby.webp" alt="VzDevDemo 大廳" width="100%"></a>

# VzDevDemo

**在瀏覽器裡直接開啟的 Unity WebGL Demo 大廳**<br>
把 build 丟進 inbox，就會自動出現在大廳。

[**進入大廳**](https://victorzhanhwacom.github.io/VzDevDemo/)　｜　[HTML 版使用說明](https://victorzhanhwacom.github.io/VzDevDemo/docs/guide.html)

</div>

![流程：Unity Build、丟進 inbox、自動處理、本機預覽、發佈上線](docs/images/flow.webp)

**目錄**：[第一次使用](#第一次使用)　[新增 Demo](#新增-demo)　[進度視窗](#進度視窗)　[說明文字與標籤](#說明文字與標籤)　[封面與縮圖](#封面與縮圖)　[預覽與埠號](#預覽與埠號)　[發佈](#發佈)　[覆蓋更新與移除](#覆蓋更新與移除)　[沒有後端怎麼辦](#沒有後端怎麼辦)　[Unity Build 設定](#unity-build-設定)　[檔案與移植](#檔案與移植)　[疑難排解](#疑難排解)

## 第一次使用

雙擊 **`install.bat`**，只需要做一次。之後登入 Windows 會自動啟動，在背景做三件事：

![偵測 inbox、偵測 projects、提供本機預覽](docs/images/auto-start.webp)

平常沒有視窗，開始處理時才會跳出[進度視窗](#進度視窗)。

| 雙擊 | 用途 |
|---|---|
| **`install.bat`** | 啟用自動偵測，登入 Windows 時自動啟動 |
| **`show_progress.bat`** | 打開進度視窗，看目前處理狀況 |
| **`process_now.bat`** | 不開自動偵測，手動處理一次 inbox |
| **`preview.bat`** | 自動偵測沒開時，單獨提供本機預覽 |
| **`publish.bat`** | 發佈到網站 |
| **`uninstall.bat`** | 停用自動偵測，檔案都保留 |

使用 Windows 內建的 PowerShell 和 Edge（或 Chrome），不需要安裝其他東西。

## 新增 Demo

1. 把 Unity 輸出的 WebGL 資料夾整包丟進 **`inbox/`**，一次多個或 zip 都可以。
2. 等進度視窗顯示完成，每個約需 30 秒到 4 分鐘。
3. 需要時修改 `projects/<名稱>/info.json` 的說明文字與標籤。
4. 雙擊 **`index.html`** 檢查。
5. 雙擊 **`publish.bat`** 發佈。

| 工具自動完成 | 判斷方式 |
|---|---|
| **名稱** | 使用資料夾名稱。`Build`、`WebGL` 這類通用名稱會改用 Unity 的 Product Name |
| **封面與縮圖** | 在背景試跑 Demo 並截圖 |
| **說明與標籤** | 先套用機房管理平台的預設內容，之後可以修改 |
| **大小與日期** | 依 `Build` 資料夾計算；日期為加入或更新當天 |
| **靜態 API** | 試跑時呼叫到自家後端的路徑，會先設定回傳 `{}` |
| **檢查** | 超過 100 MB、沒開 Decompression Fallback、連到外部網址、Console 印出 token 都會提醒 |

> [!NOTE]
> `inbox` 裡的資料夾會被搬走，不是複製。想保留原始檔，請用複製貼上放進去。<br>
> 名稱和現有的 Demo 相同時會直接覆蓋更新，見[覆蓋更新與移除](#覆蓋更新與移除)。

## 進度視窗

開始處理時自動出現在螢幕右下角，顯示目前步驟、百分比、已執行時間、上次花費的時間，以及 inbox 裡還有哪些在排隊。

![進度視窗的三種狀態：處理中、完成、處理失敗](docs/images/progress.webp)

| 顏色 | 意思 |
|---|---|
| 🟢 **綠燈** | 處理中（閃爍）或已完成 |
| ⚪ **灰燈** | 待命中 |
| 🟠 **橘燈** | 自動偵測沒有執行，或上次處理被中斷 |
| 🔴 **紅燈** | 處理失敗，原因會直接寫出來 |
| 🟧 **橘框** | 處理完成但有提醒，例如檔案太大、印出 token |
| 🟦 **藍框** | 有變更還沒發佈到網站 |

- 關閉視窗**不影響處理**；再打開：雙擊 `show_progress.bat`。
- 視窗上的按鈕可以直接預覽大廳、發佈、看最新報告。
- 每次處理都會在 `reports/` 留一份報告（含封面截圖），`總表.csv` 是所有紀錄。
- 不想自動跳出：在這個資料夾放一個空的 `no_window.txt`。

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
  "background": { "zoom": 9, "seconds": 24, "direction": "random" },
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
- **重新自動截圖**：刪掉 `projects/<名稱>` 裡的 `cover`（`thumb` 可以一起刪），工具會用現有的 build 重新截圖，約 30 秒到 4 分鐘，不用再放 inbox。沒有開自動偵測時，刪掉後雙擊 `process_now.bat`。
- 覆蓋更新 build 時會沿用現有封面。畫面有變的話，更新完再刪掉 `cover` 就會重拍。

## 預覽與埠號

自動偵測開著時，**雙擊 `index.html`** 就會自動轉到本機預覽，大廳和 Demo 都能實際操作，只有這台電腦看得到。

![播放頁，上方有返回大廳與全螢幕按鈕](docs/images/player.webp)

自動偵測沒開時，頁面會出現提示。雙擊 `preview.bat` 後會自動切換過去。

![大廳上方的提示：目前只能瀏覽大廳](docs/images/offline.webp)

### 開啟 Demo 的方式

編輯 `settings.json` 的 `openDemo`，存檔後重新整理大廳即可。要讓線上版也套用，再執行一次 `publish.bat`。

| 設定值 | 點擊「開啟 Demo」或縮圖時 | 上方 header |
|---|---|---|
| `"same"` | 在目前頁面開啟（預設） | 顯示 |
| `"tab"` | 開新分頁 | 不顯示 |
| `"window"` | 開獨立的新視窗；被瀏覽器阻擋時改開新分頁 | 不顯示 |

### 背景動態效果

大廳背景會緩慢推近再退回，像攝影機在場景裡滑行。編輯 `settings.json` 的 `background`，存檔後重新整理大廳即可。要讓線上版也套用，再執行一次 `publish.bat`。

![左：起點，右：推近後](docs/images/motion.webp)

| 設定 | 作用 | 範圍 | 預設 |
|---|---|---|---|
| `zoom` | 放大幅度（%）。`0` 就是關閉 | 0 到 30 | 9 |
| `seconds` | 推近一次的秒數，越大越慢 | 5 到 120 | 24 |
| `direction` | `"random"` 每次推近都換方向；`"fixed"` 固定往左 | | `"random"` |

系統開啟「減少動態效果」的使用者會看到靜止的背景。

### 更換埠號

編輯 `settings.json` 的 `previewPort`，可用 1024 到 65535，存檔後自動生效。

## 發佈

在本機確認沒問題後，雙擊 **`publish.bat`**。它會列出變更，輸入 `Y` 才會 commit 並 push，網站幾分鐘後更新。

![發佈視窗列出變更並詢問是否發佈](docs/images/publish-window.webp)

它會上傳這個資料夾的所有變更，包含你手動改過的檔案。

> [!WARNING]
> repo 是公開的，推上去就很難真正收回。發佈前請確認說明文字、截圖與 build 裡沒有不該公開的客戶名稱、token 或帳號。

## 覆蓋更新與移除

| 想做的事 | 做法 |
|---|---|
| **覆蓋更新** | 用同樣的資料夾名稱再放進 inbox，不分大小寫。build 換成新的；標題、說明、標籤和封面都會保留 |
| **還原上一版** | 覆蓋前的 build 在 `_archive/<名稱>`，放回 inbox 就會換回來。每個 Demo 只留最近一版 |
| **暫時隱藏** | 把 `demos/<名稱>` 移到別處，設定會留著 |
| **移除** | 刪除 `projects/<名稱>` 資料夾，build 會自動移到 `_archive`。已經發佈過的，再執行一次 `publish.bat`，線上才會移除 |
| **救回** | 把 `_archive` 裡的 build 放回 inbox。說明文字要重新填寫，除非先從資源回收筒還原 `projects/<名稱>` |
| **釋放空間** | `_archive`、`processed`、`failed`、`reports`、`logs` 的內容確定不需要時，都可以直接刪除 |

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

![資料夾流程：inbox 到 working 到 demos，失敗的到 failed](docs/images/folders.webp)

**自動化工具用的，只在本機，不會上傳：**

| 資料夾 | 內容 |
|---|---|
| `inbox/` | 放新的 build |
| `working/` | 處理中，請不要動 |
| `processed/` | 處理完的 zip |
| `failed/` | 無法處理的內容，原樣保留 |
| `_archive/` | 被覆蓋或移除的 Demo，每個留最近一版 |
| `reports/` | 每次處理的報告與 `總表.csv` |
| `logs/` | 執行紀錄 |

**網站與設定，會上傳：**

| 檔案 | 負責 |
|---|---|
| `projects/` | 各專案的設定與圖片，**平常只會改這裡** |
| `demos/` | 各專案的 Unity build，保持原始輸出 |
| `settings.json` | 開啟方式、預覽埠號與預設說明文字 |
| `index.html`、`play.html` | 大廳與播放頁 |
| `hub/base.css`、`lobby.css` | 樣式。品牌色是 `base.css` 的 `--go` |
| `scripts/` | 自動化工具的程式 |

要用在另一個 repo：複製整個資料夾（不含 `.git`），清空 `demos/`、`projects/` 和上面只在本機的資料夾，再把 `index.html` 裡的網站名稱和 `og:image` 網址改掉。

## 疑難排解

<details>
<summary><b>放進 inbox 沒有反應</b></summary>

雙擊 `show_progress.bat`。顯示「自動偵測沒有執行」就再雙擊一次 `install.bat`；一直顯示「等待檔案就緒」，代表資料夾裡找不到 `index.html` 與 `Build/*.loader.js`。詳細紀錄在 `logs/`。

</details>

<details>
<summary><b>改了 info.json 但沒有更新</b></summary>

多半是格式有誤，例如少了逗號或引號。`logs/` 裡當天的紀錄會指出是哪個檔案，修正前大廳會維持原本的內容，`publish.bat` 也不會發佈。

</details>

<details>
<summary><b>顯示埠號已被使用</b></summary>

在 `settings.json` 換一個 `previewPort`，例如 8200。

</details>

<details>
<summary><b>處理到一半關機或登出</b></summary>

不會遺失，下次啟動時會接著完成。

</details>

<details>
<summary><b>顯示「失敗」</b></summary>

通常是資料夾正被檔案總管、Unity 或防毒軟體使用。視窗與報告會寫出原因。內容在 `failed/` 的，修正後放回 `inbox/`；還留在 `inbox/` 的，關閉使用它的程式後雙擊 `process_now.bat`。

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

1. 確認已雙擊 `publish.bat` 並輸入 `Y`。
2. 等約 10 分鐘讓 GitHub Pages 更新，再重新整理。

Unity PWA 範本的 ServiceWorker 會讓瀏覽器一直載入舊版，工具已自動處理：匯入時換成不快取的版本，從大廳開啟時也會清掉舊快取，不需要手動清除瀏覽器資料。

</details>

---

字體 Red Hat Display（SIL OFL 1.1），圖示 Lucide（ISC）與 Tabler Icons（MIT）。
