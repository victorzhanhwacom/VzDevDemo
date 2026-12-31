# 顯示 Windows 通知
param([string]$Text)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$tip = New-Object System.Windows.Forms.NotifyIcon
$tip.Icon = [System.Drawing.SystemIcons]::Information
$tip.Visible = $true
$tip.ShowBalloonTip(6000, 'VzDevDemo', $Text, 'Info')
Start-Sleep -Seconds 6
$tip.Dispose()
