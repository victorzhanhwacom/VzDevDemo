# 啟動自動偵測，並設定成登入 Windows 時自動執行（只影響目前使用者，不需要系統管理員）。
. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Folders
# 已在執行的話請它做完手上的工作再結束，讓新版本接手
[IO.File]::WriteAllText($StopFile, '')
$free = Enter-Lock 'Watcher' 2
if (-not $free) { Say '  等待目前的工作完成…'; $free = Enter-Lock 'Watcher' 300 }
if (-not $free) { Say '  自動偵測仍在處理 build，請稍後再試。' 'Red'; exit 1 }
Exit-Lock $free
Remove-Item -LiteralPath $StopFile -ErrorAction SilentlyContinue
if ($env:APPDATA) {
    $startup = [Environment]::GetFolderPath('Startup')
    Remove-Item -LiteralPath (Join-Path $startup "VzHub Inbox - $SiteName.lnk") -ErrorAction SilentlyContinue   # 舊版的捷徑
    $c = Get-HiddenCommand 'watcher.ps1'
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $startup "$SiteName Watcher.lnk"))
    $link.TargetPath = $c.File; $link.Arguments = $c.Line; $link.WorkingDirectory = $Root; $link.WindowStyle = 7
    $link.Description = "$SiteName watcher"
    $link.Save()
}
Start-Hidden 'watcher.ps1'
Say ''
Say '  已啟用自動偵測，登入 Windows 時會自動啟動。' 'Green'
Say "  把 Unity WebGL build 放進  $Inbox"
Say '  處理時會自動跳出進度視窗，也可以雙擊 show_progress.bat 打開。'
Say ''
