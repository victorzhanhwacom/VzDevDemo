# 把 inbox 裡的 Unity WebGL build 加入大廳。同名的 Demo 會直接覆蓋更新。
#   （無參數）   處理 inbox → process_now.bat
#   -Publish    處理 inbox，再詢問是否發佈 → publish.bat
#   -Auto       由 watcher.ps1 呼叫：完成時發通知，還認不出來的資料夾先留在 inbox
#   -Browser    指定瀏覽器執行檔（預設自動尋找 Edge / Chrome）
param([switch]$Publish, [switch]$Auto, [string]$Browser)
. (Join-Path $PSScriptRoot 'common.ps1')

# ---------- 進度：寫進 working/_state/progress.json，由 status.ps1 顯示 ----------
$script:Job = $null
function Save-Job {
    if (-not $script:Job) { return }
    try { [IO.File]::WriteAllText($ProgressFile, (ConvertTo-Json $script:Job -Depth 4 -Compress), $Utf8) } catch { }
}
function Open-Job($name) {
    $script:Clock = [Diagnostics.Stopwatch]::StartNew()
    $script:Job = @{ state = 'busy'; name = $name; id = ''; verb = ''; pct = 0; step = '準備中'; start = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        end = ''; seconds = 0; size = ''; before = ''; cover = ''; apis = @(); notes = @(); error = ''; report = ''; failed = @($script:bad) }
    Save-Job
    if (-not (Test-Path -LiteralPath (Join-Path $Root 'no_window.txt'))) { try { if ($env:SystemRoot) { Start-Hidden 'status.ps1' '-STA' } } catch { } }
}
function Set-Step($pct, $step) {
    if (-not $script:Job) { return }
    $script:Job.pct = [Math]::Max([int]$script:Job.pct, [int]$pct); $script:Job.step = $step
    Save-Job
}

