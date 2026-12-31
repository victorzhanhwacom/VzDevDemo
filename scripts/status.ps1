# 進度視窗。只讀取檔案，關閉它不會影響處理。
#   status.ps1          開啟視窗（已經開著時會移到最上層）
#   status.ps1 -Print   用文字印出目前狀態後結束
param([switch]$Print)
. (Join-Path $PSScriptRoot 'common.ps1')
$Self = $MyInvocation.MyCommand.Path

function Read-Job {
    # 與寫入端共用檔案；剛好讀到一半時沿用上一次的內容
    try {
        $fs = New-Object IO.FileStream($ProgressFile, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try { $t = (New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8)).ReadToEnd() } finally { $fs.Dispose() }
        $j = ConvertFrom-Json $t
        if ($j.name) { $script:lastJob = $j }
    } catch { }
    $script:lastJob
}

function Format-Span([TimeSpan]$t) {
    if ($t.TotalMinutes -ge 1) { return '{0} 分 {1:00} 秒' -f [int][Math]::Floor($t.TotalMinutes), $t.Seconds }
    '{0} 秒' -f [Math]::Max(0, $t.Seconds)
}

function Get-LastSeconds($id) {
    # 同一個 Demo 上次花的時間；總表有變動才重讀
    $f = Get-Item -LiteralPath (Join-Path $Reports '總表.csv') -ErrorAction SilentlyContinue
    if (-not $f -or -not $id) { return 0 }
    if ($script:csvTime -ne $f.LastWriteTimeUtc) {
        try { $script:csv = @(Import-Csv -LiteralPath $f.FullName -Encoding UTF8); $script:csvTime = $f.LastWriteTimeUtc } catch { return 0 }
    }
    $rows = @($script:csv | Where-Object { $_.Demo -eq $id -and $_.'結果' -ne '失敗' })
    if ($rows.Count) { return [int]$rows[-1].'耗時(秒)' }
    0
}

function Get-Unpublished {
    # 還沒發佈的變更數。每 20 秒最多查一次，不取得 git 的鎖
    if ($script:gitAt -and ((Get-Date) - $script:gitAt).TotalSeconds -lt 20) { return $script:gitCount }
    $script:gitAt = Get-Date; $script:gitCount = 0
    if (Get-Command git -ErrorAction SilentlyContinue) {
        $ErrorActionPreference = 'Continue'
        try {
            $l = @(git --no-optional-locks -C $Root status --porcelain -b 2>$null)
            if ($l.Count) { $script:gitCount = $l.Count - 1; if ($l[0] -match 'ahead (\d+)') { $script:gitCount += [int]$Matches[1] } }
        } catch { }
    }
    $script:gitCount
}

