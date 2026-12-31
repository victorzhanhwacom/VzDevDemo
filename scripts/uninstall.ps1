# 停用自動偵測並移除登入時的自動啟動。檔案都保留。
. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Folders
if ($env:APPDATA) {
    $startup = [Environment]::GetFolderPath('Startup')
    foreach ($f in "$SiteName Watcher.lnk", "VzHub Inbox - $SiteName.lnk") { Remove-Item -LiteralPath (Join-Path $startup $f) -ErrorAction SilentlyContinue }
}
[IO.File]::WriteAllText($StopFile, '')   # 手上的工作做完就會結束
Say ''
Say '  已停用自動偵測，檔案都保留。' 'Green'
Say ''
