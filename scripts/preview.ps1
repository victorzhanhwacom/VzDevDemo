# 在本機預覽大廳與 Demo → preview.bat
. (Join-Path $PSScriptRoot 'common.ps1')
Initialize-Folders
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
