# 蒙泰批量排版：界面和主流程。由 app\start.ps1 启动（需要 STA）。
$ErrorActionPreference = 'Stop'
# First of all: our own taskbar button (otherwise Windows groups the window under PowerShell).
. (Join-Path $PSScriptRoot 'Taskbar.ps1')
[void][MtTaskbar]::SetCurrentProcessExplicitAppUserModelID($script:AppId)
$script:InstallDir = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
. (Join-Path $PSScriptRoot 'Win32.ps1')
. (Join-Path $PSScriptRoot 'Ocr.ps1')
. (Join-Path $PSScriptRoot 'DragDrop.ps1')
. (Join-Path $PSScriptRoot 'TitleParse.ps1')
. (Join-Path $PSScriptRoot 'ImageCheck.ps1')
. (Join-Path $PSScriptRoot 'Locate.ps1')
. (Join-Path $PSScriptRoot 'Digits.ps1')
. (Join-Path $PSScriptRoot 'Scan.ps1')
. (Join-Path $PSScriptRoot 'Driver.ps1')
. (Join-Path $PSScriptRoot 'Steps.ps1')
. (Join-Path $PSScriptRoot 'DtpNames.ps1')
. (Join-Path $PSScriptRoot 'Dtp.ps1')
. (Join-Path $PSScriptRoot 'Looks.ps1')
. (Join-Path $PSScriptRoot 'UiKit.ps1')
. (Join-Path $PSScriptRoot 'Update.ps1')
. (Join-Path $PSScriptRoot 'Tools.ps1')
. (Join-Path $PSScriptRoot 'PrintFolder.ps1')
. (Join-Path $PSScriptRoot 'SaveTo.ps1')
. (Join-Path $PSScriptRoot 'SaveToUi.ps1')
. (Join-Path $PSScriptRoot 'Laid.ps1')
. (Join-Path $PSScriptRoot 'Sort.ps1')
. (Join-Path $PSScriptRoot 'SortUi.ps1')
. (Join-Path $PSScriptRoot 'Groups.ps1')
. (Join-Path $PSScriptRoot 'GroupsUi.ps1')
. (Join-Path $PSScriptRoot 'Split.ps1')
. (Join-Path $PSScriptRoot 'Plans.ps1')
. (Join-Path $PSScriptRoot 'PlansUi.ps1')
. (Join-Path $PSScriptRoot 'Others.ps1')

[System.Windows.Forms.Application]::EnableVisualStyles()
$script:Folders = @()
$script:Groups = @()         # the groups of the list when the folder of a whole day is open, else empty
$script:GroupDir = $null
$script:Running = $false
$script:Marking = $false   # the program itself is changing ticks
$script:OpenDoc = $null    # folders sent into the layout document that is open and not saved yet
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
Set-LookNames   # 外观, see Looks.ps1; the window is made in the original look and changed at the end when another one is chosen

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
$form.Add_HandleCreated({ try { Set-TaskbarWindow $form.Handle $script:InstallDir } catch { } })
$form.Add_HandleDestroyed({ try { Clear-TaskbarWindow $form.Handle } catch { } })
$form.Size = New-Object System.Drawing.Size(1040, 720)
$form.MinimumSize = New-Object System.Drawing.Size(860, 560)
$form.StartPosition = 'CenterScreen'
$form.Font = $uiFont; $form.BackColor = [MtUi]::Bg; $form.ForeColor = $ink
$iconPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'app.ico'
if (Test-Path -LiteralPath $iconPath) { try { $form.Icon = New-Object System.Drawing.Icon $iconPath } catch { } }

# Header
$lblDir = New-Text '蒙泰批量排版' $titleFont $ink; $lblDir.Location = '26,18'; $lblDir.AutoSize = $false; $lblDir.AutoEllipsis = $true
$lblDir.Size = New-Object System.Drawing.Size(570, 40); $lblDir.TextAlign = 'MiddleLeft'; $lblDir.Anchor = 'Top,Left,Right'
$txtDir = New-Text '' $smallFont $grey; $txtDir.AutoSize = $false; $txtDir.Location = '28,60'
$txtDir.Size = New-Object System.Drawing.Size(560, 24); $txtDir.AutoEllipsis = $true; $txtDir.Anchor = 'Top,Left,Right'
$btnSort = New-FlatButton '整理分组' $false; $btnSort.Width = 92; $btnSort.Location = '610,26'; $btnSort.Anchor = 'Top,Right'
$btnPick = New-FlatButton '选择文件夹' $false; $btnPick.Width = 108; $btnPick.Location = '710,26'; $btnPick.Anchor = 'Top,Right'
$btnRefresh = New-FlatButton '刷新' $false; $btnRefresh.Width = 72; $btnRefresh.Location = '826,26'; $btnRefresh.Anchor = 'Top,Right'
$btnSettings = New-FlatButton '设置' $false; $btnSettings.Width = 72; $btnSettings.Location = '906,26'; $btnSettings.Anchor = 'Top,Right'
$lblVer = New-Text $version $smallFont $grey; $lblVer.Location = '906,62'; $lblVer.Anchor = 'Top,Right'
# With another look this strip draws the name, the place and the version itself, in front of its picture.
$strip = New-Object MtStrip; $strip.Visible = $false; $strip.Location = '0,0'; $strip.Size = New-Object System.Drawing.Size(1024, 92); $strip.Anchor = 'Top,Left,Right'
$strip.Font = $titleFont; $strip.Small = $smallFont; $strip.Version = $version; $strip.Text = $lblDir.Text; $strip.TextRight = 596
$lblDir.Add_TextChanged({ $strip.Text = $lblDir.Text; $strip.Invalidate() }); $txtDir.Add_TextChanged({ $strip.Place = $txtDir.Text; $strip.Invalidate() })

# List card
$cardList = New-Object MtCard
$cardList.Location = '20,92'; $cardList.Size = New-Object System.Drawing.Size(984, 400); $cardList.Anchor = 'Top,Bottom,Left,Right'
$lblSummary = New-Text '' $uiFont $grey; $lblSummary.Location = '18,16'
$lnkAll = New-TextLink '全选'; $lnkNone = New-TextLink '全不选'; $lnkUnsent = New-TextLink '只选没排过的'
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
foreach ($c in @(@('num', '编号', 64), @('name', '文件夹', 300), @('psd', 'PSD', 64), @('left', '残留图片', 80), @('miss', '缺 PSD', 70), @('state', '状态', 100), @('result', '结果', 200))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.Width = $c[2]; $col.ReadOnly = $true; $col.SortMode = 'NotSortable'
    [void]$grid.Columns.Add($col)
}
foreach ($n in @('psd', 'left', 'miss')) { $grid.Columns[$n].DefaultCellStyle.Alignment = 'MiddleRight'; $grid.Columns[$n].HeaderCell.Style.Alignment = 'MiddleRight' }
$grid.Columns['num'].DefaultCellStyle.Font = $boldFont
$grid.Columns['result'].AutoSizeMode = 'Fill'
[MtUi]::UseRoundChecks($grid, 0)
[MtUi]::UseFoldMarks($grid, 1)

