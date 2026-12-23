# 蒙泰批量排版：界面和主流程。用 批量排版.bat 启动（需要 STA）。
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Win32.ps1')
. (Join-Path $PSScriptRoot 'Ocr.ps1')
. (Join-Path $PSScriptRoot 'DragDrop.ps1')
. (Join-Path $PSScriptRoot 'TitleParse.ps1')
. (Join-Path $PSScriptRoot 'ImageCheck.ps1')
. (Join-Path $PSScriptRoot 'Scan.ps1')
. (Join-Path $PSScriptRoot 'Driver.ps1')
. (Join-Path $PSScriptRoot 'DtpNames.ps1')
. (Join-Path $PSScriptRoot 'Dtp.ps1')

[System.Windows.Forms.Application]::EnableVisualStyles()
$script:Folders = @()
$script:GroupDir = $null
$script:Running = $false

$statusText = @{ ok = '正常'; warn = '有残留图片'; error = '缺 PSD'; empty = '没有 PSD'; nonumber = '无编号' }

# ---------- look: plain paper and ink, color only where something needs attention ----------
$ink = [System.Drawing.Color]::FromArgb(35, 31, 32)
$paper = [System.Drawing.Color]::FromArgb(244, 245, 242)
$rule = [System.Drawing.Color]::FromArgb(214, 216, 210)
$grey = [System.Drawing.Color]::FromArgb(110, 113, 107)
$warnInk = [System.Drawing.Color]::FromArgb(138, 106, 0)
$errInk = [System.Drawing.Color]::FromArgb(194, 0, 95)
$uiFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.5)
$numFamily = 'Microsoft YaHei UI'
try { [void](New-Object System.Drawing.FontFamily('Bahnschrift')); $numFamily = 'Bahnschrift' } catch { }
$numFont = New-Object System.Drawing.Font($numFamily, 10.5)

function New-FlatButton([string]$text, [bool]$primary) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.FlatStyle = 'Flat'; $b.Height = 30; $b.Cursor = [System.Windows.Forms.Cursors]::Hand
    $b.FlatAppearance.BorderColor = $ink; $b.FlatAppearance.BorderSize = 1
    if ($primary) { $b.BackColor = $ink; $b.ForeColor = $paper; $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::FromArgb(70, 66, 67) }
    else { $b.BackColor = $paper; $b.ForeColor = $ink; $b.FlatAppearance.MouseOverBackColor = $rule }
    return $b
}
function New-TextLink([string]$text) {
    $l = New-Object System.Windows.Forms.LinkLabel
    $l.Text = $text; $l.AutoSize = $true; $l.LinkColor = $ink; $l.ActiveLinkColor = $grey; $l.LinkBehavior = 'HoverUnderline'
    return $l
}

$version = ''
$verFile = Join-Path (Split-Path -Parent $PSScriptRoot) 'version.txt'
if (Test-Path -LiteralPath $verFile) { $version = (Get-Content -LiteralPath $verFile -Raw).Trim() }

$form = New-Object System.Windows.Forms.Form
$form.Text = "蒙泰批量排版  $version"
$form.Size = New-Object System.Drawing.Size(1000, 680)
$form.MinimumSize = New-Object System.Drawing.Size(820, 520)
$form.StartPosition = 'CenterScreen'
$form.Font = $uiFont; $form.BackColor = $paper; $form.ForeColor = $ink

# Top: folder and summary
$lblDir = New-Object System.Windows.Forms.Label
$lblDir.Text = '还没选组文件夹'; $lblDir.Location = '20,18'; $lblDir.AutoSize = $true
$lblDir.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12)
$txtDir = New-Object System.Windows.Forms.Label   # full path, small
$txtDir.Location = '22,46'; $txtDir.Size = New-Object System.Drawing.Size(700, 18); $txtDir.ForeColor = $grey; $txtDir.Anchor = 'Top,Left,Right'
$btnPick = New-FlatButton '选择文件夹' $false; $btnPick.Width = 100; $btnPick.Location = '772,16'; $btnPick.Anchor = 'Top,Right'
$btnRefresh = New-FlatButton '刷新' $false; $btnRefresh.Width = 70; $btnRefresh.Location = '880,16'; $btnRefresh.Anchor = 'Top,Right'

