# 把 Inbox 裡的 Unity WebGL build 加入大廳。
#   （無參數）   處理 Inbox，再詢問是否發佈 → Publish.bat
#   -Watch      持續等待 Inbox 有新 build，自動處理 → Auto Inbox On.bat 會設定成登入時執行
#   -Enable / -Disable   開啟或關閉自動偵測
#   -Preview    在本機預覽大廳與 Demo → Preview.bat
#   -NoPublish  不詢問是否發佈
#   -Browser    指定瀏覽器執行檔（預設自動尋找 Edge / Chrome）
param([switch]$Watch, [switch]$Enable, [switch]$Disable, [switch]$Preview, [switch]$NoPublish, [switch]$Notify, [string]$Browser)

$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$Root    = Split-Path $PSScriptRoot -Parent
$Inbox   = Join-Path $Root 'Inbox'
$Old     = Join-Path $Inbox '_old'
$State   = Join-Path $Inbox '_state'
$Pending = Join-Path $State 'pending'
$LogFile = Join-Path $State 'log.txt'
$Demos   = Join-Path $Root 'demos'
$Projects = Join-Path $Root 'projects'   # 每個 Demo 一個資料夾：info.json、cover、thumb
$ListJs  = Join-Path (Join-Path $Root 'hub') 'demos.js'   # 由 projects/ 自動產生
$SettingsFile = Join-Path $Root 'settings.json'
$Utf8    = New-Object Text.UTF8Encoding $false
$Generic = '^(build|builds|webgl|webgpu|web|webbuild|webglbuild|webgl[ _-]?build|output|out|dist|release|new folder|新增資料夾)( ?\(\d+\))?$'

function Say($text, $color = 'Gray') {
    Write-Host $text -ForegroundColor $color
    if ("$text".Trim()) { try { [IO.File]::AppendAllText($LogFile, ('{0:MM-dd HH:mm:ss}  {1}' -f (Get-Date), $text) + "`r`n", $Utf8) } catch { } }
}
function Show-Wait($text) { Write-Host ("`r    " + $text + '      ') -NoNewline -ForegroundColor DarkGray }
function Warn($text) { Say "    注意  $text" 'Yellow' }

# ---------- 判斷 build ----------
function Test-Build($dir) {
    (Test-Path -LiteralPath (Join-Path $dir 'index.html')) -and
    (Test-Path -LiteralPath (Join-Path $dir 'Build')) -and
    @(Get-ChildItem -LiteralPath (Join-Path $dir 'Build') -Filter '*.loader.js').Count -gt 0
}

function Find-Builds($dir, $depth) {
    if (Test-Build $dir) { return $dir }
    if ($depth -le 0) { return }
    Get-ChildItem -LiteralPath $dir -Directory | ForEach-Object { Find-Builds $_.FullName ($depth - 1) }
}