# Empty state: one clear action in the middle of the list
$lblEmpty = New-Object System.Windows.Forms.Panel
$lblEmpty.BackColor = $paper; $lblEmpty.Location = '10,48'; $lblEmpty.Size = New-Object System.Drawing.Size(964, 342); $lblEmpty.Anchor = 'Top,Bottom,Left,Right'
$btnEmptyPick = New-FlatButton '选择组文件夹' $true; $btnEmptyPick.Size = New-Object System.Drawing.Size(180, 40); $btnEmptyPick.Location = '392,130'; $btnEmptyPick.Anchor = 'None'
$lblEmptyHint = New-Text '比如 桌面\百度网盘\12.23\八组，选整个 12.23 也行' $smallFont $grey; $lblEmptyHint.AutoSize = $false; $lblEmptyHint.TextAlign = 'MiddleCenter'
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
$chkPrn.Location = '250,62'; $chkPrn.Width = 280; $chkPrn.BackColor = $paper
$lblSave = New-Text '存到' $uiFont $grey; $lblSave.Location = '534,66'
$btnSave = New-FlatButton '' $false; $btnSave.Location = '576,59'; $btnSave.Width = 390   # text and width: Set-SaveText in SaveToUi.ps1
$cardRun.Controls.AddRange(@($lblSave, $btnSave))

$progress = New-Object MtProgress
$progress.Location = '18,106'; $progress.Width = 650; $progress.Anchor = 'Bottom,Left,Right'; $progress.Visible = $false
$lblStatus = New-Text '' $smallFont $grey; $lblStatus.AutoSize = $false
$lblStatus.Location = '18,118'; $lblStatus.Size = New-Object System.Drawing.Size(650, 36); $lblStatus.Anchor = 'Bottom,Left,Right'
$lblStatus.Text = '开始前：关掉蒙泰里的旧文档，清空排版列表。'

$btnStop = New-FlatButton '停止' $false; $btnStop.Visible = $false   # stopping is done from the small run window
$btnStart = New-FlatButton '开始排版' $true; $btnStart.Width = 160; $btnStart.Height = 40; $btnStart.Location = '806,104'; $btnStart.Anchor = 'Bottom,Right'
$readout = New-Object MtReadout; $readout.Visible = $false; $readout.Font = $uiFont; $readout.Small = $smallFont
$readout.Location = '762,12'; $readout.Size = New-Object System.Drawing.Size(204, 84); $readout.Anchor = 'Top,Right'
$cardRun.Controls.AddRange(@($lblName, $nameField, $btnCopy, $lblMethod, $cmbMethod, $chkTpf, $chkPrn, $progress, $lblStatus, $btnStop, $btnStart, $readout))

$form.Controls.AddRange(@($lblDir, $txtDir, $btnSort, $btnPick, $btnRefresh, $btnSettings, $lblVer, $cardList, $cardRun, $strip))
$strip.Width = $form.ClientSize.Width