function Get-View {
    $v = @{ mode = 'idle'; head = '待命中'; name = ''; step = '把 Unity WebGL build 放進 inbox 就會開始'; pct = 0; time = ''; queue = ''; report = ''
        noteHead = ''; noteList = ''; pubHead = ''; pubList = ''; have = '' }
    $j = Read-Job
    $alive = Test-Lock 'Watcher'
    $busy = Test-Lock 'Work'
    $wait = @(Get-InboxItems | ForEach-Object { $_.Name })
    $rep = Get-ChildItem -LiteralPath $Reports -Filter '*.md' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime | Select-Object -Last 1
    if ($rep) { $v.report = $rep.FullName }
    if ($wait.Count) {
        $v.queue = 'inbox 裡有 {0} 份：{1}' -f $wait.Count, (@($wait | Select-Object -First 3) -join '、')
        if ($wait.Count -gt 3) { $v.queue += ' …' }
    }
    if ($busy) {
        $v.mode = 'busy'; $v.head = '處理中'; $v.step = '準備中'
        if ($j -and $j.state -eq 'busy') {
            if ($j.verb) { $v.head = "$($j.verb)中" }
            $v.name = $(if ($j.id) { $j.id } else { $j.name }); $v.step = $j.step; $v.pct = [int]$j.pct
            try { $v.time = '已執行 ' + (Format-Span ((Get-Date) - [datetime]::ParseExact($j.start, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture))) } catch { }
            $last = Get-LastSeconds $j.id
            if ($last) { $v.time += '（上次共 {0}）' -f (Format-Span ([TimeSpan]::FromSeconds($last))) }
        }
        return $v
    }
    $demoCount = @(Get-ChildItem -LiteralPath $Projects -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path -LiteralPath (Join-Path (Join-Path $Demos $_.Name) 'index.html') }).Count
    $v.have = "大廳目前有 $demoCount 個 Demo"
    $n = Get-Unpublished
    if ($n) { $v.pubHead = '有變更還沒發佈到網站'; $v.pubList = '在本機確認沒問題後，按「發佈」或雙擊 publish.bat' }
    if ($j -and $j.state -eq 'busy') {
        $v.mode = 'stop'; $v.head = '上次處理被中斷'; $v.name = $j.name
        $v.step = $(if ($alive) { '會自動接續，不需要重新放檔案' } else { '雙擊 install.bat 或 process_now.bat 就會接續，不需要重新放檔案' })
        return $v
    }
    if (-not $alive) {
        $recent = $false
        try { $recent = $j -and ((Get-Date) - [datetime]::ParseExact($j.end, 'yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)).TotalMinutes -lt 10 } catch { }
        if (-not $recent) { $v.mode = 'stop'; $v.head = '自動偵測沒有執行'; $v.step = '請雙擊 install.bat 重新啟動'; return $v }
        $v.queue = '自動偵測沒有執行，要啟用請雙擊 install.bat'   # 手動處理完仍顯示結果
    }
    elseif ($wait.Count -and -not ($j -and $j.state -eq 'fail' -and $wait -contains $j.name)) {
        $v.head = '等待檔案就緒'; $v.name = $wait[0]; $v.step = '複製完成後會自動開始。一直沒有開始的話，內容可能不是 Unity WebGL 輸出'
        return $v
    }
    if ($j) {
        $v.name = $(if ($j.id) { $j.id } else { $j.name })
        $v.time = '完成時間 {0}，共 {1}' -f $j.end.Substring(5, 11), (Format-Span ([TimeSpan]::FromSeconds([int]$j.seconds)))
        $notes = @($j.notes | Where-Object { $_ })
        $also = @($j.failed | Where-Object { $_ })
        if ($also.Count) { $notes = @("同一批有 $($also.Count) 個處理失敗，已移到 failed：$($also -join '、')") + $notes }
        if ($j.state -eq 'fail') { $v.mode = 'fail'; $v.head = '處理失敗'; $v.step = $j.error }
        else {
            $v.mode = 'done'; $v.head = "$($j.verb)完成"; $v.pct = 100
            $v.step = '大小 ' + $(if ($j.before) { "$($j.before) → " }) + $j.size + $(if ($j.cover) { "，封面$($j.cover)" })
        }
        if ($notes.Count) {
            $v.noteHead = '{0} 項提醒' -f $notes.Count
            $v.noteList = (@($notes | Select-Object -First 4 | ForEach-Object { [string][char]0x2022 + ' ' + $_ }) -join "`n")
            if ($notes.Count -gt 4) { $v.noteList += "`n… 其餘請看報告" }
        }
    }
    $v
}

if ($Print) { $v = Get-View; foreach ($k in 'mode', 'head', 'name', 'step', 'pct', 'time', 'queue', 'report', 'noteHead', 'noteList', 'pubHead', 'pubList', 'have') { '{0}: {1}' -f $k, $v[$k] }; exit 0 }

function Write-StatusLog([string]$t) {
    try { [IO.File]::AppendAllText((Join-Path $Logs 'status.log'), ('[{0:yyyy-MM-dd HH:mm:ss}] {1}' -f (Get-Date), $t) + "`r`n", $Utf8) } catch { }
}

Initialize-Folders
$first = $false
$one = New-Object Threading.Mutex($true, (Get-LockName 'Status'), [ref]$first)
$front = New-Object Threading.EventWaitHandle($false, [Threading.EventResetMode]::AutoReset, (Get-LockName 'StatusFront'))
if (-not $first) { [void]$front.Set(); exit 0 }

try {
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    [xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="VzDevDemo" Width="440" SizeToContent="Height" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="CanMinimize" Topmost="True" ShowActivated="False" WindowStartupLocation="Manual"
        FontFamily="Segoe UI, Microsoft JhengHei UI" UseLayoutRounding="True" TextOptions.TextFormattingMode="Display">
  <Window.TaskbarItemInfo><TaskbarItemInfo/></Window.TaskbarItemInfo>
  <Window.Resources>
    <Style TargetType="Button">
      <Setter Property="Foreground" Value="#A1A1A6"/><Setter Property="Background" Value="Transparent"/>
      <Setter Property="Cursor" Value="Hand"/><Setter Property="FontSize" Value="12"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="b" Background="{TemplateBinding Background}" CornerRadius="7" Padding="{TemplateBinding Padding}">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
          <ControlTemplate.Triggers><Trigger Property="IsMouseOver" Value="True">
            <Setter TargetName="b" Property="Background" Value="#33FFFFFF"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger></ControlTemplate.Triggers>
        </ControlTemplate></Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Border x:Name="Card" Margin="14" CornerRadius="16" Background="#F5141416" BorderBrush="#26FFFFFF" BorderThickness="1">
    <Border.Effect><DropShadowEffect BlurRadius="18" ShadowDepth="3" Opacity="0.5"/></Border.Effect>
    <StackPanel Margin="20,14,14,16">
      <DockPanel LastChildFill="True">
        <Button x:Name="Close" DockPanel.Dock="Right" Width="28" Height="28" Content="&#x2715;" ToolTip="關閉視窗（不影響處理）"/>
        <Button x:Name="Min" DockPanel.Dock="Right" Width="28" Height="28" Content="&#x2013;" ToolTip="縮到工作列"/>
        <TextBlock x:Name="Site" Foreground="#86868B" FontSize="12" VerticalAlignment="Center"/>
      </DockPanel>
      <DockPanel Margin="0,8,6,0">
        <Ellipse x:Name="Dot" Width="10" Height="10" Fill="#76B900" VerticalAlignment="Center" Margin="0,2,10,0"/>
        <TextBlock x:Name="Pct" DockPanel.Dock="Right" Foreground="#F5F5F7" FontSize="20" FontWeight="SemiBold" VerticalAlignment="Center"/>
        <TextBlock x:Name="Head" Foreground="#F5F5F7" FontSize="20" FontWeight="SemiBold" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
      </DockPanel>
      <TextBlock x:Name="File" Foreground="#D2D2D7" FontSize="13" Margin="0,8,6,0" TextTrimming="CharacterEllipsis"/>
      <Grid x:Name="Track" Height="6" Margin="0,12,6,0">
        <Border CornerRadius="3" Background="#26FFFFFF"/>
        <Border x:Name="Bar" CornerRadius="3" Background="#76B900" HorizontalAlignment="Left" Width="0"/>
      </Grid>
      <DockPanel Margin="0,12,6,0">
        <TextBlock x:Name="Step" Foreground="#F5F5F7" FontSize="13" TextWrapping="Wrap" MaxHeight="56" TextTrimming="CharacterEllipsis"/>
      </DockPanel>
      <TextBlock x:Name="Time" Foreground="#86868B" FontSize="12" Margin="0,4,6,0"/>
      <Border x:Name="NoteBox" Background="#24FF9F0A" BorderBrush="#66FF9F0A" BorderThickness="1" CornerRadius="10" Padding="12,9" Margin="0,12,6,0">
        <StackPanel>
          <TextBlock x:Name="NoteHead" Foreground="#FFB340" FontSize="14" FontWeight="SemiBold" TextWrapping="Wrap"/>
          <TextBlock x:Name="NoteList" Foreground="#F5F5F7" FontSize="12" LineHeight="19" Margin="0,5,0,0" TextWrapping="Wrap"/>
        </StackPanel></Border>
      <Border x:Name="PubBox" Background="#1F64D2FF" BorderBrush="#5964D2FF" BorderThickness="1" CornerRadius="10" Padding="12,9" Margin="0,12,6,0">
        <StackPanel>
          <TextBlock x:Name="PubHead" Foreground="#64D2FF" FontSize="14" FontWeight="SemiBold" TextWrapping="Wrap"/>
          <TextBlock x:Name="PubList" Foreground="#F5F5F7" FontSize="12" LineHeight="19" Margin="0,5,0,0" TextWrapping="Wrap"/>
        </StackPanel></Border>
      <TextBlock x:Name="Have" Foreground="#A1A1A6" FontSize="12" Margin="0,10,6,0" TextWrapping="Wrap"/>
      <TextBlock x:Name="Queue" Foreground="#86868B" FontSize="12" Margin="0,4,6,0" TextWrapping="Wrap"/>
      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,12,6,0">
        <Button x:Name="Preview" Content="預覽大廳" Background="#1FFFFFFF" Padding="12,5" Margin="0,0,8,0"/>
        <Button x:Name="Publish" Content="發佈" Background="#1FFFFFFF" Padding="12,5" Margin="0,0,8,0"/>
        <Button x:Name="Report" Content="最新報告" Background="#1FFFFFFF" Padding="12,5" Margin="0,0,8,0"/>
        <Button x:Name="Folder" Content="開啟資料夾" Background="#1FFFFFFF" Padding="12,5"/>
      </StackPanel>
    </StackPanel>
  </Border>
</Window>
'@
    $w = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
    $ui = @{}
    foreach ($n in 'Site', 'Close', 'Min', 'Dot', 'Pct', 'Head', 'File', 'Track', 'Bar', 'Step', 'Time', 'Queue', 'Preview', 'Publish', 'Report', 'Folder', 'NoteBox', 'NoteHead', 'NoteList', 'PubBox', 'PubHead', 'PubList', 'Have') { $ui[$n] = $w.FindName($n) }
    $ui.Site.Text = $SiteName
    $brush = @{}
    foreach ($c in @{ busy = '#76B900'; done = '#76B900'; idle = '#86868B'; fail = '#FF453A'; stop = '#FF9F0A' }.GetEnumerator()) {
        $brush[$c.Key] = (New-Object Windows.Media.BrushConverter).ConvertFromString($c.Value)
    }
    $script:view = $null
    $script:selfTime = (Get-Item -LiteralPath $Self).LastWriteTimeUtc
    $script:reload = $false

    function Set-Text($block, [string]$t) { $block.Text = $t; $block.Visibility = $(if ($t) { 'Visible' } else { 'Collapsed' }) }

    function Update-Window {
        $v = Get-View
        $script:view = $v
        $busy = $v.mode -eq 'busy'
        $ui.Dot.Fill = $brush[$v.mode]
        $ui.Dot.Opacity = $(if ($busy -and ((Get-Date).Second % 2)) { 0.35 } else { 1 })   # 處理中會閃爍
        $ui.Head.Text = $v.head
        $ui.Pct.Text = $(if ($busy) { '{0:0}%' -f $v.pct } else { '' })
        Set-Text $ui.File $v.name; Set-Text $ui.Step $v.step; Set-Text $ui.Time $v.time; Set-Text $ui.Queue $v.queue; Set-Text $ui.Have $v.have
        $ui.NoteHead.Text = $v.noteHead; $ui.NoteList.Text = $v.noteList
        $ui.NoteBox.Visibility = $(if ($v.noteHead) { 'Visible' } else { 'Collapsed' })
        $ui.PubHead.Text = $v.pubHead; $ui.PubList.Text = $v.pubList
        $ui.PubBox.Visibility = $(if ($v.pubHead) { 'Visible' } else { 'Collapsed' })
        $ui.Publish.Visibility = $ui.PubBox.Visibility
        $ui.Bar.Background = $brush[$v.mode]
        $ui.Bar.Width = [Math]::Max(0, $ui.Track.ActualWidth * $v.pct / 100)
        $ui.Report.IsEnabled = [bool]$v.report
        $w.TaskbarItemInfo.ProgressState = $(if ($busy) { 'Normal' } elseif ($v.mode -in 'fail', 'stop') { 'Error' } else { 'None' })
        $w.TaskbarItemInfo.ProgressValue = $(if ($v.mode -in 'fail', 'stop') { 1 } else { $v.pct / 100 })
        $w.Title = $(if ($busy) { '{0:0}% {1}' -f $v.pct, $v.name } else { "$SiteName $($v.head)" })
    }

    function Save-Picture {   # 有 working/_state/shot 這個空檔案時，把視窗存成 logs/status.png（除錯用）
        $flag = Join-Path $State 'shot'
        if (-not (Test-Path -LiteralPath $flag)) { return }
        $b = New-Object Windows.Media.Imaging.RenderTargetBitmap ([int]($w.ActualWidth * 2)), ([int]($w.ActualHeight * 2)), 192, 192, ([Windows.Media.PixelFormats]::Pbgra32)
        $b.Render($w)
        $e = New-Object Windows.Media.Imaging.PngBitmapEncoder
        $e.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($b))
        $fs = [IO.File]::Create((Join-Path $Logs 'status.png'))
        try { $e.Save($fs) } finally { $fs.Dispose() }
        Remove-Item -LiteralPath $flag -Force
    }

    function Set-Corner {
        # DcimModelBuilder / DcimModelReplacer 的視窗也在右下角，開著時往左排
        $a = [Windows.SystemParameters]::WorkArea
        $others = 0
        foreach ($n in 'Local\DcimModelBuilderStatus', 'Local\DcimModelReplacerStatus') {
            $m = $null
            try { if ([Threading.Mutex]::TryOpenExisting($n, [ref]$m)) { $others++ } } catch { }
            if ($m) { $m.Dispose() }
        }
        $w.Left = [Math]::Max($a.Left, $a.Right - $w.ActualWidth - 6 - $others * ($w.ActualWidth - 14))
        $w.Top = $a.Bottom - $w.ActualHeight - 6
    }

    $script:moved = $false
    $w.Add_Loaded({ Update-Window; $w.UpdateLayout(); Set-Corner; Update-Window })
    $w.Add_SizeChanged({ if (-not $script:moved) { Set-Corner } })
    $w.Add_MouseLeftButtonDown({ $x = $w.Left; $y = $w.Top; try { $w.DragMove() } catch { }; if ($w.Left -ne $x -or $w.Top -ne $y) { $script:moved = $true } })
    $ui.Close.Add_Click({ $w.Close() })
    $ui.Min.Add_Click({ $w.WindowState = 'Minimized' })
    $ui.Preview.Add_Click({ if (Test-Lock 'Watcher') { Start-Process (Get-PreviewUrl) } else { Start-Process -FilePath (Join-Path $Root 'preview.bat') } })
    $ui.Publish.Add_Click({ $script:gitAt = $null; Start-Process -FilePath (Join-Path $Root 'publish.bat') })
    $ui.Report.Add_Click({ try { Start-Process -FilePath $script:view.report } catch { Start-Process -FilePath explorer.exe -ArgumentList "`"$Reports`"" } })
    $ui.Folder.Add_Click({ Start-Process -FilePath explorer.exe -ArgumentList "`"$Root`"" })
    $timer = New-Object Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromSeconds(1)
    $script:err = ''
    $timer.Add_Tick({
        try {
            if ($front.WaitOne(0)) { $w.WindowState = 'Normal'; [void]$w.Activate() }
            Update-Window
            if (-not $script:moved) { Set-Corner }
            Save-Picture
            $now = (Get-Item -LiteralPath $Self).LastWriteTimeUtc
            if ($now -ne $script:selfTime) {   # 工具更新了：語法正確就換成新版
                $script:selfTime = $now
                if (Test-Scripts) { $script:reload = $true; $w.Close() }
            }
        } catch { if ($script:err -ne "$_") { $script:err = "$_"; Write-StatusLog "錯誤：$_" } }   # 檔案正在搬移時，下一秒再試
    })
    $timer.Start()
    Write-StatusLog '視窗已開啟'
    [void]$w.ShowDialog()
    $timer.Stop()
} catch {
    Write-StatusLog "無法顯示視窗：$_"
} finally {
    try { $one.ReleaseMutex() } catch { }
    $one.Dispose(); $front.Dispose()
}
if ($script:reload) { Start-Hidden 'status.ps1' '-STA' }
