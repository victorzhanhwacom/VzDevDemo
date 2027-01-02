# 共用設定與函式。其他腳本用 . common.ps1 載入，本身不做任何事。
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }

$Root      = Split-Path $PSScriptRoot -Parent
$SiteName  = Split-Path $Root -Leaf
$Inbox     = Join-Path $Root 'inbox'       # 放新的 build
$Working   = Join-Path $Root 'working'     # 處理中
$Processed = Join-Path $Root 'processed'   # 處理完的 zip 與 build 以外的檔案
$Failed    = Join-Path $Root 'failed'      # 無法處理的內容，原樣保留
$Reports   = Join-Path $Root 'reports'     # 每次處理一份 .md，加上 總表.csv
$Logs      = Join-Path $Root 'logs'
$Archive   = Join-Path $Root '_archive'    # 被覆蓋或移除的 Demo，每個只留最近一版
$Demos     = Join-Path $Root 'demos'       # 成品：網站上的 build
$Projects  = Join-Path $Root 'projects'    # 每個 Demo 一個資料夾：info.json、cover、thumb
$State     = Join-Path $Working '_state'   # 工具自己的紀錄
$Pending   = Join-Path $State 'pending'
$StopFile  = Join-Path $State 'stop'
$ProgressFile = Join-Path $State 'progress.json'
$ListJs    = Join-Path (Join-Path $Root 'hub') 'demos.js'   # 由 projects/ 自動產生
$SettingsFile = Join-Path $Root 'settings.json'
$Utf8      = New-Object Text.UTF8Encoding $false
$Generic   = '^(build|builds|webgl|webgpu|web|webbuild|webglbuild|webgl[ _-]?build|output|out|dist|release|new folder|新增資料夾)( ?\(\d+\))?$'

function Initialize-Folders {
    [void](New-Item -ItemType Directory -Force $Inbox, $Working, $Processed, $Failed, $Reports, $Logs, $Archive, $Demos, $Projects, $Pending)
}

function Say($text, $color = 'Gray') {
    Write-Host $text -ForegroundColor $color
    if ("$text".Trim()) {
        $file = Join-Path $Logs ('pipeline-{0:yyyyMMdd}.log' -f (Get-Date))
        try { [IO.File]::AppendAllText($file, ('[{0:yyyy-MM-dd HH:mm:ss}] {1}' -f (Get-Date), $text) + "`r`n", $Utf8) } catch { }
    }
}
function Warn($text) {
    Say "    注意  $text" 'Yellow'
    if ($script:Job) { $script:Job.notes += "$text" }
}

# ---------- 同一時間只允許一個 ----------
function Get-LockName($kind) { "Local\VzHub-$(ConvertTo-Id $SiteName)-$kind" }

function Enter-Lock($kind, $seconds = 0) {
    # 程式結束時系統會自動釋放，不會留下卡死的鎖
    $m = New-Object Threading.Mutex($false, (Get-LockName $kind))
    try { $ok = $m.WaitOne($seconds * 1000) } catch [Threading.AbandonedMutexException] { $ok = $true }
    if ($ok) { return $m }
    $m.Dispose()
}

function Exit-Lock($m) { if ($m) { try { $m.ReleaseMutex() } catch { }; $m.Dispose() } }

function Test-Lock($kind) {
    $m = $null
    try { $ok = [Threading.Mutex]::TryOpenExisting((Get-LockName $kind), [ref]$m) } catch { return $true }
    if ($m) { $m.Dispose() }
    $ok
}

function Get-HiddenCommand($script, $more = '') {
    # conhost --headless：完全沒有視窗，不會被誤關，也不會因為點到視窗而暫停
    $exe = (Get-Process -Id $PID).Path
    $line = "-NoProfile -ExecutionPolicy Bypass $more -File `"$(Join-Path $PSScriptRoot $script)`""
    $con = ''
    if ($env:SystemRoot) { $con = Join-Path $env:SystemRoot 'System32\conhost.exe' }
    if ($con -and (Test-Path -LiteralPath $con)) { @{ File = $con; Line = "--headless `"$exe`" $line" } } else { @{ File = $exe; Line = $line } }
}

function Start-Hidden($script, $more = '') {
    $c = Get-HiddenCommand $script $more
    if ($env:SystemRoot) { Start-Process -FilePath $c.File -ArgumentList $c.Line -WindowStyle Hidden }
    else { Start-Process -FilePath $c.File -ArgumentList $c.Line }
}

function Test-Scripts {
    # 所有腳本語法都正確才回傳 true
    foreach ($f in Get-ChildItem -LiteralPath $PSScriptRoot -Filter '*.ps1' -File) {
        $bad = $null
        [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$bad)
        if ($bad) { return $false }
    }
    $true
}