$lblSummary = New-Object System.Windows.Forms.Label
$lblSummary.Location = '22,74'; $lblSummary.AutoSize = $true; $lblSummary.ForeColor = $grey
$lnkAll = New-TextLink '全选'; $lnkAll.Location = '22,100'
$lnkNone = New-TextLink '全不选'; $lnkNone.Location = '68,100'
$lnkUnsent = New-TextLink '只选没发过的'; $lnkUnsent.Location = '128,100'

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Location = '20,124'; $grid.Size = New-Object System.Drawing.Size(944, 360)
$grid.Anchor = 'Top,Bottom,Left,Right'
$grid.AllowUserToAddRows = $false; $grid.AllowUserToDeleteRows = $false; $grid.AllowUserToResizeRows = $false
$grid.RowHeadersVisible = $false; $grid.SelectionMode = 'FullRowSelect'; $grid.MultiSelect = $false
$grid.BorderStyle = 'None'; $grid.BackgroundColor = $paper; $grid.GridColor = $rule
$grid.CellBorderStyle = 'SingleHorizontal'; $grid.ColumnHeadersBorderStyle = 'None'
$grid.EnableHeadersVisualStyles = $false; $grid.ColumnHeadersHeight = 30; $grid.ColumnHeadersHeightSizeMode = 'DisableResizing'
$grid.ColumnHeadersDefaultCellStyle.BackColor = $paper; $grid.ColumnHeadersDefaultCellStyle.ForeColor = $grey
$grid.ColumnHeadersDefaultCellStyle.SelectionBackColor = $paper
$grid.DefaultCellStyle.BackColor = $paper; $grid.DefaultCellStyle.ForeColor = $ink
$grid.DefaultCellStyle.SelectionBackColor = $rule; $grid.DefaultCellStyle.SelectionForeColor = $ink
$grid.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(4, 0, 4, 0)
$grid.RowTemplate.Height = 32
$colCheck = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$colCheck.Name = 'pick'; $colCheck.HeaderText = ''; $colCheck.Width = 36; $colCheck.FlatStyle = 'Flat'
[void]$grid.Columns.Add($colCheck)
foreach ($c in @(@('num', '编号', 60), @('name', '文件夹', 360), @('psd', 'PSD', 60), @('left', '残留图片', 76), @('miss', '缺 PSD', 64), @('state', '状态', 100), @('result', '结果', 220))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.Width = $c[2]; $col.ReadOnly = $true; $col.SortMode = 'NotSortable'
    [void]$grid.Columns.Add($col)
}
foreach ($n in @('num', 'psd', 'left', 'miss')) { $grid.Columns[$n].DefaultCellStyle.Font = $numFont }
foreach ($n in @('psd', 'left', 'miss')) { $grid.Columns[$n].DefaultCellStyle.Alignment = 'MiddleRight' }
$grid.Columns['result'].AutoSizeMode = 'Fill'

# Bottom: name, options, progress, actions
$lblName = New-Object System.Windows.Forms.Label
$lblName.Text = '文档名'; $lblName.Location = '20,503'; $lblName.AutoSize = $true; $lblName.ForeColor = $grey; $lblName.Anchor = 'Bottom,Left'
$txtName = New-Object System.Windows.Forms.TextBox
$txtName.Location = '72,500'; $txtName.Width = 260; $txtName.BorderStyle = 'FixedSingle'; $txtName.BackColor = $paper; $txtName.Anchor = 'Bottom,Left'
$btnCopy = New-TextLink '复制'; $btnCopy.Location = '340,503'; $btnCopy.Anchor = 'Bottom,Left'