function Close-Job($failure = '') {
    # 結束一個項目：寫報告、總表與最後狀態
    $j = $script:Job
    $j.seconds = [int]$script:Clock.Elapsed.TotalSeconds
    $j.end = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $j.error = "$failure"
    $j.state = $(if ($failure) { 'fail' } else { 'done' })
    $result = $(if ($failure) { '失敗' } elseif ($j.notes.Count) { '完成，有提醒' } else { '完成' })
    $label = $(if ($j.id) { $j.id } else { $j.name })
    try {
        $mark = $(if ($failure) { '❌ **失敗**' } elseif ($j.notes.Count) { "⚠️ **完成，有 $($j.notes.Count) 項提醒**" } else { '✅ **完成**' })
        $t = @("# 處理報告：$label", '', '| 項目 | 內容 |', '|---|---|', "| 結果 | $mark |")
        if ($j.verb) { $t += "| 動作 | $($j.verb) |" }
        $t += "| 完成時間 | $($j.end)，共 $($j.seconds) 秒 |"
        if ($j.size) { $t += "| 大小 | $(if ($j.before) { "$($j.before) → " })$($j.size) |" }
        if ($j.cover) { $t += "| 封面 | $($j.cover) |" }
        if ($failure) { $t += '', '## 失敗原因', '', $failure, '', $(if ($j.verb -eq '重新截圖') { '要再試一次，請雙擊 `process_now.bat`。' } else { '修正後把內容放回 `inbox` 就會重新處理。' }) }
        if ($j.notes.Count) { $t += '', '## 提醒', ''; $t += @($j.notes | ForEach-Object { "- $_" }) }
        if (@($j.apis).Count) { $t += '', '## 靜態 API', '', '試跑時 Demo 呼叫了這些路徑，已設定回傳 `{}`，可在 `info.json` 的 `mockApi` 補上資料：', ''; $t += @($j.apis | ForEach-Object { "- ``$_``" }) }
        if (-not $failure) {
            $img = Find-Image (Join-Path $Projects $j.id) 'cover'
            if ($img) { $t += '', '## 封面', '', "![封面](../projects/$([Uri]::EscapeDataString($j.id))/$img)" }
            $t += '', '## 下一步', '', "1. 說明文字與標籤：``projects/$($j.id)/info.json``", '2. 雙擊 `index.html` 在本機檢查', '3. 雙擊 `publish.bat` 發佈到網站'
            if ($j.verb -eq '覆蓋更新') { $t += '', "上一版保留在 ``_archive/$($j.id)``，要還原就把它放回 ``inbox``。" }
        }
        $file = Get-FreePath $Reports ('{0}_{1:yyyyMMdd-HHmmss}.md' -f (ConvertTo-Id $label), (Get-Date))
        [IO.File]::WriteAllText($file, ($t -join "`r`n") + "`r`n", $Utf8)
        $j.report = Split-Path $file -Leaf
        New-Object PSObject -Property ([ordered]@{ '時間' = $j.end; 'Demo' = $label; '動作' = $j.verb; '結果' = $result; '耗時(秒)' = $j.seconds
            '大小' = $j.size; '封面' = $j.cover; '提醒' = ($j.notes -join '；'); '失敗原因' = $j.error }) |
            Export-Csv -LiteralPath (Join-Path $Reports '總表.csv') -Append -NoTypeInformation -Encoding UTF8
    }
    catch { Say "    報告沒有寫入：$($_.Exception.Message)" 'Yellow' }   # 例如總表正在 Excel 裡開著
    Save-Job
    $script:Job = $null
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
            Set-Step (20 + 40 * (1 - [Math]::Exp(-$clock.Elapsed.TotalSeconds / 25))) '試跑 Demo，等待載入完成'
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
            $best = 0; $still = 0; $shots = 0
            $end = (Get-Date).AddSeconds(90)
            while ($still -lt 6 -and (Get-Date) -lt $end) {
                Start-Sleep -Seconds 3
                $shots++; Set-Step (60 + 34 * (1 - [Math]::Exp(-$shots / 5))) '等待畫面穩定並截圖'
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
        if ($tab) { try { [void]$tab.Send('Browser.close', '{}', 3) } catch { }; $tab.Dispose() }
        if ($server) { $server.Dispose() }
        if ($proc -and -not $proc.WaitForExit(5000)) { try { $proc.Kill() } catch { } }
        Start-Sleep -Milliseconds 500
        Remove-Item -LiteralPath $profileDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------- 處理一個 build ----------
function Add-Demo($dir, $folder) {
    $product = Get-ProductName $dir
    # 資料夾名稱就是 Demo 的身分；「Build」「WebGL」這類通用名稱改用 Unity 的 Product Name
    $name = $folder
    if ($folder -match $Generic -and $product) { $name = $product }
    $name = $name -replace '_\d{8}-\d{6}$', ''   # 從舊備份放回來時去掉時間標記
    $id = ConvertTo-Id $name
    if (-not $id) { throw "無法從「$folder」產生名稱，請改用中英文或數字命名資料夾。" }

    $title = $name.Replace('_', ' ')
    # Windows 不分大小寫但 GitHub Pages 會分，所以沿用既有資料夾的寫法
    $same = Get-ChildItem -LiteralPath $Demos -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $id } | Select-Object -First 1
    if ($same) { $id = $same.Name }
    $target = Join-Path $Demos $id
    $script:Job.id = $id
    $script:Job.verb = $(if ($same) { '覆蓋更新' } else { '新增' })
    Say ''
    Say "  $($script:Job.verb)  $id" 'Green'
    Set-Step 5 $(if ($same) { '覆蓋現有的 Demo' } else { '加入大廳' })

    # 同名就覆蓋：先移開舊版，新版就位後才取代備份；中途失敗會還原
    $aside = ''
    if ($same) {
        try { $script:Job.before = Get-SizeText $target } catch { }
        $aside = Join-Path $Working ('_old_' + $id)
        if (Test-Path -LiteralPath $aside) { Move-ToArchive $aside $id }
        Move-Item -LiteralPath $target $aside
    }
    # 記下進行中的項目。中途被關掉時，下次執行會接著完成
    [IO.File]::WriteAllText((Join-Path $Pending "$id.txt"), $title, $Utf8)
    try { Move-Item -LiteralPath $dir $target }
    catch {
        if ($aside -and -not (Test-Path -LiteralPath $target)) { Move-Item -LiteralPath $aside $target }
        Remove-Item -LiteralPath (Join-Path $Pending "$id.txt") -ErrorAction SilentlyContinue
        throw
    }
    if ($aside) {
        try { Move-ToArchive $aside $id; Say '    上一版已移到 _archive' } catch { Warn "上一版沒有移到 _archive，暫時留在 working：$($_.Exception.Message)" }
    }
    Complete-Demo $id $title
}

function Set-NoShot($id) {
    # 沒有拍到封面就記下來，不要一直重試。封面出現後由 Get-MissingCovers 清除
    if (-not (Find-Image (Join-Path $Projects $id) 'cover')) { try { [IO.File]::WriteAllText((Get-NoShotFile $id), '', $Utf8) } catch { } }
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

    # Unity PWA 範本的 ServiceWorker 會讓瀏覽器一直載入舊版，換成不快取的版本
    $worker = Join-Path $target 'ServiceWorker.js'
    if (Test-Path -LiteralPath $worker) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'ServiceWorker.js') $worker -Force }

    Set-Step 12 '登錄到大廳'
    if (-not (Test-Path -LiteralPath (Get-InfoPath $id))) { New-Info $id $title }
    Update-Info $id @()
    Update-Site | ForEach-Object { Warn $_ }   # 先登錄，即使試跑中斷也已經出現在大廳
    Say '    已加入大廳'

    # 封面：build 裡自備的 cover 圖優先，其次沿用現有封面，都沒有才用截圖
    $folder = Join-Path $Projects $id
    $tmpCover = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-cover.webp'
    $tmpThumb = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-thumb.webp'
    Say '    試跑並截圖，約需 30 秒到 4 分鐘'
    Set-Step 18 '試跑 Demo'
    $run = Test-Demo $id $tmpCover $tmpThumb

    $own = Get-ChildItem -LiteralPath $target -File | Where-Object { $_.Name -match '^cover\.(webp|png|jpe?g)$' } | Select-Object -First 1
    if ($own) {
        Get-ChildItem -LiteralPath $folder -File | Where-Object { $_.Name -match '^(cover|thumb)\.(webp|png|jpe?g)$' } | Remove-Item
        Move-Item -LiteralPath $own.FullName (Join-Path $folder $own.Name.ToLowerInvariant())
        $script:Job.cover = '使用你提供的圖片'
    }
    elseif (Find-Image $folder 'cover') { $script:Job.cover = '沿用現有封面' }
    elseif ($run -and $run.Ready) {
        Copy-Item -LiteralPath $tmpCover (Join-Path $folder 'cover.webp') -Force
        Copy-Item -LiteralPath $tmpThumb (Join-Path $folder 'thumb.webp') -Force
        $script:Job.cover = '已自動截圖'
    }

    Set-NoShot $id
    if ($script:Job.cover) { Say "    封面  $($script:Job.cover)" }
    Set-Step 96 '整理設定'

    $apis = @()
    if ($run) {
        $apis = @($run.Apis)
        $script:Job.apis = $apis
        if ($run.Dialog) { Warn "Demo 跳出錯誤訊息：$(($run.Dialog -split "`n")[0])" }
        if (-not $run.Ready) { Warn 'Demo 沒有載入完成，這次沒有封面。請從大廳開啟確認。' }
        if ($apis.Count) { Say "    API   已設定靜態回應 {}：$($apis -join '、')" }
        if (@($run.Hosts).Count) { Warn "會連線到外部網址：$($run.Hosts -join '、')" }
        if ($run.Token) { Warn 'Console 印出了登入 token。repo 是公開的，發佈前請先從 build 移除。' }
    }
    Update-Info $id $apis
    Update-Site | ForEach-Object { Warn $_ }
    Remove-Item -LiteralPath (Join-Path $Pending "$id.txt") -ErrorAction SilentlyContinue
    $script:Job.size = Get-SizeText $target
    Set-Step 100 '完成'
    Say "    完成  $($script:Job.size)" 'Green'
    Say "    說明文字與標籤：projects/$id/info.json"
}

# ---------- 發佈 ----------
function Publish-Site($ids) {
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Say '  沒有找到 git 指令，請用平常的 Git 工具 commit 並 push。'; return
    }
    $ErrorActionPreference = 'Continue'   # git 會把一般訊息寫到 stderr
    $changes = @(git -C $Root -c core.quotepath=false status --short)
    # 已經 commit 但上次沒有 push 成功的也算
    $ahead = 0
    try { $ahead = [int]"$(git -C $Root rev-list --count '@{u}..HEAD' 2>$null)" } catch { }
    if ($changes.Count -eq 0 -and $ahead -eq 0) { Say '  沒有需要發佈的變更。'; return }
    if ($changes.Count) { Say "  將要發佈的變更（$($changes.Count) 項）：" }
    if ($ahead) { Say "  上次有 $ahead 個 commit 還沒 push，會一起發佈。" }
    $changes | Select-Object -First 25 | ForEach-Object { Say "    $_" }
    $answer = (Read-Host '  現在 commit 並 push 到 GitHub？輸入 Y 發佈，直接按 Enter 則先不發佈')
    $yes = "$answer" -match '^\s*[Yy]\s*$'   # 只有明確輸入 Y 才發佈
    if (-not $yes) { Say '  尚未發佈。確認後自行 commit 並 push 即可。'; return }
    $message = 'Update site'; if ($ids) { $message = "Update demos: $($ids -join ', ')" }
    $global:LASTEXITCODE = 0
    if ($changes.Count) {
        git -C $Root add -A
        if ($LASTEXITCODE -eq 0) { git -C $Root commit -q -m $message }
    }
    if ($LASTEXITCODE -eq 0) { git -C $Root push }
    if ($LASTEXITCODE -eq 0) { Say '  已發佈，幾分鐘後網站會更新。' 'Green' } else { Say '  發佈失敗，請看上方 git 的訊息。' 'Red' }
}

# ---------- 主流程 ----------
Initialize-Folders
$work = Enter-Lock 'Work'
if (-not $work) {
    Say '  另一個視窗正在處理 inbox，等它完成…'
    $work = Enter-Lock 'Work' 900
    if (-not $work) { Say '  等候逾時，請稍後再試。' 'Red'; exit 1 }
}
try { Import-Helper; [HubConsole]::DisableQuickEdit() } catch { }

Say ''
Say "  $SiteName" 'White'
$done = @(); $bad = @(); $shot = @()

function Invoke-Step($name, $dir, [scriptblock]$body) {
    # 執行一個項目。失敗時把還留在 working 的內容移到 failed，不影響其他項目
    Open-Job $name
    $failure = ''
    try { & $body }
    catch {
        $failure = $_.Exception.Message
        if ($failure -match 'denied|being used|拒絕|使用中|處理序') { $failure += ' 檔案可能正被檔案總管、Unity 或防毒軟體使用，請關閉後再試一次。' }
        Say "    失敗  $failure" 'Red'
        if ($dir -and (Test-Path -LiteralPath $dir)) {
            try { Move-Item -LiteralPath $dir (Get-FreePath $Failed $name); Say '    內容已移到 failed，沒有被修改' } catch { Say '    內容留在 working，下次執行會放回 inbox' }
        }
    }
    $id = $script:Job.id
    Close-Job $failure
    if ($failure) { $script:bad += $name } else { $script:done += $id }
}

function Update-Cover($id) {
    # 封面被刪掉時，用現有的 build 重新截圖。不動 build、說明文字與更新日期
    $folder = Join-Path $Projects $id
    $tmpCover = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-cover.webp'
    $tmpThumb = Join-Path ([IO.Path]::GetTempPath()) 'vzhub-thumb.webp'
    Say '    試跑並截圖，約需 30 秒到 4 分鐘'
    Set-Step 18 '試跑 Demo'
    try {
        $run = Test-Demo $id $tmpCover $tmpThumb
        if (-not (Test-Path -LiteralPath (Get-InfoPath $id))) { throw '專案已經移除，不需要截圖。' }
        if (Find-Image $folder 'cover') { $script:Job.cover = '使用你提供的圖片' }   # 截圖期間自己放了圖
        elseif ($run -and $run.Ready) {
            Copy-Item -LiteralPath $tmpThumb (Join-Path $folder 'thumb.webp') -Force
            Copy-Item -LiteralPath $tmpCover (Join-Path $folder 'cover.webp') -Force
            $script:Job.cover = '已重新截圖'
        }
        else { throw 'Demo 沒有載入完成，無法截圖。請從大廳開啟確認，或自己放一張 cover.png。' }
    }
    finally { Set-NoShot $id }
    Update-Site | ForEach-Object { Warn $_ }
    $script:Job.size = Get-SizeText (Join-Path $Demos $id)
    Set-Step 100 '完成'
    Say "    封面  $($script:Job.cover)" 'Green'
}

# 上次中斷時留下的內容：已就位的接著完成，還沒開始的放回 inbox
foreach ($d in @(Get-ChildItem -LiteralPath $Working | Where-Object { $_.Name -ne '_state' })) {
    try {
        if ($d.Name -eq '_unzip') { Remove-Item -LiteralPath $d.FullName -Recurse -Force }
        elseif ($d.Name -like '_old_*') {
            $id = $d.Name.Substring(5)
            if (Test-Path -LiteralPath (Join-Path $Demos $id)) { Move-ToArchive $d.FullName $id } else { Move-Item -LiteralPath $d.FullName (Join-Path $Demos $id) }
        }
        else { Move-Item -LiteralPath $d.FullName (Get-FreePath $Inbox $d.Name); Say "  $($d.Name) 上次沒有處理完，重新處理" }
    }
    catch { Say "  working/$($d.Name) 使用中，這次先略過" 'Yellow' }
}
foreach ($p in @(Get-ChildItem -LiteralPath $Pending -Filter '*.txt' -File)) {
    $id = $p.BaseName
    if (-not (Test-Path -LiteralPath (Join-Path $Demos $id))) { Remove-Item -LiteralPath $p.FullName; continue }
    Say ''
    Say "  接續上次未完成的 $id" 'Green'
    $title = [IO.File]::ReadAllText($p.FullName)
    Invoke-Step $id '' { $script:Job.id = $id; $script:Job.verb = '接續完成'; Complete-Demo $id $title }
    Remove-Item -LiteralPath $p.FullName -ErrorAction SilentlyContinue
}

function Invoke-Box($box, $name) {
    # $box 在 working 裡，可能包了好幾層，也可能有好幾個 build
    $builds = @(Find-Builds $box 3)
    if (-not $builds.Count) {
        Invoke-Step $name $box { throw '找不到 index.html 與 Build/*.loader.js，看起來不是 Unity WebGL 輸出。' }
        return
    }
    foreach ($b in $builds) {
        # 只有一個 build 時用最外層資料夾的名稱
        $n = $(if ($builds.Count -eq 1) { $name } else { Split-Path $b -Leaf })
        Invoke-Step $n $b { Add-Demo $b $n }
    }
    if (Test-Path -LiteralPath $box) {   # build 已移走，剩下外層資料夾
        if (@(Get-ChildItem -LiteralPath $box -Recurse -File).Count) { Move-Item -LiteralPath $box (Get-FreePath $Processed $name) }
        else { Remove-Item -LiteralPath $box -Recurse -Force }
    }
}

# 沒有包資料夾、直接把 build 內容丟進 inbox 的情況
if (Test-Build $Inbox) {
    $n = ConvertTo-Id (Get-ProductName $Inbox)
    if (-not $n) { $n = 'Demo_{0:MMdd-HHmm}' -f (Get-Date) }
    $box = Get-FreePath $Working $n
    $loose = @(Get-InboxItems | Where-Object { $_.Name -in 'Build', 'TemplateData', 'StreamingAssets' -or (-not $_.PSIsContainer -and $_.Extension -ne '.zip') })
    [void](New-Item -ItemType Directory $box)
    $loose | Move-Item -Destination $box
    Invoke-Box $box $n
}

$items = @(Get-InboxItems)
foreach ($item in $items) {
    $n = $item.Name
    if ($item.PSIsContainer) {
        if ($Auto -and -not @(Find-Builds $item.FullName 3).Count) { continue }   # 可能還在輸出或複製，先不動
        $box = Join-Path $Working $n
        try { Move-Item -LiteralPath $item.FullName $box }
        catch { $why = $_.Exception.Message; Invoke-Step $n '' { throw $why }; continue }   # 使用中：留在 inbox
        Invoke-Box $box $n
    }
    elseif ($item.Extension -eq '.zip') {
        $n = $item.BaseName
        Say "  解壓縮 $($item.Name)"
        $tmp = Join-Path $Working '_unzip'
        try {
            if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force }
            Expand-Archive -LiteralPath $item.FullName -DestinationPath $tmp
        }
        catch { $why = "無法解壓縮 $($item.Name)：$($_.Exception.Message)"; Invoke-Step $item.Name $item.FullName { throw $why }; continue }
        # 同名 zip 只留最新的
        Move-Item -LiteralPath $item.FullName (Join-Path $Processed $item.Name) -Force
        $box = Join-Path $Working $n
        Move-Item -LiteralPath $tmp $box
        Invoke-Box $box $n
    }
}

# 封面被刪掉的 Demo 重新截圖。手動執行 process_now.bat 時，上次失敗的也會再試
foreach ($id in @(Get-MissingCovers -Retry:(-not $Auto -and -not $Publish))) {
    Say ''
    Say "  重新截圖  $id" 'Green'
    Invoke-Step $id '' { $script:Job.id = $id; $script:Job.verb = '重新截圖'; Update-Cover $id }
    if ($done -contains $id) { $shot += $id }
}

Say ''
$problems = @(Update-Site)
$problems | ForEach-Object { Say "  $_" 'Red' }
foreach ($d in @(Get-ChildItem -LiteralPath $Demos -Directory -ErrorAction SilentlyContinue)) {
    if (-not (Test-Path -LiteralPath (Get-InfoPath $d.Name))) { Say "  demos/$($d.Name) 沒有對應的 projects 資料夾，不會顯示。要加入請移到 inbox，不需要就刪除。" 'Yellow' }
}
if ($done.Count) { Say "  完成 $($done.Count) 個。說明文字與標籤請編輯 projects 裡各專案的 info.json。" 'White' }
elseif (-not $bad.Count) { Say '  inbox 裡沒有新的 build。' }
if ($Publish -and $problems.Count) { Say '  請先修正上面的問題再發佈。' 'Red' }
elseif ($Publish) { Say ''; Publish-Site $done }
elseif ($done.Count) { Say '  確認後雙擊 publish.bat 發佈到網站。' }

Exit-Lock $work
if ($Auto -and ($done.Count -or $bad.Count)) {
    $text = "$($done -join '、') 已加入大廳。確認後雙擊 publish.bat 發佈。"
    if ($shot.Count -and $shot.Count -eq $done.Count) { $text = "$($shot -join '、') 已重新截圖。確認後雙擊 publish.bat 發佈。" }
    if ($bad.Count) { $text = "$($bad -join '、') 處理失敗，原因請看 reports 裡的報告。" }
    try { & (Join-Path $PSScriptRoot 'notify.ps1') $text } catch { }
}
Say ''
if ($bad.Count) { exit 1 }
