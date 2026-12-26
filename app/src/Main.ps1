# 蒙泰批量排版：界面和主流程。由 app\start.ps1 启动（需要 STA）。
$ErrorActionPreference = 'Stop'
# Own taskbar button with our icon (otherwise Windows groups the window under PowerShell).
Add-Type -Namespace MtApp -Name Shell -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);'
[void][MtApp.Shell]::SetCurrentProcessExplicitAppUserModelID('MARKYangL.MengtaiBatchLayout')
. (Join-Path $PSScriptRoot 'Win32.ps1')
. (Join-Path $PSScriptRoot 'Ocr.ps1')
. (Join-Path $PSScriptRoot 'DragDrop.ps1')
. (Join-Path $PSScriptRoot 'TitleParse.ps1')
. (Join-Path $PSScriptRoot 'ImageCheck.ps1')
. (Join-Path $PSScriptRoot 'Locate.ps1')
. (Join-Path $PSScriptRoot 'Scan.ps1')
. (Join-Path $PSScriptRoot 'Driver.ps1')
. (Join-Path $PSScriptRoot 'Steps.ps1')
. (Join-Path $PSScriptRoot 'DtpNames.ps1')
. (Join-Path $PSScriptRoot 'Dtp.ps1')
. (Join-Path $PSScriptRoot 'UiKit.ps1')
. (Join-Path $PSScriptRoot 'Update.ps1')
. (Join-Path $PSScriptRoot 'PrintFolder.ps1')

[System.Windows.Forms.Application]::EnableVisualStyles()
$script:Folders = @()
$script:GroupDir = $null
$script:Running = $false
$script:Busy = $false   # from the press of the start button until the last file is saved

$statusText = @{ ok = '正常'; warn = '有残留图片'; error = '缺 PSD'; empty = '没有 PSD'; nonumber = '无编号' }

# ---------- look: Apple-like, light grey window, white rounded panels, blue actions ----------
$ink = [MtUi]::Text
$paper = [MtUi]::Card
$grey = [MtUi]::Secondary
$rule = [MtUi]::Separator
$warnInk = [MtUi]::Orange
$errInk = [MtUi]::Red
$uiFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.75)
$boldFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.75, [System.Drawing.FontStyle]::Bold)
$titleFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 17, [System.Drawing.FontStyle]::Bold)
$smallFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)

function New-FlatButton([string]$text, [bool]$primary) {
    $b = New-Object MtButton
    $b.Text = $text; $b.Primary = $primary; $b.Font = $(if ($primary) { $boldFont } else { $uiFont })
    return $b
}
function New-TextLink([string]$text) {
    $l = New-Object System.Windows.Forms.LinkLabel
    $l.Text = $text; $l.AutoSize = $true; $l.LinkColor = [MtUi]::Blue; $l.ActiveLinkColor = [MtUi]::BluePressed
    $l.LinkBehavior = 'HoverUnderline'; $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}
function New-Text([string]$text, $font, $color) {
    $l = New-Object System.Windows.Forms.Label
    $l.Text = $text; $l.AutoSize = $true; $l.Font = $font; $l.ForeColor = $color; $l.BackColor = [System.Drawing.Color]::Transparent
    return $l
}

$version = ''
$verFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'version.txt'
if (Test-Path -LiteralPath $verFile) { $version = (Get-Content -LiteralPath $verFile -Raw).Trim() }
$script:AppVersion = $version

$form = New-Object System.Windows.Forms.Form
$form.Text = '蒙泰批量排版'
$form.Size = New-Object System.Drawing.Size(1040, 720)
$form.MinimumSize = New-Object System.Drawing.Size(860, 560)
$form.StartPosition = 'CenterScreen'
$form.Font = $uiFont; $form.BackColor = [MtUi]::Bg; $form.ForeColor = $ink
$iconPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'app.ico'
if (Test-Path -LiteralPath $iconPath) { try { $form.Icon = New-Object System.Drawing.Icon $iconPath } catch { } }

# Header
$lblDir = New-Text '蒙泰批量排版' $titleFont $ink; $lblDir.Location = '26,22'
$txtDir = New-Text '' $smallFont $grey; $txtDir.AutoSize = $false; $txtDir.Location = '28,60'
$txtDir.Size = New-Object System.Drawing.Size(640, 20); $txtDir.AutoEllipsis = $true; $txtDir.Anchor = 'Top,Left,Right'
$btnPick = New-FlatButton '选择文件夹' $false; $btnPick.Width = 108; $btnPick.Location = '710,26'; $btnPick.Anchor = 'Top,Right'
$btnRefresh = New-FlatButton '刷新' $false; $btnRefresh.Width = 72; $btnRefresh.Location = '826,26'; $btnRefresh.Anchor = 'Top,Right'
$btnSettings = New-FlatButton '设置' $false; $btnSettings.Width = 72; $btnSettings.Location = '906,26'; $btnSettings.Anchor = 'Top,Right'
$lnkNew = New-TextLink '有新版，点这里更新'; $lnkNew.Font = $smallFont; $lnkNew.Location = '768,62'; $lnkNew.Anchor = 'Top,Right'; $lnkNew.Visible = $false
$lblVer = New-Text $version $smallFont $grey; $lblVer.Location = '906,62'; $lblVer.Anchor = 'Top,Right'