$chkTpf = New-Object System.Windows.Forms.CheckBox
$chkTpf.Text = '完成后存排版文件 .tpf'; $chkTpf.Checked = $true; $chkTpf.FlatStyle = 'Flat'
$chkTpf.Location = '20,534'; $chkTpf.AutoSize = $true; $chkTpf.Anchor = 'Bottom,Left'
$chkPrn = New-Object System.Windows.Forms.CheckBox
$chkPrn.Text = '完成后生成打印文件 .prn'; $chkPrn.Checked = $true; $chkPrn.FlatStyle = 'Flat'
$chkPrn.Location = '220,534'; $chkPrn.AutoSize = $true; $chkPrn.Anchor = 'Bottom,Left'
$lblMethod = New-Object System.Windows.Forms.Label
$lblMethod.Text = '放文件'; $lblMethod.Location = '440,536'; $lblMethod.AutoSize = $true; $lblMethod.ForeColor = $grey; $lblMethod.Anchor = 'Bottom,Left'
$cmbMethod = New-Object System.Windows.Forms.ComboBox
$cmbMethod.DropDownStyle = 'DropDownList'; $cmbMethod.FlatStyle = 'Flat'; $cmbMethod.Location = '490,532'; $cmbMethod.Width = 150; $cmbMethod.Anchor = 'Bottom,Left'
[void]$cmbMethod.Items.AddRange(@('拖放文件夹', '逐个用"+"添加'))
$cmbMethod.SelectedIndex = 0

$progress = New-Object System.Windows.Forms.Panel   # 2px line that fills during a run
$progress.Location = '20,570'; $progress.Size = New-Object System.Drawing.Size(944, 2); $progress.BackColor = $rule; $progress.Anchor = 'Bottom,Left,Right'
$progressFill = New-Object System.Windows.Forms.Panel
$progressFill.Location = '0,0'; $progressFill.Size = New-Object System.Drawing.Size(0, 2); $progressFill.BackColor = $ink
$progress.Controls.Add($progressFill)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = '20,580'; $lblStatus.Size = New-Object System.Drawing.Size(720, 52); $lblStatus.ForeColor = $grey; $lblStatus.Anchor = 'Bottom,Left,Right'
$lblStatus.Text = '开始前：蒙泰主窗口点右上角小叉关掉旧文档，排版列表清空。运行时别动鼠标键盘，按 Esc 停止。双击一行看具体文件名。'

$btnStop = New-FlatButton '停止' $false; $btnStop.Width = 80; $btnStop.Location = '772,586'; $btnStop.Anchor = 'Bottom,Right'; $btnStop.Enabled = $false
$btnStart = New-FlatButton '开始排版' $true; $btnStart.Width = 110; $btnStart.Location = '856,586'; $btnStart.Anchor = 'Bottom,Right'

$form.Controls.AddRange(@($lblDir, $txtDir, $btnPick, $btnRefresh, $lblSummary, $lnkAll, $lnkNone, $lnkUnsent, $grid, $lblName, $txtName, $btnCopy, $chkTpf, $chkPrn, $lblMethod, $cmbMethod, $progress, $lblStatus, $btnStop, $btnStart))