function Get-ProductName($dir) {
    $html = [IO.File]::ReadAllText((Join-Path $dir 'index.html'))
    $m = [regex]::Match($html, 'productName:\s*(["''])((?:\\.|(?!\1).)*)\1')
    if (-not $m.Success) { return '' }
    $name = $m.Groups[2].Value
    if ($name.Contains('\')) { try { $name = [regex]::Unescape($name) } catch { } }
    $name.Trim()
}

function ConvertTo-Id($name) { ([regex]::Replace($name, '[^\p{L}\p{N}._-]+', '_')).Trim('_', '.', ' ') }

function Get-SizeText($dir) {
    $mb = (Get-ChildItem -LiteralPath (Join-Path $dir 'Build') -Recurse -File | Measure-Object Length -Sum).Sum / 1000000
    if ($mb -ge 10) { '{0:0} MB' -f $mb } else { '{0:0.0} MB' -f [Math]::Max($mb, 0.1) }
}

# ---------- projects/<id>/info.json（只動需要的欄位，保留手寫內容與排版） ----------
function ConvertTo-JsText($s) { '"' + $s.Replace('\', '\\').Replace('"', '\"').Replace("`r", '').Replace("`n", '\n').Replace("`t", ' ') + '"' }

function Read-Settings {
    # settings.json 可以寫 // 註解：解析前先移除，字串裡的 // 不受影響
    $text = [regex]::Replace([IO.File]::ReadAllText($SettingsFile), '"(?:\\.|[^"\\])*"|//[^\r\n]*', {
        param($m) if ($m.Value[0] -eq '"') { $m.Value } else { '' } })
    ConvertFrom-Json $text
}

function Get-InfoPath($id) { Join-Path (Join-Path $Projects $id) 'info.json' }

function Read-Info($file) {
    # 回傳 Text（原文）與 Data（解析結果）；格式錯誤時丟出好懂的訊息
    $text = [IO.File]::ReadAllText($file).Trim()
    $data = $null
    try { $data = ConvertFrom-Json $text } catch { }
    if ($data -isnot [Management.Automation.PSCustomObject]) {
        throw "projects/$(Split-Path (Split-Path $file -Parent) -Leaf)/info.json 格式有誤，請檢查是否少了逗號或引號。"
    }
    @{ Text = $text; Data = $data }
}

function New-Info($id, $title) {
    # 說明文字與標籤的預設值來自 settings.json 的 defaults
    $summary = ''; $graphics = ''; $tags = @()
    try {
        $def = (Read-Settings).defaults
        $summary = "$($def.summary)"; $graphics = "$($def.graphics)"
        $tags = @($def.tags | Where-Object { $_ } | ForEach-Object { ConvertTo-JsText "$_" })
    }
    catch { Warn 'settings.json 格式有誤，這次先不套用預設說明文字。' }
    $top = 0
    foreach ($f in @(Get-ChildItem -LiteralPath $Projects -Directory | ForEach-Object { Get-InfoPath $_.Name } | Where-Object { Test-Path -LiteralPath $_ })) {
        try { $top = [Math]::Max($top, [double](Read-Info $f).Data.order) } catch { }
    }
    $lines = '{',
        "  `"title`": $(ConvertTo-JsText $title),",
        "  `"summary`": $(ConvertTo-JsText $summary),",
        "  `"tags`": [$($tags -join ', ')],",
        "  `"graphics`": $(ConvertTo-JsText $graphics),",
        "  `"order`": $($top + 1),",
        "  `"updated`": `"$(Get-Date -Format 'yyyy-MM-dd')`",",
        '  "mockApi": {}',
        '}'
    [void](New-Item -ItemType Directory -Force (Join-Path $Projects $id))
    [IO.File]::WriteAllText((Get-InfoPath $id), ($lines -join "`n") + "`n", $Utf8)
}

function Update-Info($id, $apis) {
    # 更新日期，並補上還沒設定的靜態 API
    $file = Get-InfoPath $id
    $text = (Read-Info $file).Text
    $today = '"' + (Get-Date -Format 'yyyy-MM-dd') + '"'
    $m = [regex]::Match($text, '"updated"\s*:\s*("(?:\\.|[^"\\])*")')
    if ($m.Success) { $text = $text.Remove($m.Groups[1].Index, $m.Groups[1].Length).Insert($m.Groups[1].Index, $today) }
    else { $text = $text.Insert($text.IndexOf('{') + 1, "`n  `"updated`": $today,") }

    $new = @($apis | Where-Object { $_ -and -not $text.Contains((ConvertTo-JsText $_)) })
    if ($new.Count) {
        $lines = ($new | ForEach-Object { "`n    $(ConvertTo-JsText $_): {}" }) -join ','
        $m = [regex]::Match($text, '"mockApi"\s*:\s*\{(\s*\})?')
        if ($m.Groups[1].Success) { $text = $text.Remove($m.Index, $m.Length).Insert($m.Index, "`"mockApi`": {$lines`n  }") }
        elseif ($m.Success) { $text = $text.Insert($m.Index + $m.Length, "$lines,") }
        else { $text = $text.Insert($text.IndexOf('{') + 1, "`n  `"mockApi`": {$lines`n  },") }
    }
    [IO.File]::WriteAllText($file, $text + "`n", $Utf8)
}

function Get-PreviewPort {
    # settings.json 的 previewPort；沒有設定或無效時用 8123
    try { $port = [int](Read-Settings).previewPort } catch { $port = 0 }
    if ($port -ge 1024 -and $port -le 65535) { $port } else { 8123 }
}

function Get-OpenMode {
    # settings.json 的 openDemo：same（目前頁面）、tab（新分頁）、window（新視窗）
    try { $mode = "$((Read-Settings).openDemo)".Trim().ToLowerInvariant() } catch { $mode = '' }
    if ('tab', 'window' -contains $mode) { $mode } else { 'same' }
}

function Get-SitePrefix { '/' + (ConvertTo-Id (Split-Path $Root -Leaf)) + '/' }   # 與 GitHub Pages 的子路徑相同

function Get-PreviewUrl { "http://localhost:$(Get-PreviewPort)$(Get-SitePrefix)" }

function Test-Preview($url) {
    # 這個專案的預覽是否已經在執行
    try { [void](Invoke-WebRequest "${url}hub/demos.js" -Method Head -UseBasicParsing -TimeoutSec 3); $true } catch { $false }
}

function Find-Image($dir, $name) {
    # 自己放的 png / jpg 優先於自動截圖的 webp
    foreach ($ext in 'png', 'jpg', 'jpeg', 'webp') { if (Test-Path -LiteralPath (Join-Path $dir "$name.$ext")) { return "$name.$ext" } }
}

function Remove-Deleted {
    # projects/<id> 被刪除時，把對應的 build 移到 Inbox/_old。
    # 只處理曾經登錄過的 Demo，自己放進 demos/ 的資料夾不會被動到
    if (-not (Test-Path -LiteralPath $Projects)) { return }
    $knownFile = Join-Path $State 'known.txt'
    $known = @()
    if (Test-Path -LiteralPath $knownFile) { $known = @([IO.File]::ReadAllLines($knownFile)) }
    elseif (Test-Path -LiteralPath $ListJs) {
        $known = @([regex]::Matches([IO.File]::ReadAllText($ListJs), '(?m)^Object\.assign\(\{ id: "([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
    }
    $alive = @(Get-ChildItem -LiteralPath $Projects -Directory | Where-Object { @(Get-ChildItem -LiteralPath $_.FullName).Count } | ForEach-Object { $_.Name })
    $keep = @($alive)
    foreach ($id in $known) {
        if (-not $id -or $alive -contains $id) { continue }
        $build = Join-Path $Demos $id
        if (-not (Test-Path -LiteralPath $build)) { continue }
        try {
            [void](New-Item -ItemType Directory -Force $Old)
            Move-Item -LiteralPath $build (Join-Path $Old ('{0}_{1:yyyyMMdd-HHmmss}' -f $id, (Get-Date)))
            Say "  已移除 $id，build 移到 Inbox/_old" 'Green'
        }
        catch { $keep += $id }   # 檔案使用中，下次再試
    }
    $text = ($keep | Sort-Object -Unique) -join "`r`n"
    $before = ''
    if (Test-Path -LiteralPath $knownFile) { $before = [IO.File]::ReadAllText($knownFile) }
    if ($text -cne $before) { [IO.File]::WriteAllText($knownFile, $text, $Utf8) }
}

function Update-Site {
    # 把 projects/ 彙整成 hub/demos.js，首頁只需要一次請求。有錯誤時保留原檔並回傳問題清單
    try { Remove-Deleted } catch { }
    $entries = @(); $problems = @()
    foreach ($d in @(Get-ChildItem -LiteralPath $Projects -Directory -ErrorAction SilentlyContinue)) {
        $id = $d.Name
        $file = Get-InfoPath $id
        if (@(Get-ChildItem -LiteralPath $d.FullName).Count -eq 0) { continue }   # 空資料夾視為已刪除
        if (-not (Test-Path -LiteralPath $file)) { $problems += "projects/$id 裡沒有 info.json。"; continue }
        try { $info = Read-Info $file } catch { $problems += $_.Exception.Message; continue }
        if (-not (Test-Path -LiteralPath (Join-Path (Join-Path $Demos $id) 'index.html'))) { continue }   # build 已移除就不顯示
        $cover = Find-Image $d.FullName 'cover'
        $thumb = Find-Image $d.FullName 'thumb'
        if (-not $thumb -or ($cover -and $cover -notlike '*.webp' -and $thumb -like '*.webp')) { $thumb = $cover }
        $auto = "id: $(ConvertTo-JsText $id), size: `"$(Get-SizeText (Join-Path $Demos $id))`""
        if ($cover) { $auto += ", cover: $(ConvertTo-JsText "projects/$id/$cover"), thumb: $(ConvertTo-JsText "projects/$id/$thumb")" }
        $order = 0.0
        try { $order = [double]$info.Data.order } catch { }
        $entries += New-Object PSObject -Property @{ Order = $order; Id = $id; Js = "Object.assign({ $auto }, $($info.Text))" }
    }
    if ($problems.Count) { return $problems }
    $sorted = @($entries | Sort-Object @{ Expression = 'Order'; Descending = $true }, Id)
    $js = "// 自動產生，請勿修改。要改標題、說明、標籤或順序，請編輯 projects/<名稱>/info.json`n" +
        "window.VZ_PREVIEW = `"$(Get-PreviewUrl)`"; // 雙擊 index.html 時會轉到這裡，埠號在 settings.json`n" +
        "window.VZ_OPEN = `"$(Get-OpenMode)`"; // 開啟 Demo 的方式，在 settings.json 的 openDemo`n" +
        "window.VZ_DEMOS = [`n" + (($sorted | ForEach-Object { $_.Js }) -join ",`n") + "`n];`n"
    $before = ''
    if (Test-Path -LiteralPath $ListJs) { $before = [IO.File]::ReadAllText($ListJs) }
    if ($js -cne $before) { [IO.File]::WriteAllText($ListJs, $js, $Utf8) }
}

function Wait-Change($watcher, $seconds) {
    # 由系統通知喚醒，等待時不耗 CPU。忽略 .git 與自己產生的檔案
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $e = $watcher.WaitForChanged([IO.WatcherChangeTypes]::All, [int][Math]::Max(1, ($end - (Get-Date)).TotalMilliseconds))
        if ($e.TimedOut) { return }
        if ($e.Name -match '^(Inbox|projects|demos|tools|settings\.json)([\\/]|$)' -and $e.Name -notmatch 'log\.txt$') { Start-Sleep -Milliseconds 400; return }
    }
}

function New-Watcher {
    $w = New-Object IO.FileSystemWatcher $Root
    $w.IncludeSubdirectories = $true
    $w
}

# ---------- 試跑與截圖 ----------
function Find-Browser {
    if ($Browser) { return $Browser }
    foreach ($base in ${env:ProgramFiles(x86)}, $env:ProgramFiles, $env:LOCALAPPDATA) {
        if (-not $base) { continue }
        foreach ($p in 'Microsoft\Edge\Application\msedge.exe', 'Google\Chrome\Application\chrome.exe') {
            $f = Join-Path $base $p
            if (Test-Path -LiteralPath $f) { return $f }
        }
    }
}

function Import-Helper {
    if (-not ('HubServer' -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'HubHelper.cs'))) }
}

function Test-Demo($id, $coverFile, $thumbFile) {
    $exe = Find-Browser
    if (-not $exe) { Warn '找不到 Edge 或 Chrome，略過試跑與封面截圖。'; return $null }
    Import-Helper
    [Net.WebRequest]::DefaultWebProxy = $null   # 只連本機，不經過公司 proxy
    $clock = [Diagnostics.Stopwatch]::StartNew()

    $prefix = Get-SitePrefix
    $profileDir = Join-Path ([IO.Path]::GetTempPath()) ('vzhub-' + [Guid]::NewGuid().ToString('N'))
    $server = $null; $proc = $null; $tab = $null
    try {
        $server = New-Object HubServer $Root, $prefix, 0
        $options = @('--headless=new', '--remote-debugging-port=0', '--remote-allow-origins=*', "--user-data-dir=`"$profileDir`"",
            '--no-first-run', '--no-default-browser-check', '--mute-audio', '--hide-scrollbars', '--window-size=1920,1080',
            '--ignore-gpu-blocklist', '--enable-unsafe-swiftshader', 'about:blank')
        # 瀏覽器自己的訊息與 Demo 無關，導到暫存檔，不顯示在畫面上
        [void](New-Item -ItemType Directory -Force $profileDir)
        $proc = Start-Process -FilePath $exe -ArgumentList $options -PassThru `
            -RedirectStandardError (Join-Path $profileDir 'err.txt') -RedirectStandardOutput (Join-Path $profileDir 'out.txt')

        # 瀏覽器會把實際使用的連接埠寫進這個檔案
        $portFile = Join-Path $profileDir 'DevToolsActivePort'
        $port = $null
        for ($i = 0; $i -lt 100 -and -not $port; $i++) {
            Start-Sleep -Milliseconds 200
            if (Test-Path -LiteralPath $portFile) { try { $port = @(Get-Content -LiteralPath $portFile)[0] } catch { } }
        }
        if (-not $port) { throw '瀏覽器沒有回應' }
        $page = $null
        for ($i = 0; $i -lt 50 -and -not $page; $i++) {
            $page = (Invoke-RestMethod "http://127.0.0.1:$port/json/list" -TimeoutSec 5) | ForEach-Object { $_ } | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
            if (-not $page) { Start-Sleep -Milliseconds 200 }
        }
        $tab = New-Object HubBrowser $page.webSocketDebuggerUrl
        foreach ($d in 'Page', 'Runtime', 'Network') { [void]$tab.Send("$d.enable", '{}', 10) }
        [void]$tab.Send('Emulation.setDeviceMetricsOverride', '{"width":1920,"height":1080,"deviceScaleFactor":1,"mobile":false}', 10)
        $url = "http://localhost:$($server.Port)${prefix}demos/$([Uri]::EscapeDataString($id))/index.html"
        [void]$tab.Send('Page.navigate', "{`"url`":`"$url`"}", 30)

        # 等 Unity 載入完成：請求靜止，而且預設範本的載入條已消失
        $probe = '{"expression":"(()=>{const b=document.querySelector(''#unity-loading-bar'');return !b||getComputedStyle(b).display===''none''})()"}'
        $ready = $false; $alerted = $false
        $end = (Get-Date).AddSeconds(150)
        while (-not $ready -and (Get-Date) -lt $end) {
            Start-Sleep -Seconds 1
            if ($tab.DialogSeen -and -not $alerted) { $alerted = $true; $end = (Get-Date).AddSeconds(80) }   # 有些 alert 不影響執行，再等一下
            Show-Wait ('載入 Demo… {0:0} 秒' -f $clock.Elapsed.TotalSeconds)
            if ($server.IsIdle(4)) { try { $ready = $tab.Send('Runtime.evaluate', $probe, 20) -match '"value":true' } catch { } }
            # 少數情況載入條不會自己消失：連線已靜止 30 秒，且沒有錯誤或已開始呼叫 API，就視為完成
            if (-not $ready -and $server.IsIdle(30) -and (-not $tab.DialogSeen -or $server.Apis.Count)) {
                $ready = $true
                $hide = '{"expression":"(()=>{const b=document.querySelector(''#unity-loading-bar'');if(b)b.style.display=''none''})()"}'
                try { [void]$tab.Send('Runtime.evaluate', $hide, 20) } catch { }
            }
        }
        if ($ready) {
            # 啟動畫面與載入轉場的細節少、檔案小。每 3 秒拍一張，保留細節最多的，連續 6 張沒有更好就停止
            $best = 0; $still = 0
            $end = (Get-Date).AddSeconds(90)
            while ($still -lt 6 -and (Get-Date) -lt $end) {
                Start-Sleep -Seconds 3
                Show-Wait ('等待畫面穩定並截圖… {0:0} 秒' -f $clock.Elapsed.TotalSeconds)
                $tab.Capture("$coverFile.tmp", 1)
                $bytes = (Get-Item -LiteralPath "$coverFile.tmp").Length
                if ($bytes -gt $best * 1.1) {
                    $best = $bytes; $still = 0
                    Move-Item -LiteralPath "$coverFile.tmp" $coverFile -Force
                    $tab.Capture($thumbFile, 0.375)
                }
                else { $still++ }
            }
            Remove-Item -LiteralPath "$coverFile.tmp" -ErrorAction SilentlyContinue
        }
        return @{ Ready = $ready; Apis = $server.Apis; Token = $tab.TokenSeen; Dialog = $tab.DialogText; Hosts = $tab.ExternalHosts }
    }
    catch { Warn "試跑沒有完成：$($_.Exception.Message)"; return $null }
    finally {
        Write-Host "`r                                                  `r" -NoNewline
        if ($tab) { try { [void]$tab.Send('Browser.close', '{}', 3) } catch { }; $tab.Dispose() }
        if ($server) { $server.Dispose() }
        if ($proc -and -not $proc.WaitForExit(5000)) { try { $proc.Kill() } catch { } }
        Start-Sleep -Milliseconds 500
        Remove-Item -LiteralPath $profileDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------- 處理一個 build ----------
function Add-Demo($dir) {
    $product = Get-ProductName $dir
    $folder = Split-Path $dir -Leaf
    # 資料夾名稱就是 Demo 的身分；「Build」「WebGL」這類通用名稱改用 Unity 的 Product Name
    $name = $folder
    if ($folder -match $Generic -and $product) { $name = $product }
    $name = $name -replace '_\d{8}-\d{6}$', ''   # 從 _old 放回來時去掉時間標記
    $id = ConvertTo-Id $name
    if (-not $id) { throw "無法從「$folder」產生名稱，請改用中英文或數字命名資料夾。" }

    $title = $name.Replace('_', ' ')
    # Windows 不分大小寫但 GitHub Pages 會分，所以沿用既有資料夾的寫法
    $same = Get-ChildItem -LiteralPath $Demos -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $id } | Select-Object -First 1
    if ($same) { $id = $same.Name }
    $target = Join-Path $Demos $id
    $known = Test-Path -LiteralPath (Get-InfoPath $id)
    $verb = '新增'; if ($known) { $verb = '更新' }
    Say ''
    Say "  $verb  $id" 'Green'

    if (Test-Path -LiteralPath $target) {
        [void](New-Item -ItemType Directory -Force $Old)
        Move-Item -LiteralPath $target (Join-Path $Old ('{0}_{1:yyyyMMdd-HHmmss}' -f $id, (Get-Date)))
        Say '    舊版已移到 Inbox/_old'
    }
    [void](New-Item -ItemType Directory -Force $Demos, $Projects, $Pending)
    # 記下進行中的項目。中途被關掉時，下次執行會接著完成
    [IO.File]::WriteAllText((Join-Path $Pending "$id.txt"), $title, $Utf8)
    Move-Item -LiteralPath $dir $target
    Complete-Demo $id $title
    $id
}

# ---------- 登錄、試跑、補上封面與 API ----------
function Complete-Demo($id, $title) {
    $target = Join-Path $Demos $id

    foreach ($f in Get-ChildItem -LiteralPath $target -Recurse -File) {
        if ($f.Length -gt 100MB) { Warn "$($f.Name) 超過 100 MB，GitHub 會拒絕 push。" }
    }
    if (Get-ChildItem -LiteralPath (Join-Path $target 'Build') -File | Where-Object { $_.Name -match '\.(gz|br)$' }) {
        Warn '這個 build 沒有開啟 Decompression Fallback，在 GitHub Pages 上無法執行，請開啟後重新輸出。'
    }

    if (-not (Test-Path -LiteralPath (Get-InfoPath $id))) { New-Info $id $title }
    Update-Info $id @()
    Update-Site | ForEach-Object { Warn $_ }   # 先登錄，即使試跑中斷也已經出現在大廳
    Say '    已加入大廳'

    # 封面：build 裡自備的 cover 圖優先，其次沿用現有封面，都沒有才用截圖
    $folder = Join-Path $Projects $id
    $tmpCover = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-cover.webp'
    $tmpThumb = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-thumb.webp'
    Say '    試跑並截圖，約需 30 秒到 4 分鐘，請不要關閉視窗'
    $run = Test-Demo $id $tmpCover $tmpThumb

    $own = Get-ChildItem -LiteralPath $target -File | Where-Object { $_.Name -match '^cover\.(webp|png|jpe?g)$' } | Select-Object -First 1
    if ($own) {
        Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Name -match '^(cover|thumb)\.(webp|png|jpe?g)$' } | Remove-Item
        Move-Item -LiteralPath $own.FullName (Join-Path $folder $own.Name.ToLowerInvariant())
        Say '    封面  使用你提供的圖片'
    }
    elseif (Find-Image $folder 'cover') { Say '    封面  沿用現有封面' }
    elseif ($run -and $run.Ready) {
        Copy-Item -LiteralPath $tmpCover (Join-Path $folder 'cover.webp') -Force
        Copy-Item -LiteralPath $tmpThumb (Join-Path $folder 'thumb.webp') -Force
        Say '    封面  已自動截圖'
    }

    $apis = @()
    if ($run) {
        $apis = @($run.Apis)
        if ($run.Dialog) { Warn "Demo 跳出錯誤訊息：$(($run.Dialog -split "`n")[0])" }
        if (-not $run.Ready) { Warn 'Demo 沒有載入完成，這次沒有封面。請從大廳開啟確認。' }
        if ($apis.Count) { Say "    API   已設定靜態回應 {}：$($apis -join '、')" }
        if (@($run.Hosts).Count) { Warn "會連線到外部網址：$($run.Hosts -join '、')" }
        if ($run.Token) { Warn 'Console 印出了登入 token。repo 是公開的，發佈前請先從 build 移除。' }
    }
    Update-Info $id $apis
    Update-Site | ForEach-Object { Warn $_ }
    Remove-Item -LiteralPath (Join-Path $Pending "$id.txt") -ErrorAction SilentlyContinue
    Say "    完成  $(Get-SizeText $target)" 'Green'
    Say "    說明文字與標籤：projects/$id/info.json"
}

# ---------- 發佈 ----------
function Publish-Site($ids) {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Say '  沒有找到 git 指令，請用平常的 Git 工具 commit 並 push。'; return
    }
    $ErrorActionPreference = 'Continue'   # git 會把一般訊息寫到 stderr
    $changes = @(git -C $Root -c core.quotepath=false status --short)
    if ($changes.Count -eq 0) { Say '  沒有需要發佈的變更。'; return }
    Say "  將要發佈的變更（$($changes.Count) 項）："
    $changes | Select-Object -First 25 | ForEach-Object { Say "    $_" }
    $answer = (Read-Host '  現在 commit 並 push 到 GitHub？輸入 Y 發佈，直接按 Enter 則先不發佈')
    $yes = "$answer" -match '^\s*[Yy]\s*$'   # 只有明確輸入 Y 才發佈
    if (-not $yes) { Say '  尚未發佈。確認後自行 commit 並 push 即可。'; return }
    $message = 'Update site'; if ($ids) { $message = "Update demos: $($ids -join ', ')" }
    git -C $Root add -A
    if ($LASTEXITCODE -eq 0) { git -C $Root commit -q -m $message }
    if ($LASTEXITCODE -eq 0) { git -C $Root push }
    if ($LASTEXITCODE -eq 0) { Say '  已發佈，幾分鐘後網站會更新。' 'Green' } else { Say '  發佈失敗，請看上方 git 的訊息。' 'Red' }
}

# ---------- 主流程 ----------
[void](New-Item -ItemType Directory -Force $Inbox, $State, $Pending)
$startup = ''
if ($env:APPDATA) { $startup = Join-Path ([Environment]::GetFolderPath('Startup')) ('VzHub Inbox - ' + (Split-Path $Root -Leaf) + '.lnk') }
$stopFile = Join-Path $State 'stop'
$self = $PSCommandPath

function Lock-File($name) {
    # 程式結束時系統會自動釋放，不會留下卡死的鎖
    try { [IO.File]::Open((Join-Path $State $name), 'OpenOrCreate', 'ReadWrite', 'None') } catch { $null }
}

if ($Enable) {
    # 已在執行的話先請它結束，讓新版本接手
    [IO.File]::WriteAllText($stopFile, '')
    $free = $null
    for ($i = 0; -not $free -and $i -lt 300; $i++) {
        $free = Lock-File 'watch.lock'
        if (-not $free) { if ($i -eq 3) { Say '  等待目前的工作完成…' }; Start-Sleep -Seconds 1 }
    }
    if (-not $free) { Say '  自動偵測仍在處理 build，請稍後再試。' 'Red'; exit 1 }
    $free.Dispose()
    Remove-Item -LiteralPath $stopFile -ErrorAction SilentlyContinue
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($startup)
    $link.TargetPath = Join-Path $PSHOME 'powershell.exe'
    $link.Arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$self`" -Watch"
    $link.WorkingDirectory = $Root
    $link.WindowStyle = 7
    $link.Save()
    Start-Process -FilePath $startup
    Say ''
    Say '  已開啟自動偵測。之後把 build 丟進 Inbox 就會自動處理，登入 Windows 時也會自動啟動。' 'Green'
    Say '  雙擊 index.html 會自動開啟可操作的預覽。'
    Say '  工作列會有一個最小化的視窗，想看進度可以點開；關掉它就會暫停偵測。'
    Say ''
    exit
}
if ($Disable) {
    if ($startup) { Remove-Item -LiteralPath $startup -ErrorAction SilentlyContinue }
    [IO.File]::WriteAllText($stopFile, '')
    Say ''; Say '  已關閉自動偵測，登入時不會再啟動。' 'Green'; Say ''
    exit
}

if ($Preview) {
    Import-Helper
    try { [HubConsole]::DisableQuickEdit() } catch { }
    Update-Site | ForEach-Object { Warn $_ }
    $url = Get-PreviewUrl
    if (Test-Preview $url) {
        Start-Process $url
        Say ''; Say "  預覽已經在執行，直接開啟 $url" 'Green'; Say ''
        exit
    }
    try { $server = New-Object HubServer $Root, (Get-SitePrefix), (Get-PreviewPort) }
    catch { Say "  連接埠 $(Get-PreviewPort) 已被其他程式使用。請在 settings.json 改成別的 previewPort 再試一次。" 'Red'; exit 1 }
    $server.AnswerApis = $false
    Say ''
    Say "  本機預覽  $url" 'Green'
    Say '  只有這台電腦看得到。修改檔案後重新整理頁面即可，看完直接關閉這個視窗。'
    try { Start-Process $url } catch { Say '  無法自動開啟瀏覽器，請手動輸入上面的網址。' 'Yellow' }
    $watcher = New-Watcher
    $last = ''
    while ($true) {
        Wait-Change $watcher 60
        $now = (Update-Site) -join "`n"
        if ($now -and $now -ne $last) { Warn $now }
        $last = $now
    }
}

if ($Watch) {
    $only = Lock-File 'watch.lock'
    if (-not $only) { exit }   # 已經有一個在執行
    try { $Host.UI.RawUI.WindowTitle = 'VzDevDemo Inbox 自動偵測' } catch { }
    try { Import-Helper; [HubConsole]::DisableQuickEdit() } catch { }
    if ((Test-Path -LiteralPath $LogFile) -and (Get-Item -LiteralPath $LogFile).Length -gt 1MB) { Remove-Item -LiteralPath $LogFile }

    function Get-Snapshot {
        # 有可處理的 build 才回傳內容指紋；檔案還在複製時回傳 busy
        $items = @(Get-ChildItem -LiteralPath $Inbox | Where-Object { $_.Name -notmatch '^_' -and $_.Name -ne 'README.txt' })
        $ok = (Test-Build $Inbox) -or @($items | Where-Object { $_.Extension -eq '.zip' -and -not $_.PSIsContainer }).Count -gt 0
        if (-not $ok) { foreach ($d in $items) { if ($d.PSIsContainer -and @(Find-Builds $d.FullName 3).Count) { $ok = $true; break } } }
        if (-not $ok) { return '' }
        $files = @($items | ForEach-Object { if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -File } else { $_ } })
        foreach ($f in $files) { try { [IO.File]::Open($f.FullName, 'Open', 'Read', 'Read').Dispose() } catch { return 'busy' } }
        '{0}|{1}|{2}' -f $files.Count, ($files | Measure-Object Length -Sum).Sum, (($files | ForEach-Object { $_.LastWriteTimeUtc.Ticks } | Measure-Object -Maximum).Maximum)
    }

    $watcher = New-Watcher
    $lastProblem = ''
    $server = $null; $triedPort = 0

    function Sync-Preview {
        # 常駐預覽服務。settings.json 改了埠號就換到新的
        $port = Get-PreviewPort
        if ($server -and $server.Port -eq $port) { return }
        if (-not $server -and (Test-Preview (Get-PreviewUrl))) { return }   # Preview.bat 正在提供
        if ($server) { $server.Dispose(); $script:server = $null }
        try {
            Import-Helper
            $script:server = New-Object HubServer $Root, (Get-SitePrefix), $port
            $script:server.AnswerApis = $false
            Say "  預覽網址  $(Get-PreviewUrl)" 'Green'
        }
        catch { if ($triedPort -ne $port) { Warn "連接埠 $port 已被其他程式使用，暫時無法預覽。請在 settings.json 改成別的 previewPort。" } }
        $script:triedPort = $port
    }
    $exe = (Get-Process -Id $PID).Path
    $tried = ''
    $codeTime = { (Get-ChildItem -LiteralPath $PSScriptRoot -File | Measure-Object LastWriteTimeUtc -Maximum).Maximum }
    $loaded = & $codeTime
    Say ''
    Say '  自動偵測中。把 Unity build 丟進 Inbox 即可。關閉這個視窗就會停止。' 'White'
    while (-not (Test-Path -LiteralPath $stopFile)) {
        $now = ''
        try { $now = Get-Snapshot } catch { $now = 'busy' }
        if ((& $codeTime) -ne $loaded) {
            # 工具本身更新了：換成新版繼續執行
            Say '  工具已更新，重新啟動…'
            Start-Sleep -Seconds 3
            if ($server) { $server.Dispose() }
            $only.Dispose()
            if ($startup -and (Test-Path -LiteralPath $startup)) { Start-Process -FilePath $startup }
            else {
                $again = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$self`"", '-Watch')
                if ($Browser) { $again += '-Browser', $Browser }
                Start-Process -FilePath $exe -ArgumentList $again
            }
            exit
        }
        Sync-Preview
        # projects/ 有修改就重新彙整
        $problem = ''
        try { $problem = (Update-Site) -join "`n" } catch { }
        if ($problem -and $problem -ne $lastProblem) { Warn $problem }
        $lastProblem = $problem
        $resume = @(Get-ChildItem -LiteralPath $Pending -File).Count -gt 0
        # 連續兩次檢查都沒有變化，才算複製完成；處理失敗的同一批內容不會一直重試
        if ($now -and $now -ne $tried) {
            Start-Sleep -Seconds 6
            $again = 'busy'
            try { $again = Get-Snapshot } catch { }
            if ($again -ne $now -or $now -eq 'busy') { continue }
        }
        if ($resume -or ($now -and $now -ne $tried)) {
            $opts = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $self, '-NoPublish', '-Notify')
            if ($Browser) { $opts += '-Browser', $Browser }
            & $exe $opts
            $tried = ''
            try { $tried = Get-Snapshot } catch { }
            if (@(Get-ChildItem -LiteralPath $Pending -File).Count) { Start-Sleep -Seconds 30 }
            continue
        }
        Wait-Change $watcher 60
    }
    if ($server) { $server.Dispose() }
    $only.Dispose()
    exit
}

$work = $null
for ($i = 0; -not $work; $i++) {
    $work = Lock-File 'work.lock'
    if (-not $work) {
        if ($i -eq 0) { Say '  另一個視窗正在處理 Inbox，等它完成…' }
        if ($i -ge 300) { Say '  等候逾時，請稍後再試。' 'Red'; exit 1 }
        Start-Sleep -Seconds 2
    }
}
try { Import-Helper; [HubConsole]::DisableQuickEdit() } catch { }

Say ''
Say '  VzDevDemo' 'White'

$done = @(); $failed = 0
foreach ($p in @(Get-ChildItem -LiteralPath $Pending -Filter '*.txt' -File)) {
    $id = $p.BaseName
    if (-not (Test-Path -LiteralPath (Join-Path $Demos $id))) { Remove-Item -LiteralPath $p.FullName; continue }
    Say ''
    Say "  接續上次未完成的 $id" 'Green'
    try { Complete-Demo $id ([IO.File]::ReadAllText($p.FullName)); $done += $id }
    catch { $failed++; Say "    失敗  $($_.Exception.Message)" 'Red'; Remove-Item -LiteralPath $p.FullName -ErrorAction SilentlyContinue }
}

foreach ($zip in @(Get-ChildItem -LiteralPath $Inbox -Filter '*.zip' -File)) {
    $dest = Join-Path $Inbox $zip.BaseName
    if (Test-Path -LiteralPath $dest) { Warn "已有同名資料夾，略過 $($zip.Name)"; continue }
    Say "  解壓縮 $($zip.Name)"
    try {
        Expand-Archive -LiteralPath $zip.FullName -DestinationPath $dest
        [void](New-Item -ItemType Directory -Force $Old)
        Move-Item -LiteralPath $zip.FullName $Old -Force
    }
    catch { Warn "無法解壓縮 $($zip.Name)：$($_.Exception.Message)" }
}

# 沒有包資料夾、直接把 build 內容丟進 Inbox 的情況
if (Test-Build $Inbox) {
    $name = ConvertTo-Id (Get-ProductName $Inbox)
    if (-not $name) { $name = 'Demo_{0:yyyyMMdd-HHmmss}' -f (Get-Date) }
    $wrap = Join-Path $Inbox $name
    if (-not (Test-Path -LiteralPath $wrap)) {
        $loose = @(Get-ChildItem -LiteralPath $Inbox | Where-Object { $_.Name -ne 'README.txt' -and $_.Name -notmatch '^_' -and
            ($_.Name -in 'Build', 'TemplateData', 'StreamingAssets' -or -not $_.PSIsContainer) })
        [void](New-Item -ItemType Directory $wrap)
        $loose | Move-Item -Destination $wrap
    }
}

$boxes = @(Get-ChildItem -LiteralPath $Inbox -Directory | Where-Object { $_.Name -notmatch '^_' })
foreach ($box in $boxes) {
    $builds = @(Find-Builds $box.FullName 3)
    if ($builds.Count -eq 0) {
        Say ''
        Say "  略過  $($box.Name)" 'Yellow'
        Say '    裡面找不到 index.html 與 Build/*.loader.js，看起來不是 Unity WebGL 輸出。'
        continue
    }
    foreach ($b in $builds) {
        # 只有一個 build 而且包了多層時，用最外層資料夾的名稱
        if ($builds.Count -eq 1 -and $b -ne $box.FullName) {
            $flat = Join-Path $Inbox ('_tmp' + [Guid]::NewGuid().ToString('N'))
            Move-Item -LiteralPath $b $flat
            if (@(Get-ChildItem -LiteralPath $box.FullName -Recurse -File).Count -eq 0) { Remove-Item -LiteralPath $box.FullName -Recurse -Force }
            else {
                [void](New-Item -ItemType Directory -Force $Old)
                Move-Item -LiteralPath $box.FullName (Join-Path $Old ('{0}_{1:yyyyMMdd-HHmmss}' -f $box.Name, (Get-Date)))
            }
            Move-Item -LiteralPath $flat $box.FullName
            $b = $box.FullName
        }
        try { $done += @(Add-Demo $b)[-1] }
        catch { $failed++; Say "    失敗  $($_.Exception.Message)" 'Red'; Say '    如果是檔案使用中，請關閉開啟該資料夾的程式再試一次。' }
    }
}

Say ''
$problems = @(Update-Site)
$problems | ForEach-Object { Say "  $_" 'Red' }
foreach ($d in @(Get-ChildItem -LiteralPath $Demos -Directory -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path -LiteralPath (Get-InfoPath $d.Name))) { Say "  demos/$($d.Name) 沒有對應的 projects 資料夾，不會顯示。要加入請移到 Inbox，不需要就刪除。" 'Yellow' }
}
if ($done.Count) { Say "  完成 $($done.Count) 個。說明文字與標籤請編輯 projects 裡各專案的 info.json。" 'White' }
elseif ($boxes.Count -eq 0) { Say '  Inbox 裡沒有新的 build。' }
if (-not $NoPublish -and $problems.Count) { Say '  請先修正上面的問題再發佈。' 'Red' }
elseif (-not $NoPublish) { Say ''; Publish-Site $done }
elseif ($done.Count) { Say '  確認後雙擊 Publish.bat 發佈到網站。' }

$work.Dispose()
if ($Notify -and ($done.Count -or $failed)) {
    $text = "$($done -join '、') 已加入大廳。確認後雙擊 Publish.bat 發佈。"
    if ($failed) { $text = "有 $failed 個 build 處理失敗，請看自動偵測視窗。" }
    try { & (Join-Path $PSScriptRoot 'notify.ps1') $text } catch { }
}
Say ''
if ($failed) { exit 1 }