# List card
$cardList = New-Object MtCard
$cardList.Location = '20,92'; $cardList.Size = New-Object System.Drawing.Size(984, 400); $cardList.Anchor = 'Top,Bottom,Left,Right'
$lblSummary = New-Text '' $uiFont $grey; $lblSummary.Location = '18,16'
$lnkAll = New-TextLink '全选'; $lnkNone = New-TextLink '全不选'; $lnkUnsent = New-TextLink '只选没发过的'
$lnkUnsent.Anchor = 'Top,Right'; $lnkNone.Anchor = 'Top,Right'; $lnkAll.Anchor = 'Top,Right'
$lnkAll.Location = '760,16'; $lnkNone.Location = '806,16'; $lnkUnsent.Location = '866,16'

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Location = '10,48'; $grid.Size = New-Object System.Drawing.Size(964, 342); $grid.Anchor = 'Top,Bottom,Left,Right'
$grid.AllowUserToAddRows = $false; $grid.AllowUserToDeleteRows = $false; $grid.AllowUserToResizeRows = $false
$grid.RowHeadersVisible = $false; $grid.SelectionMode = 'FullRowSelect'; $grid.MultiSelect = $false
$grid.BorderStyle = 'None'; $grid.BackgroundColor = $paper; $grid.GridColor = $rule
$grid.CellBorderStyle = 'None'; $grid.ColumnHeadersBorderStyle = 'None'
$grid.EnableHeadersVisualStyles = $false; $grid.ColumnHeadersHeight = 34; $grid.ColumnHeadersHeightSizeMode = 'DisableResizing'
$grid.ColumnHeadersDefaultCellStyle.BackColor = $paper; $grid.ColumnHeadersDefaultCellStyle.ForeColor = $grey
$grid.ColumnHeadersDefaultCellStyle.SelectionBackColor = $paper; $grid.ColumnHeadersDefaultCellStyle.Font = $smallFont
$grid.DefaultCellStyle.BackColor = $paper; $grid.DefaultCellStyle.ForeColor = $ink
$grid.DefaultCellStyle.SelectionBackColor = [MtUi]::Selected; $grid.DefaultCellStyle.SelectionForeColor = $ink
$grid.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(6, 0, 6, 0)
$grid.AlternatingRowsDefaultCellStyle.BackColor = [MtUi]::RowAlt
$grid.RowTemplate.Height = 36
$colCheck = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$colCheck.Name = 'pick'; $colCheck.HeaderText = ''; $colCheck.Width = 44
[void]$grid.Columns.Add($colCheck)
foreach ($c in @(@('num', '编号', 64), @('name', '文件夹', 360), @('psd', 'PSD', 64), @('left', '残留图片', 80), @('miss', '缺 PSD', 70), @('state', '状态', 100), @('result', '结果', 200))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.Width = $c[2]; $col.ReadOnly = $true; $col.SortMode = 'NotSortable'
    [void]$grid.Columns.Add($col)
}
foreach ($n in @('psd', 'left', 'miss')) { $grid.Columns[$n].DefaultCellStyle.Alignment = 'MiddleRight'; $grid.Columns[$n].HeaderCell.Style.Alignment = 'MiddleRight' }
$grid.Columns['num'].DefaultCellStyle.Font = $boldFont
$grid.Columns['result'].AutoSizeMode = 'Fill'
[MtUi]::UseRoundChecks($grid, 0)

# Empty state: one clear action in the middle of the list
$lblEmpty = New-Object System.Windows.Forms.Panel
$lblEmpty.BackColor = $paper; $lblEmpty.Location = '10,48'; $lblEmpty.Size = New-Object System.Drawing.Size(964, 342); $lblEmpty.Anchor = 'Top,Bottom,Left,Right'
$btnEmptyPick = New-FlatButton '选择组文件夹' $true; $btnEmptyPick.Size = New-Object System.Drawing.Size(180, 40); $btnEmptyPick.Location = '392,130'; $btnEmptyPick.Anchor = 'None'
$lblEmptyHint = New-Text '比如 桌面\百度网盘\12.23\八组' $smallFont $grey; $lblEmptyHint.AutoSize = $false; $lblEmptyHint.TextAlign = 'MiddleCenter'
$lblEmptyHint.Size = New-Object System.Drawing.Size(400, 22); $lblEmptyHint.Location = '282,180'; $lblEmptyHint.Anchor = 'None'
$lblEmpty.Controls.AddRange(@($btnEmptyPick, $lblEmptyHint))
$cardList.Controls.AddRange(@($lblEmpty, $lblSummary, $lnkAll, $lnkNone, $lnkUnsent, $grid))
$lblEmpty.BringToFront()

# Bottom card: name, options, progress, actions
$cardRun = New-Object MtCard
$cardRun.Location = '20,504'; $cardRun.Size = New-Object System.Drawing.Size(984, 160); $cardRun.Anchor = 'Bottom,Left,Right'
$lblName = New-Text '文档名' $uiFont $grey; $lblName.Location = '18,24'
$nameField = New-Object MtField
$nameField.Location = '76,16'; $nameField.Width = 320
$txtName = $nameField.Box; $txtName.Font = $boldFont; $txtName.ForeColor = $ink
$btnCopy = New-TextLink '复制'; $btnCopy.Location = '406,24'
$lblMethod = New-Text '放文件' $uiFont $grey; $lblMethod.Location = '480,24'
$cmbMethod = New-Object MtSegment
$cmbMethod.Items = [string[]]@('拖放文件夹', '逐个添加'); $cmbMethod.Font = $uiFont
$cmbMethod.Location = '536,17'; $cmbMethod.Width = 210