# Letters grow with the display scaling, the boxes around them do not by themselves.
$uiScale = Get-SystemScale
$script:LookScale = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
if ($uiScale -gt 1) { foreach ($n in @('left', 'miss')) { $grid.Columns[$n].Width = [int]($grid.Columns[$n].Width * $uiScale) } }
if ($uiScale -ge 1.4) {
    try {
        $form.MinimumSize = New-Object System.Drawing.Size(0, 0)
        # Fitted to the screen before it grows: Windows cuts a window that is larger than the screen, and then the
        # parts that belong at the bottom would end up below its edge (200% on a 1920 x 1080 screen).
        $fit = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $form.Size = New-Object System.Drawing.Size ([int][Math]::Min($form.Width, $fit.Width / $uiScale)), ([int][Math]::Min($form.Height, $fit.Height / $uiScale))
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
# With large letters on a small screen hardly anything was left for the column that says what was laid out before.
$w = 0; foreach ($c in $grid.Columns) { if ($c.Name -ne 'result') { $w += $c.Width } }
$w += [int](150 * $uiScale) + [System.Windows.Forms.SystemInformation]::VerticalScrollBarWidth - $grid.Width
if ($w -gt 0) { $grid.Columns['name'].Width = [Math]::Max([int](140 * $uiScale), $grid.Columns['name'].Width - $w) }
# These three size themselves to their letters, so with larger letters they ran into each other.
$x = $cardList.ClientSize.Width - [int](18 * $uiScale)
foreach ($l in $lnkUnsent, $lnkNone, $lnkAll) { $x -= $l.PreferredSize.Width; $l.Left = $x; $x -= [int](14 * $uiScale) }

$script:StatusRoom = 0   # how much the bottom card has grown for a long text
$lblStatus.UseMnemonic = $false
$lblStatus.Add_TextChanged({ Set-StatusRoom })
$form.Add_Resize({ Set-StatusRoom; $strip.TextRight = $btnSort.Left - 14; Show-Readout })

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
Set-WindowLook $form; Set-WindowLook $mini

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

# Every second while a document is remembered: forgets it when it has been closed in Mengtai.
function Test-OpenDoc {
    if ($null -eq $script:OpenDoc) { return }
    try { $title = Get-DtpDocName } catch { return }   # Mengtai is not running or not answering: cannot tell
    if (-not $title) { Set-OpenDoc $null }
}

function Update-Summary {
    $all = @(Get-OrderRows)
    $lblEmpty.Visible = ($grid.Rows.Count -eq 0)
    $checked = @($all | Where-Object { $_.Cells['pick'].Value -eq $true })
    $psd = 0; foreach ($r in $checked) { $psd += $r.Tag.PsdCount }
    $readout.Value = $psd
    $issues = @($all | Where-Object { $_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty' }).Count
    $text = "$($all.Count) 个文件夹，勾了 $($checked.Count) 个，共 $psd 个 PSD"
    if ($issues -gt 0) { $text += "，$issues 个缺 PSD" }
    $laid = @($all | Where-Object { $_.Tag.LaidKind -in 'done', 'sent', 'twin' -and $_.Cells['pick'].Value -ne $true }).Count
    $look = @($checked | Where-Object { $_.Tag.LaidKind -and $_.Tag.LaidKind -ne 'none' }).Count
    if ($laid -gt 0) { $text += "，排过的 $laid 个没勾" }
    if ($look -gt 0) { $text += "，$look 个要看一下" }
    if ($script:Groups) { $g = Update-GroupRows $all; $text = $g.Text; $issues = $g.Issues }
    if ($all.Count -gt 0 -and -not $script:LaidShown -and $script:FolderState -ne 'found') { $text += '（正在对照排版文件…）' }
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

# The rows of the orders, without the rows of the groups they are listed under.
function Get-OrderRows { return @($grid.Rows | Where-Object { -not $_.Tag.IsGroup }) }
function Get-CheckedRows {
    return @(Get-OrderRows | Where-Object { $_.Cells['pick'].Value -eq $true })
}

# Day folder where the layout and print files go: 当天打印文件\<month>.<day>, e.g. 12.21 or 1.5. Which 当天打印文件
# on this PC, and which spelling of the date, is decided in PrintFolder.ps1. A folder picked by hand comes first, see SaveTo.ps1.
function Get-DayFolder { $p = Get-SaveTo; if ($p) { return $p }; return Get-AutoDayFolder }
function Get-AutoDayFolder {
    return Get-DayFolderIn $(if ($script:PrintFolder) { $script:PrintFolder } else { Get-DefaultPrintFolder }) (Get-Date)
}

# Check tables have a folder of their own beside the day folders: 当天打印文件\核对表\<month>.<day>.
function Get-ReportFolder {
    $day = Get-AutoDayFolder
    return Join-Path (Join-Path (Split-Path -Parent $day) '核对表') (Split-Path -Leaf $day)
}

# Folders sent into the open document that is not saved yet; kept in a file, so closing the tool does not lose them.
function Set-OpenDoc($doc) {
    $script:OpenDoc = $doc
    try {
        $file = Join-Path $script:DataDir 'open_doc.json'
        if ($null -ne $doc) { Write-DataFile 'open_doc.json' (ConvertTo-Json $doc -Depth 4) }
        elseif (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
    } catch { }
}
function Read-OpenDoc {
    try {
        $file = Join-Path $script:DataDir 'open_doc.json'
        if (-not (Test-Path -LiteralPath $file)) { return }
        if (((Get-Date) - [System.IO.File]::GetLastWriteTime($file)).TotalHours -gt 12) { Set-OpenDoc $null; return }   # another day's document
        $d = ConvertFrom-Json ([System.IO.File]::ReadAllText($file))
        $script:OpenDoc = @{ Group = [string]$d.Group; Title = [string]$d.Title; Numbers = @($d.Numbers | ForEach-Object { [int]$_ }); Says = @($d.Says | Where-Object { $null -ne $_ } | ForEach-Object { [string]$_ })
            Orders = @($d.Orders | Where-Object { $null -ne $_ } | ForEach-Object { [PSCustomObject]@{ Path = [string]$_.Path; Name = [string]$_.Name; Number = $_.Number } }) }
    } catch { }
}
# Numbers of this group that were sent into the document still open in Mengtai. They only get into the name when the
# person says at the start that this run goes on in that document; the question names them.
function Get-OpenDocNumbers {
    if ($null -eq $script:OpenDoc -or $script:OpenDoc.Group -ne $script:GroupDir) { return @() }
    $title = ''; try { $title = Get-DtpDocName } catch { }
    if (-not $title -or $title -ne $script:OpenDoc.Title) { return @() }   # closed, or saved under a name by hand
    return @($script:OpenDoc.Numbers)
}
# The same as orders (Path, Name, Number): with several groups in the list a number alone does not say which order it is.
function Get-OpenDocOrders {
    if (@(Get-OpenDocNumbers).Count -eq 0) { return @() }
    return @($script:OpenDoc.Orders | Where-Object { $_ })
}
# The groups of these numbers. A document remembered by an older version does not say them: looked up by number.
function Get-OpenDocSays([int[]]$nums) {
    if (-not $nums -or $nums.Count -eq 0) { return @() }
    $says = @($script:OpenDoc.Says | Where-Object { $null -ne $_ }); if ($says.Count) { return $says }
    return @($script:Folders | Where-Object { $null -ne $_.Number -and $nums -contains $_.Number } | ForEach-Object { Get-OrderGroup $_.Name } | Select-Object -Unique)
}
function Get-RowSays($rows) { return @($rows | ForEach-Object { Get-OrderGroup $_.Tag.Name } | Select-Object -Unique) }
# After a run that did not end with a saved file: remembers what the open document holds.
function Save-OpenDoc($rows) {
    $nums = @($rows | ForEach-Object { $_.Tag.Number })
    if ($nums.Count -eq 0) { return }
    $title = ''; try { $title = Get-DtpDocName } catch { }
    $group = $script:GroupDir; $old = @(); $says = @(Get-RowSays $rows)
    $orders = @($rows | ForEach-Object { [PSCustomObject]@{ Path = $_.Tag.Path; Name = $_.Tag.Name; Number = $_.Tag.Number } })
    if ($script:OpenDoc) {
        $old = @($script:OpenDoc.Numbers); $says = @(@(Get-OpenDocSays $old) + $says | Select-Object -Unique)
        $orders = @($script:OpenDoc.Orders | Where-Object { $_ }) + $orders
        if ($script:OpenDoc.Group -ne $group) { $group = '' }   # two groups in one document: no name of our own
    }
    Set-OpenDoc @{ Group = $group; Numbers = @($old + $nums); Says = $says; Title = $title; Orders = $orders }
}

function Get-DaySequence {
    $day = Get-DayFolder
    $names = @(); if (Test-Path -LiteralPath $day) { $names = @(Get-ChildItem -LiteralPath $day -File | ForEach-Object { $_.Name }) }
    return Get-NextSequence $names
}
# The name for a document that holds these folder numbers of these groups: 5 丙 18-20.
function Get-NameFor([int[]]$nums, [string[]]$says = @()) {
    if (-not $nums -or $nums.Count -eq 0 -or -not $script:GroupDir) { return '' }
    $all = @($script:Folders | Where-Object { $null -ne $_.Number } | ForEach-Object { $_.Number })
    return Get-SuggestedName (Get-DaySequence) (Get-NameGroup $script:GroupDir $script:Folders (Get-Date) $says) (Get-RangeText $all $nums $script:Folders)
}
# The name for a document with the orders of these rows; $also: and what the open document already holds.
function Get-RowsName($rows, [bool]$also = $false) {
    $rows = @($rows)
    if ($script:Groups) {
        $picks = @($rows | ForEach-Object { $_.Tag }) + @(if ($also) { Get-OpenDocOrders })
        if ($picks.Count -eq 0) { return '' }
        return "$(Get-DaySequence) $(Get-GroupedName $script:GroupDir $script:Folders $picks (Get-Date))"
    }
    $in = @(if ($also) { Get-OpenDocNumbers })
    return Get-NameFor @(@($rows | ForEach-Object { $_.Tag.Number }) + $in) @(@(Get-RowSays $rows) + @(Get-OpenDocSays $in))
}
# The name always follows the ticks, nothing else.
function Update-SuggestedName {
    $txtName.Text = Get-RowsName @(Get-CheckedRows)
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
        # Sent before it was sorted into its group folder: still the same order.
        $moved = Get-MovedPaths
        foreach ($p in @($moved.Keys)) {
            if ($map.ContainsKey($p)) { continue }
            $o = @(Get-FormerPaths $moved $p | Where-Object { $map.ContainsKey($_) }); if ($o.Count) { $map[$p] = $map[$o[0]] }
        }
    }
    return $map
}
function Add-SentLog([string]$path) {
    $dir = Split-Path -Parent $script:SentLogPath
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    [System.IO.File]::AppendAllText($script:SentLogPath, ("{0}`t{1}`r`n" -f $path, (Get-Date -Format 'MM-dd HH:mm')), (New-Object System.Text.UTF8Encoding $false))
}

# Lists a folder: one group (or several mixed by hand), or the folder of a day with a folder per group in it, see
# Groups.ps1. $keep: the same folder again, the groups ticked and unfolded there stay so.
function Import-GroupFolder([string]$dir, [bool]$keep = $false) {
    if (-not (Test-Path -LiteralPath $dir)) { Show-Info "这个文件夹已经不在了，可能被挪走或者整理过：`n$dir`n`n请重新选一个。"; return }
    $form.UseWaitCursor = $true
    try { $found = Find-OrderGroups $dir } finally { $form.UseWaitCursor = $false }
    $leaf = Split-Path -Leaf $dir
    if ($found.TooMany) { Show-Info "「$leaf」里面文件夹太多，看着不像放订单的地方。`n请选某一天的文件夹，或者里面的一个组。"; return }
    if ($found.Days.Count) { Show-Info "「$leaf」里有好几天的文件夹：`n$(@($found.Days | Select-Object -First 10) -join "`n")`n`n请选其中一天的。"; return }
    $before = $(if ($keep -and $script:GroupDir -eq $dir) { Get-GroupMemory } else { $null })
    $script:GroupDir = $dir
    $lblDir.Text = $leaf + '  ' + (Split-Path -Leaf (Split-Path -Parent $dir))
    $txtDir.Text = $dir
    $script:Groups = @($found.Groups)
    $script:Folders = @(if ($script:Groups) { Get-GroupOrders $found } else { Get-GofoFolders $dir })
    Set-BrokenPsd $script:Folders
    if ($before) { Restore-GroupMemory $before }
    $script:Marking = $true
    try {
        $grid.Rows.Clear()
        $sent = Get-SentLog
        if ($script:Groups) {
            foreach ($g in $script:Groups) {
                Add-GroupRow $g
                foreach ($f in $script:Folders) { if ($f.Group.Label -eq $g.Label) { Add-OrderRow $f $sent } }
            }
            foreach ($l in $found.Left) { Add-LeftRow $l }
            Show-OpenGroups
        } else {
            foreach ($f in $script:Folders) { Add-OrderRow $f $sent }
        }
        [void](Update-AutoTicks)
    } finally { $script:Marking = $false }
    Request-LaidScan   # the layout files are read in the background, see Laid.ps1
    Update-SuggestedName
    Update-Summary
}
function Add-OrderRow($f, $sent) {
    $state = Get-LaidState $null $sent[$f.Path] $false (Get-Date)
    $i = $grid.Rows.Add($false, $(if ($null -ne $f.Number) { $f.Number } else { '' }), $f.Name, $f.PsdCount, $f.Leftover.Count, $f.MissingPsd.Count, $statusText[$f.Status], '')
    $row = $grid.Rows[$i]
    $row.Tag = $f
    $row.Cells['name'].ToolTipText = $f.Name
    if ($f.Status -eq 'nonumber') { $row.ReadOnly = $true; $row.DefaultCellStyle.ForeColor = $grey }
    elseif ($f.Status -eq 'error' -or $f.Status -eq 'empty') { $row.Cells['state'].Style.ForeColor = $errInk; $row.Cells['miss'].Style.ForeColor = $errInk }
    elseif ($f.Status -eq 'warn') { $row.Cells['state'].Style.ForeColor = $warnInk; $row.Cells['left'].Style.ForeColor = $warnInk }
    Set-LaidMark $row $state ''
    if ($f.Status -eq 'nonumber' -and $f.PsdCount -eq 0) {
        $n = Get-NestedOrders $f.Path   # never leave an order out without a word
        if ($n) { $c = $row.Cells['result']; $c.Value = "里面还有 $n 个单，要排就单独选它"; $c.ToolTipText = $c.Value; $c.Style.ForeColor = $warnInk }
    }
}

# Sets the ticks nobody has touched: what was laid out before stays without one. In the folder of a day only the orders of
# ticked groups get one. Returns whether anything changed.
function Update-AutoTicks {
    $rows = @(Get-OrderRows); $changed = $false; $was = $script:Marking; $at = @{}
    if ($script:Groups) { foreach ($r in $rows) { $at[$r.Tag.Path] = $r } }
    $script:Marking = $true
    try {
        foreach ($row in $rows) {
            $f = $row.Tag
            if ($f.Touched -or $f.Status -eq 'nonumber') { continue }
            if ($script:Groups) {
                $twin = $(if ($f.LaidTwin) { $at[$f.LaidTwin] } else { $null })
                $want = Test-GroupTick $f $twin.Tag ($twin -and $twin.Cells['pick'].Value -eq $true)
            } else { $want = Test-LaidTick $f.Status $f.LaidKind }
            if (($row.Cells['pick'].Value -eq $true) -ne $want) { $row.Cells['pick'].Value = $want; $changed = $true }
        }
    } finally { $script:Marking = $was }
    return $changed
}

# Writes what is known about a folder in its row. The result of a run stays; it is newer.
function Set-LaidMark($row, $state, [string]$twin) {
    $f = $row.Tag; $cell = $row.Cells['result']
    if (-not $cell.Value -or $cell.Value -eq $f.LaidText) {
        $cell.Value = $state.Text
        $cell.Style.ForeColor = $(if ($state.Kind -eq 'done') { $grey } else { $warnInk })
    }
    $cell.ToolTipText = $state.Text
    $f.LaidKind = $state.Kind; $f.LaidText = $state.Text; $f.LaidTwin = $twin
}

# The result of a look at the layout files. $tick: also sets the ticks nobody has touched.
function Show-LaidMarks([bool]$tick) {
    $scan = $script:LaidScan; $sent = Get-SentLog; $now = Get-Date; $others = Get-OtherMarks $script:Folders $scan
    $marks = @{}; $states = @{}; foreach ($m in $scan.Marks) { $marks[$m.Folder] = $m; $states[$m.Folder] = Get-LaidState $m $sent[$m.Folder] $scan.Complete $now }
    if ($others.Count) { try { $states = Join-OtherStates $script:Folders $marks $others $states $now } catch { } } else { $script:OtherCopies = @{} }
    $script:Marking = $true
    try {
        foreach ($row in Get-OrderRows) {
            $f = $row.Tag; $m = $marks[$f.Path]
            if ($null -eq $m) { continue }
            $s = $states[$f.Path]; Set-LaidMark $row $s $(if ($null -ne $s.Twin) { $s.Twin } else { $m.Twin })
            $f | Add-Member -NotePropertyName LaidMark -NotePropertyValue $m -Force
        }
    } finally { $script:Marking = $false }
    if ($tick -and (Update-AutoTicks) -and $txtName.Text -eq $script:LastSuggested) { Update-SuggestedName }
    $gap = Get-LaidGap $scan
    if ($tick -and $gap -and $gap -ne $script:LaidGapSeen) { $lblStatus.Text = "$gap。排过的单可能没标全。"; $lblStatus.ForeColor = $warnInk }
    Update-Summary
}
function Wait-ForLaid {
    $form.Enabled = $false
    try {
        $lblStatus.Text = '正在看哪些单已经排过…'; $lblStatus.ForeColor = $ink
        for ($i = 0; $i -lt 4; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 50 }
    } finally { $form.Enabled = $true }
}

function Set-RowResult($row, [string]$text) {
    $row.Cells['result'].Value = $text
    $row.Cells['result'].Style.ForeColor = $(if ($text.StartsWith('✗')) { $errInk } else { $ink })
    $top = [Math]::Max(0, $row.Index - 5); while ($top -lt $row.Index -and -not $grid.Rows[$top].Visible) { $top++ }   # not one folded away
    try { $grid.FirstDisplayedScrollingRowIndex = $top } catch {}
    [System.Windows.Forms.Application]::DoEvents()
}

function Export-Report($rows) {
    $records = foreach ($row in $rows) {
        $f = $row.Tag
        $o = [ordered]@{}
        if ($script:Groups) { $o['组'] = $f.Group.Label }
        $o['文件夹'] = $f.Name; $o['PSD数'] = $f.PsdCount; $o['蒙泰总图片数'] = $f.MtImages; $o['蒙泰总份数'] = $f.MtCopies
        $o['残留图片'] = $f.Leftover -join ' '; $o['缺PSD'] = $f.MissingPsd -join ' '; $o['结果'] = $row.Cells['result'].Value
        [PSCustomObject]$o
    }
    $skipped = $(if ($script:Groups) { Get-GroupedSkips $script:Folders @($rows | ForEach-Object { $_.Tag }) } else { @(Get-SkippedNumbers $script:Folders @($rows | ForEach-Object { $_.Tag.Number })) -join ', ' })
    if ($skipped) {
        $o = [ordered]@{}; foreach ($n in @($records)[0].PSObject.Properties.Name) { $o[$n] = '' }
        $o['文件夹'] = '跳过的编号'; $o['结果'] = $skipped
        $records = @($records) + [PSCustomObject]$o
    }
    $name = $txtName.Text; if (-not $name) { $name = 'report' }
    $dir = Get-ReportFolder
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $path = Join-Path $dir ('核对表_{0}_{1}.csv' -f $name, (Get-Date -Format 'yyyyMMdd_HHmm'))
    $records | Export-Csv -LiteralPath $path -NoTypeInformation -Encoding UTF8
    return $path
}

# The program takes ticks off; the name is dealt with by the caller.
function Clear-Ticks($rows) {
    $script:Marking = $true
    try { foreach ($r in $rows) { $r.Cells['pick'].Value = $false; $r.Tag.Touched = $true; if ($script:Groups) { $r.Tag.Wanted = $false } } } finally { $script:Marking = $false }
}

function Start-Batch {
    $rows = @(Get-CheckedRows)
    if ($rows.Count -eq 0) { Show-Info '没有勾选任何文件夹。'; return }
    # A name typed by hand stays; the person is told when folders are left out.
    $typed = ($txtName.Text -ne $script:LastSuggested)
    $typedNote = $(if ($typed) { "`n`n文档名是自己填的【$($txtName.Text)】，不会跟着改。" } else { '' })
    $bad = @($rows | Where-Object { ($_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty') -and -not (Test-OnlyBroken $_.Tag) })
    if ($bad.Count -gt 0) {
        $names = ($bad | ForEach-Object { Get-OrderTitle $_.Tag }) -join "`n"
        $ans = Show-Ask "这些文件夹缺 PSD 或没有 PSD：`n$names`n`n点【是】跳过它们继续，点【否】取消。$typedNote" 'YesNo'
        if ($ans -ne 'Yes') { return }
        Clear-Ticks $bad
        $rows = @(Get-CheckedRows)
        if (-not $typed) { Update-SuggestedName }
        if ($rows.Count -eq 0) { return }
    }

    $odd = @($rows | Where-Object { Test-OnlyBroken $_.Tag })
    if ($odd.Count -gt 0) {
        $ans = Show-Ask "这 $($odd.Count) 个文件夹里，这几张 PSD 像是没存完（空的，或者少一截）：`n`n$(Get-BrokenLines @($odd | ForEach-Object { $_.Tag }))`n`n先在 Photoshop 里打开看一眼，是好的才照样排。`n`n【是】照样排，这几张也放进去；`n【否】跳过这些文件夹，只排别的；`n【取消】先不开始。$typedNote" 'YesNoCancel' 'Warning' 'Button2'
        if ($ans -eq 'No') {
            Clear-Ticks $odd
            $rows = @(Get-CheckedRows)
            if (-not $typed) { Update-SuggestedName }
            Update-Summary
            if ($rows.Count -eq 0) { return }
        } elseif ($ans -ne 'Yes') { return }
    }

    if (-not (Confirm-PrintFolder)) { $lblStatus.Text = '还没定好打印文件存到哪，所以没有开始。'; return }

    $wantAny = $chkTpf.Checked -or $chkPrn.Checked; $day = ''
    if ($wantAny) { $day = Confirm-SaveTo; if (-not $day) { $lblStatus.Text = '还没定好排版文件存到哪，所以没有开始。'; return } }

    Wait-LaidScan
    $lblStatus.Text = '没有开始。'; $lblStatus.ForeColor = $ink   # until the run begins
    $otherGap = Get-OtherGap (Get-Date)   # said at the end, it is no reason to stop
    $gap = Get-LaidGap $script:LaidScan
    if ($gap -and $gap -ne $script:LaidGapSeen) {
        $ans = Show-Ask "$gap。`n排过的单可能没标全，要自己留意。`n`n照样开始吗？" 'YesNo' 'Warning' 'Button2'
        if ($ans -ne 'Yes') { return }
        $script:LaidGapSeen = $gap   # the same thing is not asked twice
    }
    $q = Get-LaidQuestions @($rows | ForEach-Object { $_.Tag })
    if ($q.Again.Count -gt 0) {
        $ans = Show-Ask "这 $($q.Again.Count) 个文件夹之前排过：`n`n$(Get-LaidLines $q.Again)`n`n【是】再排一次；`n【否】跳过它们，只排别的；`n【取消】先不开始。$typedNote" 'YesNoCancel' 'Warning' 'Button2'
        if ($ans -eq 'No') {
            $skip = @{}; foreach ($f in $q.Again) { $skip[$f.Path] = $true }
            Clear-Ticks @($rows | Where-Object { $skip.ContainsKey($_.Tag.Path) })
            $rows = @(Get-CheckedRows)
            if (-not $typed) { Update-SuggestedName }
            Update-Summary
            if ($rows.Count -eq 0) { Show-Info '勾的都排过了，没有要排的。'; return }
        } elseif ($ans -ne 'Yes') { return }
    }
    if ($q.Unsure.Count -gt 0) {
        $ans = Show-Ask "这 $($q.Unsure.Count) 个文件夹拿不准，请看一眼：`n`n$(Get-LaidLines $q.Unsure)`n`n【是】整个文件夹照排；`n【否】先不开始，回去看看。" 'YesNo' 'Warning' 'Button2'
        if ($ans -ne 'Yes') { return }
    }

    if (($chkTpf.Checked -or $chkPrn.Checked) -and -not $txtName.Text.Trim()) { Show-Info '文档名是空的，没法自动存文件。请填上文档名，或去掉下面两个"自动"的勾。'; return }
    $docName = ''
    try { $doc = Get-DtpDocName } catch { Show-Info $_.Exception.Message; return }
    if (-not $doc -or ($script:OpenDoc -and $script:OpenDoc.Title -ne $doc)) { Set-OpenDoc $null }
    if ($doc) {
        $in = @(Get-OpenDocNumbers); $inText = ''
        if ($in.Count) {
            $all = @($script:Folders | Where-Object { $null -ne $_.Number } | ForEach-Object { $_.Number })
            $had = $(if ($script:Groups) { Get-GroupedName $script:GroupDir $script:Folders @(Get-OpenDocOrders) (Get-Date) } else { Get-RangeText $all $in $script:Folders })
            $inText = "`n`n这个文档里已经有之前发送的 $had，还没存过。"
            if ($typed) { $inText += "文档名是自己填的【$($txtName.Text)】，不会跟着改。" }
            else { $docName = Get-RowsName $rows $true; $inText += "继续排的话它们会存进同一个文件，所以名字会写成【$docName】。" }
        }
        $ans = Show-Ask "蒙泰里现在开着文档【$doc】，这次排的会加到它里面。$inText`n`n点【是】继续往里面排；要排新文档，点【否】，先在蒙泰里点右上角小叉关掉它再开始。" 'YesNo' 'Question'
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

    if ($docName) { $txtName.Text = $docName; $script:LastSuggested = $docName }
    $script:Running = $true
    $btnStart.Enabled = $false; $btnPick.Enabled = $false; $btnSort.Enabled = $false; $btnRefresh.Enabled = $false; $grid.ReadOnly = $true
    $btnStop.Enabled = $true
    $lblStatus.Text = '运行中…不要动鼠标键盘。按 Esc 停止。'
    if ($script:Groups) { Open-GroupsOf $rows }
    $form.WindowState = 'Minimized'
    Show-Mini
    Start-Sleep -Milliseconds 500   # until the window has moved out of the picture
    $done = 0
    $runError = $null; $script:SentLogError = $null
    foreach ($row in $rows) { $row.Tag | Add-Member -NotePropertyName SentNow -NotePropertyValue $false -Force; if (Test-OnlyBroken $row.Tag) { Use-BrokenPsd $row.Tag } }   # said yes to above
    $idx = 0
    Set-Progress 0 $rows.Count ''
    try {
        foreach ($row in Get-LayRows $rows) {
            $idx++
            Set-Progress ($idx - 1) $rows.Count ("第 $idx / $($rows.Count) 个：$(Get-OrderTitle $row.Tag)")
            $step = 0
            while ($true) {
                $failed = Invoke-FolderSteps $row $step
                if ($failed -lt 0) {
                    Set-RowResult $row '✓ 已发送'; $done++
                    Set-Progress $idx $rows.Count ''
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
                $ans = Show-Ask "停在【$(Get-OrderTitle $row.Tag)】的【$($script:LastStepName)】：`n$($script:LastError)`n`n$($q.Text)" $q.Buttons 'Warning' $default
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
        $btnStart.Enabled = $true; $btnPick.Enabled = $true; $btnSort.Enabled = $true; $btnRefresh.Enabled = $true; $grid.ReadOnly = $false; Set-GridLocks
        $btnStop.Enabled = $false
    }
    # Sent, but stopped at clearing the list: it is in the document, so it must not be laid out again.
    $script:Marking = $true   # keeps the document name as it was in this run
    foreach ($row in $rows) {
        if ($row.Tag.SentNow -and $row.Cells['pick'].Value -eq $true) { $row.Cells['pick'].Value = $false; Set-RowResult $row '✓ 已发送（停在清空列表）' }
    }
    $script:Marking = $false
    $sentRows = @($rows | Where-Object { $_.Tag.SentNow })
    if ($script:Groups) { foreach ($r in $sentRows) { $r.Tag.Wanted = $false } }   # done; nothing new in that group gets a tick by itself
    Save-OpenDoc $sentRows
    $saveMsg = ''; $allSaved = $false
    if ($wantAny -and -not $runError -and $done -eq $rows.Count) {
        try {
            if (-not (Test-Path -LiteralPath $day)) { New-Item -ItemType Directory -Path $day -Force | Out-Null }
            $out = Get-OutputPaths $day $txtName.Text.Trim()
            if ($chkTpf.Checked) {
                $lblStatus.Text = '正在保存排版文件…'; [System.Windows.Forms.Application]::DoEvents()
                Save-DtpDocument $out.Tpf
                Set-OpenDoc $null
                $saveMsg += "`n已保存：$($out.Tpf)"
            }
            if ($chkPrn.Checked) {
                $lblStatus.Text = '正在设置打印文件…'; [System.Windows.Forms.Application]::DoEvents()
                Export-DtpPrintFile $out.Prn
                $saveMsg += "`n打印文件已交给蒙泰，正在后台生成：$($out.Prn)（纸张：$($script:LastPaperSize)）`n生成期间蒙泰会忙，等它写完再点右上角小叉关掉文档，再排下一批。"
            }
            # Close the document only when it was saved and Mengtai is not busy writing a print file.
            if ($chkTpf.Checked -and -not $chkPrn.Checked) { Close-DtpDocument }
            $allSaved = $chkTpf.Checked
        } catch { $saveMsg += "`n自动存文件出错：$($_.Exception.Message)`n剩下的请在蒙泰里手动完成。" }
    } elseif ($wantAny) {
        $saveMsg = "`n没有全部完成，所以没有自动存文件。"
        if ($sentRows.Count -eq $rows.Count) { $saveMsg += "`n图都已经发送进蒙泰的文档了，只差存文件：在蒙泰里自己存，名字可以用【$(Get-RowsName @() $true)】，存到 $day" }
        elseif ($sentRows.Count -gt 0) { $saveMsg += "`n已经发送的 $($sentRows.Count) 个在蒙泰的文档里，还没存。接着排：清空排版列表，别关文档，再点【开始排版】，问到文档时选【是】。" }
    }
    $path = $null; $reportError = $null
    try { $path = Export-Report $rows } catch { $reportError = $_.Exception.Message }
    $msg = "完成 $done / $($rows.Count) 个文件夹。" + $saveMsg
    if ($runError) { $msg += "`n出错：$runError" }
    if ($script:SentLogError) { $msg += "`n排过的记录没存上：$($script:SentLogError)" }
    if ($otherGap) { $msg += "`n$otherGap，这批可能没跟别的机器全对过。" }
    if ($path) { $msg += "`n核对表：$path" }
    if ($reportError) { $msg += "`n核对表没存成：$reportError" }
    # The message box says it all; when all went well the window only keeps what was saved and where.
    $lblStatus.Text = $(if ($allSaved -and $path -and -not $script:SentLogError) { "完成 $done / $($rows.Count) 个文件夹。`n已存 $(Split-Path -Leaf $out.Tpf)，在 $day" } else { $msg })
    $lblStatus.ForeColor = $(if ($runError -or $done -lt $rows.Count) { $errInk } else { $ink })
    Request-LaidScan
    Update-SuggestedName
    Update-Summary
    Show-Info $msg
}

# ---------- updates (when to look is decided in Update.ps1) ----------
function Show-Checked {
    if ($lblStatus.Text -eq '正在检查更新…') { $lblStatus.Text = '' }
}

function Get-ReopenState {
    $rows = @(Get-OrderRows | ForEach-Object { @{ Path = [string]$_.Tag.Path; Pick = ($_.Cells['pick'].Value -eq $true); Result = $(if ($_.Cells['result'].Value -ne $_.Tag.LaidText) { [string]$_.Cells['result'].Value } else { '' }) } })
    return @{
        Folder = [string]$script:GroupDir; Name = [string]$txtName.Text; Rows = $rows; Open = @($script:Groups | Where-Object { $_.Open } | ForEach-Object { [string]$_.Path })
        Tpf = $chkTpf.Checked; Prn = $chkPrn.Checked; Method = $cmbMethod.SelectedIndex; Minimized = ($form.WindowState -eq 'Minimized')
        Maximized = ($form.WindowState -eq 'Maximized'); Behind = ($null -eq [System.Windows.Forms.Form]::ActiveForm)
        Place = $(if ($form.WindowState -eq 'Normal') { $b = $form.Bounds; @($b.X, $b.Y, $b.Width, $b.Height) } else { $b = $form.RestoreBounds; @($b.X, $b.Y, $b.Width, $b.Height) })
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
        Clear-Reopen; $script:NewVersion = ''
        $lblStatus.Text = '有新版，但没法自己重开。关掉程序再打开就会换上。'; $lblStatus.ForeColor = $ink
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
        $script:Marking = $true
        try {
            foreach ($row in Get-OrderRows) {
                $r = $old[$row.Tag.Path]
                if ($null -eq $r -or $row.Tag.Status -eq 'nonumber') { continue }
                $row.Cells['pick'].Value = [bool]$r.Pick; $row.Tag.Touched = $true
                if ($script:Groups) { $row.Tag.Wanted = [bool]$r.Pick }
                if ($r.Result) { Set-RowResult $row $r.Result }
            }
            foreach ($g in $script:Groups) { $g.Open = @($s.Open) -contains $g.Path }
            Show-OpenGroups
        } finally { $script:Marking = $false }
        Update-SuggestedName
        Update-Summary
        $txtName.Text = $s.Name
    }
    $lblStatus.Text = $(if ($s.From -ne $script:AppVersion) { "已更新到 $($script:AppVersion)。" } else { "这次没更新成，还是原来的版本 $($script:AppVersion)，照常能用。" })
    # The window where it was, and behind what the user had in front.
    try {
        $p = @($s.Place)
        if ($p.Count -eq 4) {
            $r = New-Object System.Drawing.Rectangle $p[0], $p[1], $p[2], $p[3]
            if (@([System.Windows.Forms.Screen]::AllScreens | Where-Object { $_.WorkingArea.IntersectsWith($r) }).Count) { $form.Bounds = $r }
        }
    } catch { }
    if ($s.Minimized) { $form.WindowState = 'Minimized' } elseif ($s.Maximized) { $form.WindowState = 'Maximized' }
    if ($s.Behind -and -not $s.Minimized) { $form.SendToBack() }
}
# start.ps1 put the version before this one back, because the new one did not open. The details stay in rolled_back.txt.
function Show-RolledBack {
    $f = Join-Path $script:DataDir 'rolled_back.txt'
    if (-not (Test-Path -LiteralPath $f) -or ((Get-Date) - [System.IO.File]::GetLastWriteTime($f)).TotalMinutes -gt 5) { return }
    $lblStatus.Text = "新版这次没打开，已经换回原来的 $($script:AppVersion)，照常能用。"; $lblStatus.ForeColor = $ink
}

# ---------- which 当天打印文件 (looked for in PrintFolder.ps1) ----------
function Show-PrintFolder([bool]$new) {
    if ($new) { $lblStatus.Text = "打印文件会存到：$(Get-DayFolder)"; $lblStatus.ForeColor = $ink }
    Show-SaveTo
    if ($script:GroupDir) { Request-LaidScan; Update-Summary }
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

function Select-FolderByHand([string]$start) { return Show-FolderPicker 'base' $(if ($start) { $start } else { [Environment]::GetFolderPath('Desktop') }) }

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
        Set-WindowLook $d
        [void]$d.ShowDialog($form)
        return $answer.Path
    } finally { $d.Dispose(); if ($script:PixelMode) { [void][MtWin]::EnterRealPixels() } }
}

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$menu.Font = $uiFont
$menuPlans = $menu.Items.Add('查漏单…')
$menuPlans.Add_Click({ Start-PlanWindow })
$menuOther = $menu.Items.Add('看别的机器排过哪些单…')
$menuOther.Add_Click({ Show-OtherWindow })
[void]$menu.Items.Add('-')
$menuLook = New-LookMenu; [void]$menu.Items.Add($menuLook)
[void]$menu.Items.Add('-')
$menuTitle = $menu.Items.Add('更新是全自动的，不用管'); $menuTitle.Enabled = $false
$menuCheck = $menu.Items.Add('马上检查更新')
$menuCheck.Add_Click({ $lblStatus.Text = '正在检查更新…'; $lblStatus.ForeColor = $ink; Start-UpdateCheck $true })
[void]$menu.Items.Add('-')
$menuUndo = $menu.Items.Add('撤回上次整理分组…')
$menuUndo.Add_Click({ Start-SortUndo })
[void]$menu.Items.Add('-')
$menuWhere = $menu.Items.Add(''); $menuWhere.Enabled = $false
$menuFolder = $menu.Items.Add('换掉每天的打印文件夹…')
$menuFolder.Add_Click({
    $p = Select-FolderByHand $script:PrintFolder
    if ($p) { try { Set-PrintFolder $p } catch { Show-Info "这个文件夹用不了：$p`n$($_.Exception.Message)" } }
})
[void]$menu.Items.Add('-')
$menuTools = $menu.Items.Add('另外两个工具'); $menuTools.Enabled = $false
$menuPlugin = $menu.Items.Add('安装打印计划插件')
$menuPlugin.Add_Click({ $lblStatus.Text = '正在下载插件的安装文件…'; $lblStatus.ForeColor = $ink; Start-PluginInstall })
$menuReport = $menu.Items.Add('打开统计网页（打印米数）')
$menuReport.Add_Click({ Open-ReportPage })
. (Join-Path $PSScriptRoot 'OthersUi.ps1')
function Show-Menu {
    $p = $script:PrintFolder
    if ($p.Length -gt 44) { $p = $p.Substring(0, 12) + '…' + $p.Substring($p.Length - 31) }
    $menuWhere.Text = $(if ($p) { "每天的打印文件夹 $p" } elseif ($script:FolderState -eq 'found') { '打印文件夹还没定' } else { '正在找「当天打印文件」…' })
    Update-LookMenu
    $j = Read-SortJournal; $menuUndo.Enabled = ($null -ne $j -and $j.Moves.Count -gt 0)   # what is still there is looked at when it is pressed
    $s = Get-PluginState; $menuPlugin.Text = Get-PluginMenuText $s; $menuPlugin.Enabled = ($s.State -ne 'loaded')
    $menu.Show($btnSettings, (New-Object System.Drawing.Point $btnSettings.Width, ($btnSettings.Height + 4)), [System.Windows.Forms.ToolStripDropDownDirection]::BelowLeft)
}
$btnSettings.Add_Click({ if (-not $script:Busy) { Show-Menu } })

# CanFocus is false while a message or folder window of ours is open.
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 1000
$timer.Add_Tick({ try { $free = (-not $script:Busy) -and $form.CanFocus; Invoke-FolderTick $free; if ($free -and $script:FolderState -in 'settled', 'found') { $say = Step-SaveTo; if ($say) { $lblStatus.Text = $say; $lblStatus.ForeColor = $warnInk } }; if ($free -and $form.CanFocus) { Invoke-LaidTick; Test-OpenDoc; try { Invoke-OtherTick } catch { } }; Invoke-UpdateTick ($free -and $form.CanFocus); $say = Invoke-PluginTick; if ($say) { $lblStatus.Text = $say; $lblStatus.ForeColor = $ink } } catch { } })
$form.Add_Shown({ Read-OpenDoc; Read-SaveTo; try { Restore-Reopen; Show-RolledBack } catch { }; try { Start-PrintFolder } catch { }; $timer.Start() })
$form.Add_FormClosed({ $timer.Stop() })

# ---------- events ----------
$btnPick.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择组文件夹（例如 八组），或者里面放着几个组的总文件夹（例如 12.23）'
    if ($script:GroupDir) { $dlg.SelectedPath = $script:GroupDir }
    if ($dlg.ShowDialog($form) -eq 'OK') { Import-GroupFolder $dlg.SelectedPath }
})
$btnSort.Add_Click({ Start-SortWindow })
$btnSave.Add_Click({ Start-SavePick })
$form.Add_Resize({ Set-SaveText })
if ($readout) { $readout.Add_VisibleChanged({ Set-SaveText }) }   # the large number of the other looks takes some of its room
$btnRefresh.Add_Click({ if ($script:GroupDir) { Import-GroupFolder $script:GroupDir $true } })
$btnEmptyPick.Add_Click({ $btnPick.PerformClick() })
$btnCopy.Add_LinkClicked({ if ($txtName.Text) { [System.Windows.Forms.Clipboard]::SetText($txtName.Text) } })
function Select-Rows([scriptblock]$want) {
    if ($script:Running) { return }
    $script:Marking = $true   # the name is made once, not for every tick
    try {
        foreach ($r in Get-OrderRows) {
            if ($r.Tag.Status -eq 'nonumber') { continue }
            $on = [bool](& $want $r)
            if ($script:Groups) { $r.Tag.Wanted = $on }
            if (($r.Cells['pick'].Value -eq $true) -ne $on) { $r.Cells['pick'].Value = $on; $r.Tag.Touched = $true }
        }
    } finally { $script:Marking = $false }
    Update-SuggestedName; Update-Summary
}
$lnkAll.Add_LinkClicked({ Select-Rows { param($r) $true } })
$lnkNone.Add_LinkClicked({ Select-Rows { param($r) $false } })
$lnkUnsent.Add_LinkClicked({
    Select-NotLaid
})
$btnStart.Add_Click({
    if ($script:Busy) { return }
    $say = Step-SaveTo; if ($say) { Show-Info "$say`n`n没问题就再点一次「开始排版」。"; return }   # the PC was asleep over midnight
    $script:PixelMode = [MtWin]::EnterRealPixels()
    $script:Busy = $true   # no update until everything is saved
    [MtLook]::Hold = $true   # nothing moves while the program works
    try { Start-Batch } finally { $script:Busy = $false; [MtLook]::Hold = $false; [MtWin]::LeaveRealPixels($script:PixelMode); $script:PixelMode = $null }
})
$btnStop.Add_Click({ $script:StopRequested = $true })
$grid.Add_CurrentCellDirtyStateChanged({ if ($grid.IsCurrentCellDirty) { $grid.CommitEdit('CurrentCellChange') } })
$grid.Add_CellValueChanged({
    if ($_.ColumnIndex -ne 0 -or $_.RowIndex -lt 0 -or $script:Running -or $script:Marking) { return }
    $f = $grid.Rows[$_.RowIndex].Tag
    if ($f.IsGroup) { return }
    if ($f) { $f.Touched = $true; if ($script:Groups) { $f.Wanted = ($grid.Rows[$_.RowIndex].Cells['pick'].Value -eq $true) } }   # from now on the program leaves this tick alone
    Update-SuggestedName; Update-Summary
})
$grid.Add_CellClick({ if ($_.RowIndex -ge 0) { Invoke-GroupClick $grid.Rows[$_.RowIndex] ($_.ColumnIndex -eq 0) } })
$grid.Add_KeyDown({ if (Invoke-GroupKey $_.KeyCode) { $_.Handled = $true; $_.SuppressKeyPress = $true } })
$grid.Add_CellDoubleClick({
    if ($_.RowIndex -lt 0 -or $grid.Rows[$_.RowIndex].Tag.IsGroup) { return }
    $f = $grid.Rows[$_.RowIndex].Tag
    $text = "残留图片（有同名 PSD，可以删）：`n" + ($(if ($f.Leftover.Count) { $f.Leftover -join "`n" } else { '无' })) +
            "`n`n缺 PSD 的图片：`n" + ($(if ($f.MissingPsd.Count) { $f.MissingPsd -join "`n" } else { '无' })) + $(if (Test-OnlyBroken $f) { "`n看过是好的，就勾上这个文件夹再开始，会问你要不要照样排。" }) +
            "`n`n以前排过没有：`n" + $(if ($f.LaidText) { $f.LaidText } else { '没看到排过' }) + $(if ($gap = Get-OtherGap (Get-Date)) { "`n（$gap）" })
    $m = $f.LaidMark
    if ($m) {
        if ($m.Files.Count) { $text += "`n出自：`n" + (@($m.Files | Select-Object -First 8) -join "`n") }
        if ($m.Kind -eq 'part') { $text += "`n没排过的图：`n" + (@($m.Missing | Select-Object -First 10) -join "`n") + $(if ($m.Missing.Count -gt 10) { "`n…共 $($m.Missing.Count) 张" }) }
    }
    Show-Info $text
})

try { Read-Share; Show-OtherLine } catch { }
# A look that cannot be drawn must never keep the tool from opening.
Read-Look
if ($script:LookChoice -ne 'classic') { try { Set-Look $script:LookChoice } catch { $script:LookChoice = 'classic'; try { Set-Look 'classic' } catch { } } }
try { Save-InstallDir $script:InstallDir } catch { }
try { Repair-Shortcuts $script:InstallDir (Get-ShortcutFolders) } catch { }
[void]$form.ShowDialog()