# Small always-on-top window shown during a run (the main window is minimized so it never covers Mengtai).
$mini = New-Object System.Windows.Forms.Form
$mini.FormBorderStyle = 'FixedToolWindow'; $mini.Text = '蒙泰批量排版'; $mini.TopMost = $true; $mini.ShowInTaskbar = $false
$mini.StartPosition = 'Manual'; $mini.ClientSize = New-Object System.Drawing.Size(420, 92)
$mini.BackColor = $paper; $mini.ForeColor = $ink; $mini.Font = $uiFont
$miniText = New-Object System.Windows.Forms.Label
$miniText.Location = '14,12'; $miniText.Size = New-Object System.Drawing.Size(392, 22); $miniText.AutoEllipsis = $true
$miniBar = New-Object System.Windows.Forms.Panel
$miniBar.Location = '14,40'; $miniBar.Size = New-Object System.Drawing.Size(392, 2); $miniBar.BackColor = $rule
$miniFill = New-Object System.Windows.Forms.Panel
$miniFill.Location = '0,0'; $miniFill.Size = New-Object System.Drawing.Size(0, 2); $miniFill.BackColor = $ink
$miniBar.Controls.Add($miniFill)
$miniHint = New-Object System.Windows.Forms.Label
$miniHint.Text = '别动鼠标键盘，按 Esc 停止'; $miniHint.Location = '14,56'; $miniHint.AutoSize = $true; $miniHint.ForeColor = $grey
$miniStop = New-FlatButton '停止' $false; $miniStop.Width = 70; $miniStop.Location = '336,52'
$miniStop.Add_Click({ $script:StopRequested = $true; $miniText.Text = '正在停止…' })
$mini.Controls.AddRange(@($miniText, $miniBar, $miniHint, $miniStop))

# Puts the small window in a screen corner that does not overlap the auto-layout window.
function Show-Mini {
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $layout = $null
    try { $h = Find-LayoutWindow; if ($h -ne [IntPtr]::Zero) { $layout = Get-WindowBounds $h } } catch { }
    $w = $mini.Width; $hh = $mini.Height
    $spots = @(
        (New-Object System.Drawing.Point ($wa.Left + 12), ($wa.Bottom - $hh - 12)),
        (New-Object System.Drawing.Point ($wa.Left + 12), ($wa.Top + 12)),
        (New-Object System.Drawing.Point ($wa.Right - $w - 12), ($wa.Bottom - $hh - 12)),
        (New-Object System.Drawing.Point ($wa.Right - $w - 12), ($wa.Top + 12))
    )
    $pick = $spots[0]
    foreach ($p in $spots) {
        $r = New-Object System.Drawing.Rectangle $p.X, $p.Y, $w, $hh
        if (-not $layout -or -not $r.IntersectsWith($layout)) { $pick = $p; break }
    }
    $mini.Location = $pick
    $mini.Show()
}

function Set-Progress([int]$done, [int]$total, [string]$text) {
    $frac = 0.0; if ($total -gt 0) { $frac = $done / $total }
    $progressFill.Width = [int]($progress.Width * $frac)
    $miniFill.Width = [int]($miniBar.Width * $frac)
    if ($text) { $lblStatus.Text = $text; $lblStatus.ForeColor = $ink; $miniText.Text = $text }
    [System.Windows.Forms.Application]::DoEvents()
}