function Get-InboxItems { @(Get-ChildItem -LiteralPath $Inbox -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch '^[_.]' -and $_.Name -notin 'README.txt', 'desktop.ini', 'Thumbs.db' }) }

function Get-FreePath($dir, $name) {
    # 同名已存在時加上時間，不覆蓋也不混在一起
    $p = Join-Path $dir $name
    if (Test-Path -LiteralPath $p) { $p = Join-Path $dir ('{0}_{1:yyyyMMdd-HHmmss-fff}' -f $name, (Get-Date)) }
    $p
}

function Move-ToArchive($dir, $id) {
    # 每個 Demo 只留最近一版，避免越積越大
    [void](New-Item -ItemType Directory -Force $Archive)
    $keep = Join-Path $Archive $id
    $temp = Join-Path $Archive ('_new_' + [Guid]::NewGuid().ToString('N'))
    Move-Item -LiteralPath $dir $temp
    try {
        if (Test-Path -LiteralPath $keep) { Remove-Item -LiteralPath $keep -Recurse -Force }
        Move-Item -LiteralPath $temp $keep
    }
    catch { Move-Item -LiteralPath $temp (Get-FreePath $Archive "${id}_backup") }
}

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

function Get-MotionJs {
    # settings.json 的 background：大廳背景推鏡的幅度、秒數與方向；沒有設定或無效時用預設值
    try { $bg = (Read-Settings).background } catch { $bg = $null }
    $pick = {
        param($value, $default, $min, $max)
        try { $n = if ($null -eq $value) { [double]$default } else { [double]$value } } catch { $n = [double]$default }
        ([Math]::Min([double]$max, [Math]::Max([double]$min, $n))).ToString([Globalization.CultureInfo]::InvariantCulture)
    }
    $way = $(if ("$($bg.direction)".Trim() -eq 'fixed') { 'fixed' } else { 'random' })
    "{ zoom: $(& $pick $bg.zoom 9 0 30), seconds: $(& $pick $bg.seconds 24 5 120), direction: `"$way`" }"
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

function Get-NoShotFile($id) { Join-Path $State "noshot-$id.txt" }

function Get-MissingCovers([switch]$Retry) {
    # 封面被刪掉的 Demo。上次截圖失敗的先略過，避免一直重試；-Retry 會再試一次
    foreach ($d in @(Get-ChildItem -LiteralPath $Projects -Directory -ErrorAction SilentlyContinue)) {
        $failed = Get-NoShotFile $d.Name
        if (Find-Image $d.FullName 'cover') {
            if (Test-Path -LiteralPath $failed) { Remove-Item -LiteralPath $failed -ErrorAction SilentlyContinue }
            continue
        }
        if (-not (Test-Path -LiteralPath (Get-InfoPath $d.Name))) { continue }   # 整個專案正在移除
        if (-not (Test-Build (Join-Path $Demos $d.Name))) { continue }
        if ($Retry -or -not (Test-Path -LiteralPath $failed)) { $d.Name }
    }
}

function Remove-Deleted {
    # projects/<id> 被刪除時，把對應的 build 移到 _archive。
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
            Move-ToArchive $build $id
            Say "  已移除 $id，build 移到 _archive" 'Green'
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
        "window.VZ_MOTION = $(Get-MotionJs); // 大廳背景推鏡，在 settings.json 的 background`n" +
        "window.VZ_DEMOS = [`n" + (($sorted | ForEach-Object { $_.Js }) -join ",`n") + "`n];`n"
    $before = ''
    if (Test-Path -LiteralPath $ListJs) { $before = [IO.File]::ReadAllText($ListJs) }
    if ($js -cne $before) { [IO.File]::WriteAllText($ListJs, $js, $Utf8) }
}

function Import-Helper {
    if (-not ('HubServer' -as [type])) { Add-Type -TypeDefinition ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'HubHelper.cs'))) }
}

function Wait-Change($watcher, $seconds) {
    # 由系統通知喚醒，等待時不耗 CPU。忽略 .git 與自己產生的檔案
    $end = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $end) {
        $e = $watcher.WaitForChanged([IO.WatcherChangeTypes]::All, [int][Math]::Max(1, ($end - (Get-Date)).TotalMilliseconds))
        if ($e.TimedOut) { return }
        if ($e.Name -match '^(inbox|projects|demos|scripts|settings\.json|working[\\/]_state[\\/]stop)([\\/]|$)') { Start-Sleep -Milliseconds 400; return }
    }
}

function New-Watcher {
    $w = New-Object IO.FileSystemWatcher $Root
    $w.IncludeSubdirectories = $true
    $w
}