$chkTpf = New-Object MtSwitch; $chkTpf.Text = '完成后存排版文件 .tpf'; $chkTpf.Checked = $true
$chkTpf.Location = '18,62'; $chkTpf.Width = 220; $chkTpf.BackColor = $paper
$chkPrn = New-Object MtSwitch; $chkPrn.Text = '完成后生成打印文件 .prn'; $chkPrn.Checked = $true
$chkPrn.Location = '250,62'; $chkPrn.Width = 240; $chkPrn.BackColor = $paper

$progress = New-Object MtProgress
$progress.Location = '18,106'; $progress.Width = 650; $progress.Anchor = 'Bottom,Left,Right'; $progress.Visible = $false
$lblStatus = New-Text '' $smallFont $grey; $lblStatus.AutoSize = $false
$lblStatus.Location = '18,118'; $lblStatus.Size = New-Object System.Drawing.Size(650, 36); $lblStatus.Anchor = 'Bottom,Left,Right'
$lblStatus.Text = '开始前：关掉蒙泰里的旧文档，清空排版列表。'

$btnStop = New-FlatButton '停止' $false; $btnStop.Visible = $false   # stopping is done from the small run window
$btnStart = New-FlatButton '开始排版' $true; $btnStart.Width = 160; $btnStart.Height = 40; $btnStart.Location = '806,104'; $btnStart.Anchor = 'Bottom,Right'
$cardRun.Controls.AddRange(@($lblName, $nameField, $btnCopy, $lblMethod, $cmbMethod, $chkTpf, $chkPrn, $progress, $lblStatus, $btnStop, $btnStart))

$form.Controls.AddRange(@($lblDir, $txtDir, $btnPick, $btnRefresh, $btnSettings, $lnkNew, $lblVer, $cardList, $cardRun))

# Letters grow with the display scaling, the boxes around them do not by themselves.
$uiScale = Get-SystemScale
if ($uiScale -gt 1) { foreach ($n in @('left', 'miss')) { $grid.Columns[$n].Width = [int]($grid.Columns[$n].Width * $uiScale) } }
if ($uiScale -ge 1.4) {
    try {
        $form.MinimumSize = New-Object System.Drawing.Size(0, 0)
        $form.Scale((New-Object System.Drawing.SizeF $uiScale, $uiScale))
        foreach ($n in @('pick', 'num', 'name', 'psd', 'state')) { $grid.Columns[$n].Width = [int]($grid.Columns[$n].Width * $uiScale) }
        $grid.RowTemplate.Height = [int](36 * $uiScale); $grid.ColumnHeadersHeight = [int](34 * $uiScale)
    } catch { }
}
# Never larger than the screen.
$wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
if ($form.Width -gt $wa.Width -or $form.Height -gt $wa.Height) {
    $form.MinimumSize = New-Object System.Drawing.Size(0, 0)
    $form.Size = New-Object System.Drawing.Size ([Math]::Min($form.Width, $wa.Width)), ([Math]::Min($form.Height, $wa.Height))
}

# Small always-on-top window shown during a run (the main window is minimized so it never covers Mengtai).
$mini = New-Object System.Windows.Forms.Form
$mini.FormBorderStyle = 'FixedToolWindow'; $mini.Text = '蒙泰批量排版'; $mini.TopMost = $true; $mini.ShowInTaskbar = $false
$mini.StartPosition = 'Manual'; $mini.ClientSize = New-Object System.Drawing.Size(440, 104)
$mini.BackColor = $paper; $mini.ForeColor = $ink; $mini.Font = $uiFont
$miniText = New-Text '' $boldFont $ink; $miniText.AutoSize = $false; $miniText.AutoEllipsis = $true
$miniText.Location = '16,14'; $miniText.Size = New-Object System.Drawing.Size(408, 22)
$miniBar = New-Object MtProgress; $miniBar.Location = '16,44'; $miniBar.Width = 408
$miniHint = New-Text '运行中别动鼠标键盘，按 Esc 也能停止' $smallFont $grey; $miniHint.Location = '16,68'
$miniStop = New-FlatButton '停止' $false; $miniStop.Width = 76; $miniStop.Location = '348,62'
$miniStop.Add_Click({ $script:StopRequested = $true; $miniText.Text = '正在停止…' })
$mini.Controls.AddRange(@($miniText, $miniBar, $miniHint, $miniStop))
if ($uiScale -ge 1.4) { try { $mini.Scale((New-Object System.Drawing.SizeF $uiScale, $uiScale)) } catch { } }

[void]$mini.Handle   # made now, together with the main window

# Puts the small window in a corner of the layout window's screen, away from the parts the program looks at and
# clicks. Without such a corner (very small screen) it stays hidden; Esc still stops the run.
function Show-Mini {
    $h = [IntPtr]::Zero
    try { $h = Find-LayoutWindow } catch { }
    if ($h -eq [IntPtr]::Zero) { return }
    $a = [MtWin]::WorkArea($h); $layout = Get-WindowBounds $h
    $spot = Get-MiniSpot (New-Object System.Drawing.Rectangle $a[0], $a[1], $a[2], $a[3]) $layout $mini.Size $script:Scale
    if ($null -eq $spot) { $mini.Hide(); return }
    $mini.Location = $spot
    $mini.Show()
    $mini.Location = $spot
}

function Set-Progress([int]$done, [int]$total, [string]$text) {
    $frac = 0.0; if ($total -gt 0) { $frac = $done / $total }
    $progress.Visible = $true
    $progress.Value = $frac
    $miniBar.Value = $frac
    if ($text) { $lblStatus.Text = $text; $lblStatus.ForeColor = $ink; $miniText.Text = $text }
    [System.Windows.Forms.Application]::DoEvents()
}