function Update-Summary {
    $all = @($grid.Rows)
    $checked = @($all | Where-Object { $_.Cells['pick'].Value -eq $true })
    $psd = 0; foreach ($r in $checked) { $psd += $r.Tag.PsdCount }
    $issues = @($all | Where-Object { $_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty' }).Count
    $text = "$($all.Count) 个文件夹，勾了 $($checked.Count) 个，共 $psd 个 PSD"
    if ($issues -gt 0) { $text += "，$issues 个缺 PSD" }
    $lblSummary.Text = $text
    $lblSummary.ForeColor = $(if ($issues -gt 0) { $errInk } else { $grey })
}

# ---------- helpers ----------
function Show-Info([string]$text) { [void][System.Windows.Forms.MessageBox]::Show($form, $text, '蒙泰批量排版') }

function Get-CheckedRows {
    return @($grid.Rows | Where-Object { $_.Cells['pick'].Value -eq $true })
}

# Day folder where the layout and print files go: Desktop\当天打印文件\<month>.<day>, e.g. 12.21 or 1.5.
# Uses an existing 1.05-style folder if there is one, otherwise the 1.5 style the user prefers.
function Get-DayFolder {
    $d = Get-Date
    $base = Join-Path ([Environment]::GetFolderPath('Desktop')) '当天打印文件'
    $padded = Join-Path $base ('{0}.{1:D2}' -f $d.Month, $d.Day)
    if (Test-Path -LiteralPath $padded) { return $padded }
    return Join-Path $base ('{0}.{1}' -f $d.Month, $d.Day)
}

function Update-SuggestedName {
    $nums = @(Get-CheckedRows | ForEach-Object { $_.Tag.Number })
    if ($nums.Count -eq 0 -or -not $script:GroupDir) { $txtName.Text = ''; return }
    $all = @($script:Folders | Where-Object { $null -ne $_.Number } | ForEach-Object { $_.Number })
    $day = Get-DayFolder
    $names = @(); if (Test-Path -LiteralPath $day) { $names = @(Get-ChildItem -LiteralPath $day -File | ForEach-Object { $_.Name }) }
    $txtName.Text = Get-SuggestedName (Get-NextSequence $names) (Split-Path -Leaf $script:GroupDir) (Get-RangeText $all $nums)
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
    $lblDir.Text = (Split-Path -Leaf (Split-Path -Parent $dir)) + ' / ' + (Split-Path -Leaf $dir)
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
    $path = Join-Path $script:GroupDir ('核对表_{0}_{1}.csv' -f $name, (Get-Date -Format 'yyyyMMdd_HHmm'))
    $records | Export-Csv -LiteralPath $path -NoTypeInformation -Encoding UTF8
    return $path
}

# Runs one folder from step $startStep. Returns the index of the step that failed, or -1 when done.
function Invoke-FolderSteps($row, [int]$startStep) {
    $f = $row.Tag
    $steps = @(
        @{ Name = '放文件'; Run = { Add-FilesToLayout $f.PsdFiles $f.Path } },
        @{ Name = '核对数量'; Run = {
            $r = Wait-LayoutCount $f.PsdCount 5000
            $f | Add-Member -NotePropertyName MtImages -NotePropertyValue $r.Images -Force
            $f | Add-Member -NotePropertyName MtCopies -NotePropertyValue $r.Copies -Force
            if ($r.Images -ne $f.PsdCount) { throw "蒙泰显示 总图片数:$($r.Images)，文件夹里 PSD 是 $($f.PsdCount) 个。（识别到：'$($r.Text)'）" }
        } },
        @{ Name = '发送'; Run = { Send-Layout } },
        @{ Name = '等排版成功'; Run = { if (-not (Wait-LayoutSuccess 15000)) { throw '15 秒内标题栏没有出现"成功"。' } } },
        @{ Name = '清空列表'; Run = { Clear-LayoutList } }
    )
    if ($startStep -eq 0) {
        $f | Add-Member -NotePropertyName MtImages -NotePropertyValue $null -Force
        $f | Add-Member -NotePropertyName MtCopies -NotePropertyValue $null -Force
    }
    for ($s = $startStep; $s -lt $steps.Count; $s++) {
        Set-RowResult $row ("进行中：" + $steps[$s].Name)
        try { & $steps[$s].Run }
        catch {
            $script:LastError = $_.Exception.Message
            $script:LastStepName = $steps[$s].Name
            return $s
        }
    }
    return -1
}

function Start-Batch {
    $rows = Get-CheckedRows
    if ($rows.Count -eq 0) { Show-Info '没有勾选任何文件夹。'; return }
    $bad = @($rows | Where-Object { $_.Tag.Status -eq 'error' -or $_.Tag.Status -eq 'empty' })
    if ($bad.Count -gt 0) {
        $names = ($bad | ForEach-Object { $_.Tag.Name }) -join "`n"
        $ans = [System.Windows.Forms.MessageBox]::Show($form, "这些文件夹缺 PSD 或没有 PSD：`n$names`n`n点【是】跳过它们继续，点【否】取消。", '蒙泰批量排版', 'YesNo')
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
        $ans = [System.Windows.Forms.MessageBox]::Show($form, "这些文件夹之前已经发送过：`n$names`n`n确定要再发送一次吗？", '蒙泰批量排版', 'YesNo', 'Warning')
        if ($ans -ne 'Yes') { return }
    }

    if (($chkTpf.Checked -or $chkPrn.Checked) -and -not $txtName.Text.Trim()) { Show-Info '文档名是空的，没法自动存文件。请填上文档名，或去掉下面两个"自动"的勾。'; return }
    try { $doc = Get-DtpDocName } catch { Show-Info $_.Exception.Message; return }
    if ($doc) {
        $ans = [System.Windows.Forms.MessageBox]::Show($form, "蒙泰里现在开着文档【$doc】，这次排的会加到它里面。`n`n点【是】继续往里面排；要排新文档，点【否】，先在蒙泰里点右上角小叉关掉它再开始。", '蒙泰批量排版', 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return }
    }

    $script:StopRequested = $false
    $script:AddMethod = @('Drop', 'Dialog')[$cmbMethod.SelectedIndex]
    try {
        Set-LayoutBaseline
        Save-LayoutSettings
        $t = Read-LayoutTitle
    } catch { Show-Info $_.Exception.Message; return }
    if ($null -eq $t.Images) { Show-Info "认不出排版窗口标题栏上的数字（识别到：'$($t.Text)'）。请确认排版窗口没有被挡住。"; return }
    if ($t.Images -ne 0) { Show-Info "排版列表里已经有 $($t.Images) 个文件，请先清空再开始。"; return }

    $script:Running = $true
    $btnStart.Enabled = $false; $btnPick.Enabled = $false; $btnRefresh.Enabled = $false; $grid.ReadOnly = $true
    $btnStop.Enabled = $true
    $lblStatus.Text = '运行中…不要动鼠标键盘。按 Esc 停止。'
    $form.WindowState = 'Minimized'
    Show-Mini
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
                if ($script:LastStepName -eq '等排版成功') {
                    $ans = [System.Windows.Forms.MessageBox]::Show($form,
                        "【$($row.Tag.Name)】：$($script:LastError)`n`n请看一下蒙泰：`n【是】已经排版成功了，继续清空列表；`n【否】没成功，重新点发送；`n【取消】停止。",
                        '蒙泰批量排版', 'YesNoCancel', 'Warning')
                    if ($ans -eq 'Yes') { $step = $failed + 1 }
                    elseif ($ans -eq 'No') { $step = $failed - 1 }
                    else { throw 'stop' }
                } else {
                    $ans = [System.Windows.Forms.MessageBox]::Show($form,
                        "停在【$($row.Tag.Name)】的【$($script:LastStepName)】：`n$($script:LastError)`n`n处理好以后点【重试】从这一步继续，点【取消】停止。",
                        '蒙泰批量排版', 'RetryCancel', 'Warning')
                    if ($ans -ne 'Retry') { throw 'stop' }
                    $step = $failed
                }
                $form.WindowState = 'Minimized'
                Show-Mini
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
    $path = $null
    try { $path = Export-Report $rows } catch { $lblStatus.Text = "核对表保存失败：$($_.Exception.Message)" }
    $msg = "完成 $done / $($rows.Count) 个文件夹。" + $saveMsg
    if ($runError) { $msg += "`n出错：$runError" }
    if ($path) { $msg += "`n核对表：$path" }
    $lblStatus.Text = $msg; $lblStatus.ForeColor = $(if ($runError -or $done -lt $rows.Count) { $errInk } else { $ink })
    Update-SuggestedName
    Update-Summary
    Show-Info $msg
}

# ---------- events ----------
$btnPick.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择组文件夹（例如 八组）'
    if ($script:GroupDir) { $dlg.SelectedPath = $script:GroupDir }
    if ($dlg.ShowDialog($form) -eq 'OK') { Import-GroupFolder $dlg.SelectedPath }
})
$btnRefresh.Add_Click({ if ($script:GroupDir) { Import-GroupFolder $script:GroupDir } })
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
$btnStart.Add_Click({ Start-Batch })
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
