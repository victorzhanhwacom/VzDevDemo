# 持續偵測 inbox，自動處理新的 build；同時彙整 projects/ 的修改並提供本機預覽。
# 由 install.bat 設定成登入 Windows 時自動執行，沒有視窗。進度請看 show_progress.bat。
param([string]$Browser)
. (Join-Path $PSScriptRoot 'common.ps1')

Initialize-Folders
$only = Enter-Lock 'Watcher'
if (-not $only) { Write-Host '自動偵測已經在執行。'; exit }

function Get-Snapshot {
    # 有可處理的 build 才回傳內容指紋；檔案還在複製時回傳 busy
    $items = @(Get-InboxItems)
    $ok = (Test-Build $Inbox) -or @($items | Where-Object { $_.Extension -eq '.zip' -and -not $_.PSIsContainer }).Count -gt 0
    if (-not $ok) { foreach ($d in $items) { if ($d.PSIsContainer -and @(Find-Builds $d.FullName 3).Count) { $ok = $true; break } } }
    if (-not $ok) { return '' }
    $files = @($items | ForEach-Object { if ($_.PSIsContainer) { Get-ChildItem -LiteralPath $_.FullName -Recurse -File } else { $_ } })
    foreach ($f in $files) { try { [IO.File]::Open($f.FullName, 'Open', 'Read', 'Read').Dispose() } catch { return 'busy' } }
    '{0}|{1}|{2}' -f $files.Count, ($files | Measure-Object Length -Sum).Sum, (($files | ForEach-Object { $_.LastWriteTimeUtc.Ticks } | Measure-Object -Maximum).Maximum)
}

$server = $null; $triedPort = 0
function Sync-Preview {
    # 常駐預覽服務。settings.json 改了埠號就換到新的
    $port = Get-PreviewPort
    if ($script:server -and $script:server.Port -eq $port) { return }
    if (-not $script:server -and (Test-Preview (Get-PreviewUrl))) { return }   # preview.bat 正在提供
    if ($script:server) { $script:server.Dispose(); $script:server = $null }
    try {
        Import-Helper
        $script:server = New-Object HubServer $Root, (Get-SitePrefix), $port
        $script:server.AnswerApis = $false
        Say "預覽網址  $(Get-PreviewUrl)" 'Green'
    }
    catch { if ($script:triedPort -ne $port) { Warn "連接埠 $port 已被其他程式使用，暫時無法預覽。請在 settings.json 改成別的 previewPort。" } }
    $script:triedPort = $port
}

$exe = (Get-Process -Id $PID).Path
$worker = Join-Path $PSScriptRoot 'add-demos.ps1'
$codeTime = { (Get-ChildItem -LiteralPath $PSScriptRoot -File | Measure-Object LastWriteTimeUtc -Maximum).Maximum }
$loaded = & $codeTime
$watcher = New-Watcher
$tried = ''; $lastProblem = ''; $reload = $false
$leftover = @(Get-ChildItem -LiteralPath $Working | Where-Object { $_.Name -ne '_state' }).Count -gt 0   # 上次中斷留下的內容
Say "自動偵測啟動（$Root）"
try {
    while (-not (Test-Path -LiteralPath $StopFile)) {
        $code = & $codeTime
        if ($code -ne $loaded) {
            # 工具本身更新了：等檔案寫完，語法正確才換成新版
            Start-Sleep -Seconds 3
            if ((& $codeTime) -ne $code) { continue }
            $loaded = $code
            if (Test-Scripts) { Say '工具已更新，重新啟動'; $reload = $true; break }
            Say '新版腳本有語法錯誤，繼續使用目前的版本' 'Yellow'
        }
        $now = ''
        try { $now = Get-Snapshot } catch { $now = 'busy' }
        Sync-Preview
        # projects/ 有修改就重新彙整
        $problem = ''
        try { $problem = (Update-Site) -join "`n" } catch { }
        if ($problem -and $problem -ne $lastProblem) { Warn $problem }
        $lastProblem = $problem
        $resume = $leftover -or @(Get-ChildItem -LiteralPath $Pending -File).Count -gt 0
        # 封面被刪掉：稍等一下再確認，可能是正要換成自己的圖
        if (-not $resume -and @(Get-MissingCovers).Count) {
            Start-Sleep -Seconds 3
            $resume = @(Get-MissingCovers).Count -gt 0
        }
        # 連續兩次檢查都沒有變化，才算複製完成；處理失敗的同一批內容不會一直重試
        if ($now -and $now -ne $tried) {
            Start-Sleep -Seconds 6
            $again = 'busy'
            try { $again = Get-Snapshot } catch { }
            if ($again -ne $now -or $now -eq 'busy') { continue }
        }
        if ($resume -or ($now -and $now -ne $tried)) {
            $opts = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $worker, '-Auto')
            if ($Browser) { $opts += '-Browser', $Browser }
            & $exe $opts
            $leftover = $false
            $tried = ''
            try { $tried = Get-Snapshot } catch { }
            if (@(Get-ChildItem -LiteralPath $Pending -File).Count) { Start-Sleep -Seconds 30 }
            continue
        }
        Wait-Change $watcher 60
    }
}
catch { Say "自動偵測發生錯誤：$($_.Exception.Message)" 'Red'; throw }
finally {
    if ($server) { $server.Dispose() }
    Say '自動偵測停止'
    Exit-Lock $only
}
if ($reload) { Start-Hidden 'watcher.ps1' }