function Update-Summary {
    $all = @($grid.Rows)
    $lblEmpty.Visible = ($all.Count -eq 0)
    $checked = @($all | Where-Object { $_.Cells['pick'].Value -eq $true })
    $psd = 0; foreach ($r in $checked) { $psd += $r.Tag.PsdCount }
    $issues = @($all | Where-Object { $_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty' }).Count
    $text = "$($all.Count) 个文件夹，勾了 $($checked.Count) 个，共 $psd 个 PSD"
    if ($issues -gt 0) { $text += "，$issues 个缺 PSD" }
    $lblSummary.Text = $text
    $lblSummary.ForeColor = $(if ($issues -gt 0) { $errInk } else { $grey })
}

# ---------- helpers ----------
# Message box. Returns the name of the pressed button (OK, Yes, No, Retry, Cancel).
function Show-Ask([string]$text, [string]$buttons = 'OK', [string]$icon = 'None', [string]$default = 'Button1') {
    # Shown the way the main window was made, not in the real-pixel mode the run works in.
    if ($script:PixelMode) { [MtWin]::LeaveRealPixels($script:PixelMode) }
    try { return [string][System.Windows.Forms.MessageBox]::Show($form, $text, '蒙泰批量排版', $buttons, $icon, $default) }
    finally { if ($script:PixelMode) { [void][MtWin]::EnterRealPixels() } }
}
function Show-Info([string]$text) { [void](Show-Ask $text) }

function Get-CheckedRows {
    return @($grid.Rows | Where-Object { $_.Cells['pick'].Value -eq $true })
}

# Day folder where the layout and print files go: 当天打印文件\<month>.<day>, e.g. 12.21 or 1.5. Which 当天打印文件
# on this PC, and which spelling of the date, is decided in PrintFolder.ps1.
function Get-DayFolder {
    return Get-DayFolderIn $(if ($script:PrintFolder) { $script:PrintFolder } else { Get-DefaultPrintFolder }) (Get-Date)
}

# Check tables have a folder of their own beside the day folders: 当天打印文件\核对表\<month>.<day>.
function Get-ReportFolder {
    $day = Get-DayFolder
    return Join-Path (Join-Path (Split-Path -Parent $day) '核对表') (Split-Path -Leaf $day)
}

function Update-SuggestedName {
    $nums = @(Get-CheckedRows | ForEach-Object { $_.Tag.Number })
    $script:LastSuggested = ''
    if ($nums.Count -eq 0 -or -not $script:GroupDir) { $txtName.Text = ''; return }
    $all = @($script:Folders | Where-Object { $null -ne $_.Number } | ForEach-Object { $_.Number })
    $day = Get-DayFolder
    $names = @(); if (Test-Path -LiteralPath $day) { $names = @(Get-ChildItem -LiteralPath $day -File | ForEach-Object { $_.Name }) }
    $txtName.Text = Get-SuggestedName (Get-NextSequence $names) (Split-Path -Leaf $script:GroupDir) (Get-RangeText $all $nums)
    $script:LastSuggested = $txtName.Text
}

# Folders already sent, kept across runs: %APPDATA%\mengtai_batch\sent.log, one "path<TAB>time" per line.
$script:SentLogPath = Join-Path $env:APPDATA 'mengtai_batch\sent.log'
function Get-SentLog {
    $map = @{}
    if (Test-Path -LiteralPath $script:SentLogPath) {
        foreach ($line in [System.IO.File]::ReadAllLines($script:SentLogPath)) {
            $parts = $line -split "`t"
            if ($parts.Count -ge 2) { $map[$parts[0]] = $parts[1] }
        }
    }
    return $map
}
function Add-SentLog([string]$path) {
    $dir = Split-Path -Parent $script:SentLogPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::AppendAllText($script:SentLogPath, ("{0}`t{1}`r`n" -f $path, (Get-Date -Format 'MM-dd HH:mm')), (New-Object System.Text.UTF8Encoding $false))
}

function Import-GroupFolder([string]$dir) {
    $script:GroupDir = $dir
    $lblDir.Text = (Split-Path -Leaf $dir) + '  ' + (Split-Path -Leaf (Split-Path -Parent $dir))
    $txtDir.Text = $dir
    $script:Folders = Get-GofoFolders $dir
    $grid.Rows.Clear()
    $sent = Get-SentLog
    foreach ($f in $script:Folders) {
        $check = ($f.Status -eq 'ok' -or $f.Status -eq 'warn')
        $result = ''
        if ($sent.ContainsKey($f.Path)) { $check = $false; $result = "之前已发送（$($sent[$f.Path])）" }
        $i = $grid.Rows.Add($check, $(if ($null -ne $f.Number) { $f.Number } else { '' }), $f.Name, $f.PsdCount, $f.Leftover.Count, $f.MissingPsd.Count, $statusText[$f.Status], $result)
        $row = $grid.Rows[$i]
        $row.Tag = $f
        if ($f.Status -eq 'nonumber') { $row.ReadOnly = $true; $row.DefaultCellStyle.ForeColor = $grey }
        elseif ($f.Status -eq 'error' -or $f.Status -eq 'empty') { $row.Cells['state'].Style.ForeColor = $errInk; $row.Cells['miss'].Style.ForeColor = $errInk }
        elseif ($f.Status -eq 'warn') { $row.Cells['state'].Style.ForeColor = $warnInk; $row.Cells['left'].Style.ForeColor = $warnInk }
        if ($result) { $row.Cells['result'].Style.ForeColor = $grey }
    }
    Update-SuggestedName
    Update-Summary
}

function Set-RowResult($row, [string]$text) {
    $row.Cells['result'].Value = $text
    $row.Cells['result'].Style.ForeColor = $(if ($text.StartsWith('✗')) { $errInk } else { $ink })
    try { $grid.FirstDisplayedScrollingRowIndex = [Math]::Max(0, $row.Index - 5) } catch {}
    [System.Windows.Forms.Application]::DoEvents()
}

function Export-Report($rows) {
    $records = foreach ($row in $rows) {
        $f = $row.Tag
        [PSCustomObject]@{
            '文件夹'       = $f.Name
            'PSD数'        = $f.PsdCount
            '蒙泰总图片数' = $f.MtImages
            '蒙泰总份数'   = $f.MtCopies
            '残留图片'     = ($f.Leftover -join ' ')
            '缺PSD'        = ($f.MissingPsd -join ' ')
            '结果'         = $row.Cells['result'].Value
        }
    }
    $nums = @($rows | ForEach-Object { $_.Tag.Number })
    $skipped = @(Get-SkippedNumbers $script:Folders $nums)
    if ($skipped.Count -gt 0) {
        $records = @($records) + [PSCustomObject]@{ '文件夹' = '跳过的编号'; 'PSD数' = ''; '蒙泰总图片数' = ''; '蒙泰总份数' = ''; '残留图片' = ''; '缺PSD' = ''; '结果' = ($skipped -join ', ') }
    }
    $name = $txtName.Text; if (-not $name) { $name = 'report' }
    $dir = Get-ReportFolder
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $path = Join-Path $dir ('核对表_{0}_{1}.csv' -f $name, (Get-Date -Format 'yyyyMMdd_HHmm'))
    $records | Export-Csv -LiteralPath $path -NoTypeInformation -Encoding UTF8
    return $path
}

function Start-Batch {
    $rows = Get-CheckedRows
    if ($rows.Count -eq 0) { Show-Info '没有勾选任何文件夹。'; return }
    $bad = @($rows | Where-Object { $_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty' })
    if ($bad.Count -gt 0) {
        $names = ($bad | ForEach-Object { $_.Tag.Name }) -join "`n"
        $ans = Show-Ask "这些文件夹缺 PSD 或没有 PSD：`n$names`n`n点【是】跳过它们继续，点【否】取消。" 'YesNo'
        if ($ans -ne 'Yes') { return }
        foreach ($b in $bad) { $b.Cells['pick'].Value = $false }
        $rows = Get-CheckedRows
        Update-SuggestedName
        if ($rows.Count -eq 0) { return }
    }

    $sent = Get-SentLog
    $again = @($rows | Where-Object { $sent.ContainsKey($_.Tag.Path) })
    if ($again.Count -gt 0) {
        $names = ($again | ForEach-Object { $_.Tag.Name }) -join "`n"
        $ans = Show-Ask "这些文件夹之前已经发送过：`n$names`n`n确定要再发送一次吗？" 'YesNo' 'Warning'
        if ($ans -ne 'Yes') { return }
    }

    if (-not (Confirm-PrintFolder)) { $lblStatus.Text = '还没定好打印文件存到哪，所以没有开始。'; return }
    if (($chkTpf.Checked -or $chkPrn.Checked) -and -not $txtName.Text.Trim()) { Show-Info '文档名是空的，没法自动存文件。请填上文档名，或去掉下面两个"自动"的勾。'; return }
    try { $doc = Get-DtpDocName } catch { Show-Info $_.Exception.Message; return }
    if ($doc) {
        $ans = Show-Ask "蒙泰里现在开着文档【$doc】，这次排的会加到它里面。`n`n点【是】继续往里面排；要排新文档，点【否】，先在蒙泰里点右上角小叉关掉它再开始。" 'YesNo' 'Question'
        if ($ans -ne 'Yes') { return }
    }

    $lang = @(Test-OcrLanguage)
    if (@($lang | Where-Object { $_ -like 'zh*' }).Count -eq 0) {
        Show-Info "这台电脑的 Windows 没有装中文文字识别，读不了蒙泰标题栏。`n`n请打开 设置 → 时间和语言 → 语言和区域，添加【中文(简体，中国)】，装好后重新打开这个工具。（现在有：$($lang -join ', ')）"
        return
    }
    $script:StopRequested = $false
    $script:AddMethod = @('Drop', 'Dialog')[$cmbMethod.SelectedIndex]
    try {
        Set-LayoutBaseline
        Save-LayoutSettings
        $t = Read-LayoutTitle
    } catch { Show-Info $_.Exception.Message; return }
    if ($null -eq $t.Images) { Show-Info "排版列表里好像还有文件，但读不清标题栏上的数字（识别到：'$($t.Text)'）。请先清空列表，并确认排版窗口没有被挡住。"; return }
    if ($t.Images -ne 0) { Show-Info "排版列表里已经有 $($t.Images) 个文件，请先清空再开始。"; return }

    $script:Running = $true
    $btnStart.Enabled = $false; $btnPick.Enabled = $false; $btnRefresh.Enabled = $false; $grid.ReadOnly = $true
    $btnStop.Enabled = $true
    $lblStatus.Text = '运行中…不要动鼠标键盘。按 Esc 停止。'
    $form.WindowState = 'Minimized'
    Show-Mini
    Start-Sleep -Milliseconds 500   # until the window has moved out of the picture
    $done = 0
    $runError = $null
    $idx = 0
    Set-Progress 0 $rows.Count ''
    try {
        foreach ($row in $rows) {
            $idx++
            Set-Progress ($idx - 1) $rows.Count ("第 $idx / $($rows.Count) 个：$($row.Tag.Name)")
            $step = 0
            while ($true) {
                $failed = Invoke-FolderSteps $row $step
                if ($failed -lt 0) {
                    Set-RowResult $row '✓ 已发送'; $done++
                    Set-Progress $idx $rows.Count ''
                    Add-SentLog $row.Tag.Path
                    $row.Cells['pick'].Value = $false
                    break
                }
                Set-RowResult $row ("✗ " + $script:LastStepName + "：" + $script:LastError)
                if (Test-StopRequested) { throw 'stop' }
                $mini.Hide()
                $form.WindowState = 'Normal'; $form.Activate()
                $q = Get-StepQuestion $failed $row.Tag
                # Enter alone never confirms anything and never sends a second time.
                $default = $(if ($q.Confirmed) { 'Button2' } elseif ($q.Buttons -eq 'YesNoCancel') { 'Button3' } else { 'Button1' })
                $ans = Show-Ask "停在【$($row.Tag.Name)】的【$($script:LastStepName)】：`n$($script:LastError)`n`n$($q.Text)" $q.Buttons 'Warning' $default
                Write-RunLog "选了 $ans"
                if (-not $q.ContainsKey($ans)) { throw 'stop' }
                $step = $q[$ans]
                if ($ans -eq 'Yes' -and $q.Confirmed) { $row.Tag | Add-Member -NotePropertyName MtImages -NotePropertyValue "$($row.Tag.PsdCount)（人工确认）" -Force }
                $form.WindowState = 'Minimized'
                Show-Mini
                Start-Sleep -Milliseconds 500   # until the window has moved out of the picture
            }
        }
    } catch {
        if ($_.Exception.Message -ne 'stop') { $runError = $_.Exception.Message }
    } finally {
        $script:Running = $false
        $mini.Hide()
        $form.WindowState = 'Normal'; $form.Activate()
        $btnStart.Enabled = $true; $btnPick.Enabled = $true; $btnRefresh.Enabled = $true; $grid.ReadOnly = $false
        $btnStop.Enabled = $false
    }
    $saveMsg = ''
    $wantAny = $chkTpf.Checked -or $chkPrn.Checked
    if ($wantAny -and -not $runError -and $done -eq $rows.Count) {
        try {
            $day = Get-DayFolder
            if (-not (Test-Path -LiteralPath $day)) { New-Item -ItemType Directory -Path $day -Force | Out-Null }
            $out = Get-OutputPaths $day $txtName.Text.Trim()
            if ($chkTpf.Checked) {
                $lblStatus.Text = '正在保存排版文件…'; [System.Windows.Forms.Application]::DoEvents()
                Save-DtpDocument $out.Tpf
                $saveMsg += "`n已保存：$($out.Tpf)"
            }
            if ($chkPrn.Checked) {
                $lblStatus.Text = '正在设置打印文件…'; [System.Windows.Forms.Application]::DoEvents()
                Export-DtpPrintFile $out.Prn
                $saveMsg += "`n打印文件已交给蒙泰，正在后台生成：$($out.Prn)（纸张：$($script:LastPaperSize)）`n生成期间蒙泰会忙，等它写完再点右上角小叉关掉文档，再排下一批。"
            }
            # Close the document only when it was saved and Mengtai is not busy writing a print file.
            if ($chkTpf.Checked -and -not $chkPrn.Checked) { Close-DtpDocument }
        } catch { $saveMsg += "`n自动存文件出错：$($_.Exception.Message)`n剩下的请在蒙泰里手动完成。" }
    } elseif ($wantAny) {
        $saveMsg = "`n没有全部完成，所以没有自动存文件。"
    }
    $path = $null; $reportError = $null
    try { $path = Export-Report $rows } catch { $reportError = $_.Exception.Message }
    $msg = "完成 $done / $($rows.Count) 个文件夹。" + $saveMsg
    if ($runError) { $msg += "`n出错：$runError" }
    if ($path) { $msg += "`n核对表：$path" }
    if ($reportError) { $msg += "`n核对表没存成：$reportError" }
    $lblStatus.Text = $msg; $lblStatus.ForeColor = $(if ($runError -or $done -lt $rows.Count) { $errInk } else { $ink })
    Update-SuggestedName
    Update-Summary
    Show-Info $msg
}

# ---------- updates (when to look is decided in Update.ps1) ----------
function Show-NewVersion {
    $lnkNew.Visible = [bool]$script:NewVersion
    if ($lblStatus.Text -eq '正在检查更新…') { $lblStatus.Text = '' }
}

function Get-ReopenState {
    $rows = @($grid.Rows | ForEach-Object { @{ Path = [string]$_.Tag.Path; Pick = ($_.Cells['pick'].Value -eq $true); Result = [string]$_.Cells['result'].Value } })
    return @{
        Folder = [string]$script:GroupDir; Name = [string]$txtName.Text; Rows = $rows
        Tpf = $chkTpf.Checked; Prn = $chkPrn.Checked; Method = $cmbMethod.SelectedIndex; Minimized = ($form.WindowState -eq 'Minimized')
    }
}

# Closes the tool; app\start.ps1 puts the new version in place and opens it again (or the old one when that fails).
function Restart-ForUpdate {
    if ($script:Busy) { return }
    $start = Join-Path (Split-Path -Parent $PSScriptRoot) 'start.ps1'
    try {
        Save-Reopen (Get-ReopenState)
        Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}" -UpdateNow' -f $start)
    } catch {
        Clear-Reopen; $script:NewVersion = ''; Show-NewVersion
        Show-Info "没法自己重开：$($_.Exception.Message)`n`n关掉程序再打开就会更新。"
        return
    }
    $form.Close()
}

# After an update: the same folder, ticks, results, name and switches as before.
function Restore-Reopen {
    $s = Read-Reopen
    Clear-Reopen
    if ($null -eq $s) { return }
    $chkTpf.Checked = [bool]$s.Tpf; $chkPrn.Checked = [bool]$s.Prn; $cmbMethod.SelectedIndex = [int]$s.Method
    if ($s.Folder -and (Test-Path -LiteralPath $s.Folder)) {
        Import-GroupFolder $s.Folder
        $old = @{}; foreach ($r in @($s.Rows)) { $old[$r.Path] = $r }
        foreach ($row in $grid.Rows) {
            $r = $old[$row.Tag.Path]
            if ($null -eq $r -or $row.Tag.Status -eq 'nonumber') { continue }
            $row.Cells['pick'].Value = [bool]$r.Pick
            if ($r.Result) { Set-RowResult $row $r.Result }
        }
        Update-Summary
        $txtName.Text = $s.Name
    }
    $lblStatus.Text = $(if ($s.From -ne $script:AppVersion) { "已更新到 $($script:AppVersion)。" } else { "这次没更新成，还是原来的版本 $($script:AppVersion)，照常能用。" })
    if ($s.Minimized) { $form.WindowState = 'Minimized' }
}

# ---------- which 当天打印文件 (looked for in PrintFolder.ps1) ----------
function Show-PrintFolder([bool]$new) {
    if ($new) { $lblStatus.Text = "打印文件会存到：$($script:PrintFolder)"; $lblStatus.ForeColor = $ink }
    if ($txtName.Text -eq $script:LastSuggested) { Update-SuggestedName }   # the number depends on what is in the folder
}

# While the search is still running after the start button was pressed.
function Wait-ForFolder {
    $form.Enabled = $false
    try {
        $lblStatus.Text = '正在找电脑里的「当天打印文件」…'; $lblStatus.ForeColor = $ink
        for ($i = 0; $i -lt 4; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
    } finally { $form.Enabled = $true }
}

function Select-FolderByHand([string]$start) {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择「当天打印文件」文件夹（里面是 12.25、12.26 这样的日期文件夹）'
    if ($start) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog($form) -ne 'OK') { return '' }
    return Get-PickedFolder $dlg.SelectedPath
}

# Asks which folder to use. Returns its path, or '' when the window is closed without a choice.
function Show-FolderChoice($items, [string]$gone) {
    $items = @($items)
    if ($script:PixelMode) { [MtWin]::LeaveRealPixels($script:PixelMode) }
    $d = New-Object System.Windows.Forms.Form
    try {
        $d.Text = '蒙泰批量排版'; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
        $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink
        $d.ClientSize = New-Object System.Drawing.Size(620, 300)
        $ask = $(if ($items.Count) { '打印文件存到哪个「当天打印文件」？' } else { '电脑里没找到「当天打印文件」，要新建一个吗？' })
        $head = New-Text $ask $boldFont $ink; $head.Location = '20,18'
        $note = New-Text $(if ($gone) { "原来用的 $gone 现在打不开。" } else { '只问这一次，以后在「设置」里可以改。' }) $smallFont $grey
        $note.AutoSize = $false; $note.AutoEllipsis = $true; $note.Location = '20,44'; $note.Size = New-Object System.Drawing.Size(580, 20)
        $list = New-Object System.Windows.Forms.ListBox
        $list.Location = '20,74'; $list.Size = New-Object System.Drawing.Size(580, 160); $list.BorderStyle = 'FixedSingle'; $list.IntegralHeight = $false; $list.HorizontalScrollbar = $true
        foreach ($f in $items) { [void]$list.Items.Add($f.Path + $(if ($f.HasFiles) { "    （有文件，$($f.Changed.ToString('M月d日')) 改过）" } else { '    （空的）' })) }
        if ($items.Count) { $list.SelectedIndex = 0 }
        $use = New-FlatButton '用选中的' $true; $use.Width = 110; $use.Location = '490,250'; $use.Enabled = ($items.Count -gt 0)
        $other = New-FlatButton '选别的文件夹' $false; $other.Width = 120; $other.Location = '20,250'
        $new = New-FlatButton '在桌面新建' $false; $new.Width = 110; $new.Location = '148,250'
        $desk = Get-DefaultPrintFolder
        $new.Visible = -not (Test-Path -LiteralPath $desk)
        if (-not $items.Count) { $list.Visible = $false; $use.Visible = $false; $d.ClientSize = New-Object System.Drawing.Size(620, 130); $other.Location = '20,84'; $new.Location = '148,84' }
        $answer = @{ Path = '' }
        $use.Add_Click({ $answer.Path = $items[$list.SelectedIndex].Path; $d.Close() })
        $list.Add_DoubleClick({ if ($list.SelectedIndex -ge 0) { $answer.Path = $items[$list.SelectedIndex].Path; $d.Close() } })
        $other.Add_Click({ $p = Select-FolderByHand ''; if ($p) { $answer.Path = $p; $d.Close() } })
        $new.Add_Click({ $answer.Path = $desk; $d.Close() })
        $d.Controls.AddRange(@($head, $note, $list, $other, $new, $use))
        if ($uiScale -ge 1.4) { try { $d.Scale((New-Object System.Drawing.SizeF $uiScale, $uiScale)) } catch { } }
        [void]$d.ShowDialog($form)
        return $answer.Path
    } finally { $d.Dispose(); if ($script:PixelMode) { [void][MtWin]::EnterRealPixels() } }
}

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Font = $uiFont
$menuTitle = $menu.Items.Add('什么时候检查更新'); $menuTitle.Enabled = $false
foreach ($m in $script:UpdateModes) {
    $item = $menu.Items.Add($m[1]); $item.Tag = $m[0]
    $item.Add_Click({
        try { Set-UpdateMode $this.Tag } catch { Show-Info "设置没存上：$($_.Exception.Message)" }
    })
}
[void]$menu.Items.Add('-')
$menuCheck = $menu.Items.Add('检查更新')
$menuCheck.Add_Click({ $lblStatus.Text = '正在检查更新…'; $lblStatus.ForeColor = $ink; Start-UpdateCheck $true })
[void]$menu.Items.Add('-')
$menuWhere = $menu.Items.Add(''); $menuWhere.Enabled = $false
$menuFolder = $menu.Items.Add('换一个打印文件夹…')
$menuFolder.Add_Click({
    $p = Select-FolderByHand $script:PrintFolder
    if ($p) { try { Set-PrintFolder $p } catch { Show-Info "这个文件夹用不了：$p`n$($_.Exception.Message)" } }
})
function Show-Menu {
    $p = $script:PrintFolder
    if ($p.Length -gt 44) { $p = $p.Substring(0, 12) + '…' + $p.Substring($p.Length - 31) }
    $menuWhere.Text = $(if ($p) { "打印文件存到 $p" } elseif ($script:FolderState -eq 'found') { '打印文件夹还没定' } else { '正在找「当天打印文件」…' })
    $now = Get-UpdateMode; foreach ($i in $menu.Items) { if ($i.Tag) { $i.Checked = ($i.Tag -eq $now) } }
    $menu.Show($btnSettings, (New-Object System.Drawing.Point $btnSettings.Width, ($btnSettings.Height + 4)), [System.Windows.Forms.ToolStripDropDownDirection]::BelowLeft)
}
$btnSettings.Add_Click({ if (-not $script:Busy) { Show-Menu } })
$lnkNew.Add_LinkClicked({ Restart-ForUpdate })

# CanFocus is false while a message or folder window of ours is open.
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({ try { $free = (-not $script:Busy) -and $form.CanFocus; Invoke-FolderTick $free; Invoke-UpdateTick ($free -and $form.CanFocus) } catch { } })
$form.Add_Shown({ try { Restore-Reopen } catch { }; try { Start-PrintFolder } catch { }; $timer.Start() })
$form.Add_FormClosed({ $timer.Stop() })

# ---------- events ----------
$btnPick.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择组文件夹（例如 八组）'
    if ($script:GroupDir) { $dlg.SelectedPath = $script:GroupDir }
    if ($dlg.ShowDialog($form) -eq 'OK') { Import-GroupFolder $dlg.SelectedPath }
})
$btnRefresh.Add_Click({ if ($script:GroupDir) { Import-GroupFolder $script:GroupDir } })
$btnEmptyPick.Add_Click({ $btnPick.PerformClick() })
$btnCopy.Add_LinkClicked({ if ($txtName.Text) { [System.Windows.Forms.Clipboard]::SetText($txtName.Text) } })
function Select-Rows([scriptblock]$want) {
    if ($script:Running) { return }
    foreach ($r in $grid.Rows) { if ($r.Tag.Status -ne 'nonumber') { $r.Cells['pick'].Value = [bool](& $want $r) } }
    Update-SuggestedName; Update-Summary
}
$lnkAll.Add_LinkClicked({ Select-Rows { param($r) $true } })
$lnkNone.Add_LinkClicked({ Select-Rows { param($r) $false } })
$lnkUnsent.Add_LinkClicked({
    $sent = Get-SentLog
    Select-Rows { param($r) (-not $sent.ContainsKey($r.Tag.Path)) -and ($r.Tag.Status -eq 'ok' -or $r.Tag.Status -eq 'warn') }
})
$btnStart.Add_Click({
    if ($script:Busy) { return }
    $script:PixelMode = [MtWin]::EnterRealPixels()
    $script:Busy = $true   # no update until everything is saved
    try { Start-Batch } finally { $script:Busy = $false; [MtWin]::LeaveRealPixels($script:PixelMode); $script:PixelMode = $null }
})
$btnStop.Add_Click({ $script:StopRequested = $true })
$grid.Add_CurrentCellDirtyStateChanged({ if ($grid.IsCurrentCellDirty) { $grid.CommitEdit('CurrentCellChange') } })
$grid.Add_CellValueChanged({ if ($_.ColumnIndex -eq 0 -and -not $script:Running) { Update-SuggestedName; Update-Summary } })
$grid.Add_CellDoubleClick({
    if ($_.RowIndex -lt 0) { return }
    $f = $grid.Rows[$_.RowIndex].Tag
    $text = "残留图片（有同名 PSD，可以删）：`n" + ($(if ($f.Leftover.Count) { $f.Leftover -join "`n" } else { '无' })) +
            "`n`n缺 PSD 的图片：`n" + ($(if ($f.MissingPsd.Count) { $f.MissingPsd -join "`n" } else { '无' }))
    Show-Info $text
})

[void]$form.ShowDialog()
