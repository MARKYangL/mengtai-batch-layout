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

$statusText = @{ ok = '正常'; warn = '⚠ 有残留图片'; error = '✗ 缺PSD'; empty = '✗ 没有PSD'; nonumber = '无编号' }

# ---------- window ----------
$font = New-Object System.Drawing.Font('Microsoft YaHei', 9)
$form = New-Object System.Windows.Forms.Form
$form.Text = '蒙泰批量排版'
$form.Size = New-Object System.Drawing.Size(980, 640)
$form.StartPosition = 'CenterScreen'
$form.Font = $font

$lblDir = New-Object System.Windows.Forms.Label
$lblDir.Text = '组文件夹：'; $lblDir.Location = '12,15'; $lblDir.AutoSize = $true
$txtDir = New-Object System.Windows.Forms.TextBox
$txtDir.Location = '85,12'; $txtDir.Width = 640; $txtDir.ReadOnly = $true
$btnPick = New-Object System.Windows.Forms.Button
$btnPick.Text = '选择…'; $btnPick.Location = '735,10'; $btnPick.Width = 80
$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = '刷新'; $btnRefresh.Location = '822,10'; $btnRefresh.Width = 80

$grid = New-Object System.Windows.Forms.DataGridView
$grid.Location = '12,45'; $grid.Size = New-Object System.Drawing.Size(940, 430)
$grid.Anchor = 'Top,Bottom,Left,Right'
$grid.AllowUserToAddRows = $false; $grid.AllowUserToDeleteRows = $false
$grid.RowHeadersVisible = $false; $grid.SelectionMode = 'FullRowSelect'
$colCheck = New-Object System.Windows.Forms.DataGridViewCheckBoxColumn
$colCheck.HeaderText = '排'; $colCheck.Width = 40
[void]$grid.Columns.Add($colCheck)
foreach ($c in @(@('文件夹', 380), @('PSD', 50), @('残留图片', 70), @('缺PSD', 60), @('状态', 110), @('结果', 210))) {
    $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
    $col.HeaderText = $c[0]; $col.Width = $c[1]; $col.ReadOnly = $true; $col.SortMode = 'NotSortable'
    [void]$grid.Columns.Add($col)
}

$lblName = New-Object System.Windows.Forms.Label
$lblName.Text = '建议文档名：'; $lblName.Location = '12,490'; $lblName.AutoSize = $true; $lblName.Anchor = 'Bottom,Left'
$txtName = New-Object System.Windows.Forms.TextBox
$txtName.Location = '100,487'; $txtName.Width = 220; $txtName.Anchor = 'Bottom,Left'
$btnCopy = New-Object System.Windows.Forms.Button
$btnCopy.Text = '复制'; $btnCopy.Location = '328,485'; $btnCopy.Width = 60; $btnCopy.Anchor = 'Bottom,Left'

$lblMethod = New-Object System.Windows.Forms.Label
$lblMethod.Text = '放文件方式：'; $lblMethod.Location = '410,490'; $lblMethod.AutoSize = $true; $lblMethod.Anchor = 'Bottom,Left'
$cmbMethod = New-Object System.Windows.Forms.ComboBox
$cmbMethod.DropDownStyle = 'DropDownList'; $cmbMethod.Location = '500,487'; $cmbMethod.Width = 160; $cmbMethod.Anchor = 'Bottom,Left'
[void]$cmbMethod.Items.AddRange(@('拖放（快）', '逐个用"+"添加（慢）'))
$cmbMethod.SelectedIndex = 0

$btnStart = New-Object System.Windows.Forms.Button
$btnStart.Text = '开始'; $btnStart.Location = '770,483'; $btnStart.Size = New-Object System.Drawing.Size(85, 32); $btnStart.Anchor = 'Bottom,Right'
$btnStop = New-Object System.Windows.Forms.Button
$btnStop.Text = '停止'; $btnStop.Location = '865,483'; $btnStop.Size = New-Object System.Drawing.Size(85, 32); $btnStop.Anchor = 'Bottom,Right'
$btnStop.Enabled = $false

$chkTpf = New-Object System.Windows.Forms.CheckBox
$chkTpf.Text = '全部发送后自动存排版文件 (.tpf)'; $chkTpf.Checked = $true
$chkTpf.Location = '12,512'; $chkTpf.AutoSize = $true; $chkTpf.Anchor = 'Bottom,Left'
$chkPrn = New-Object System.Windows.Forms.CheckBox
$chkPrn.Text = '全部发送后自动生成打印文件 (.prn)'; $chkPrn.Checked = $true
$chkPrn.Location = '290,512'; $chkPrn.AutoSize = $true; $chkPrn.Anchor = 'Bottom,Left'

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = '12,538'; $lblStatus.Size = New-Object System.Drawing.Size(940, 55); $lblStatus.Anchor = 'Bottom,Left,Right'
$lblStatus.Text = '先在蒙泰主窗口点右上角小叉关掉旧文档，并把排版列表清空。运行时不要动鼠标键盘，按 Esc 可以停止。双击一行可以看残留图片和缺 PSD 的文件名。'

$form.Controls.AddRange(@($lblDir, $txtDir, $btnPick, $btnRefresh, $grid, $lblName, $txtName, $btnCopy, $lblMethod, $cmbMethod, $btnStart, $btnStop, $chkTpf, $chkPrn, $lblStatus))

# ---------- helpers ----------
function Show-Info([string]$text) { [void][System.Windows.Forms.MessageBox]::Show($form, $text, '蒙泰批量排版') }

function Get-CheckedRows {
    return @($grid.Rows | Where-Object { $_.Cells[0].Value -eq $true })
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
    $txtDir.Text = $dir
    $script:Folders = Get-GofoFolders $dir
    $grid.Rows.Clear()
    $sent = Get-SentLog
    foreach ($f in $script:Folders) {
        $check = ($f.Status -eq 'ok' -or $f.Status -eq 'warn')
        $result = ''
        if ($sent.ContainsKey($f.Path)) { $check = $false; $result = "之前已发送（$($sent[$f.Path])）" }
        $i = $grid.Rows.Add($check, $f.Name, $f.PsdCount, $f.Leftover.Count, $f.MissingPsd.Count, $statusText[$f.Status], $result)
        $row = $grid.Rows[$i]
        $row.Tag = $f
        if ($f.Status -eq 'nonumber') { $row.ReadOnly = $true; $row.DefaultCellStyle.ForeColor = 'Gray' }
        elseif ($f.Status -eq 'error' -or $f.Status -eq 'empty') { $row.DefaultCellStyle.BackColor = 'MistyRose' }
        elseif ($f.Status -eq 'warn') { $row.DefaultCellStyle.BackColor = 'LightYellow' }
    }
    Update-SuggestedName
}

function Set-RowResult($row, [string]$text) {
    $row.Cells[6].Value = $text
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
            '结果'         = $row.Cells[6].Value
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
        foreach ($b in $bad) { $b.Cells[0].Value = $false }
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
    $done = 0
    $runError = $null
    try {
        foreach ($row in $rows) {
            $step = 0
            while ($true) {
                $failed = Invoke-FolderSteps $row $step
                if ($failed -lt 0) {
                    Set-RowResult $row '✓ 已发送'; $done++
                    Add-SentLog $row.Tag.Path
                    $row.Cells[0].Value = $false
                    break
                }
                Set-RowResult $row ("✗ " + $script:LastStepName + "：" + $script:LastError)
                if (Test-StopRequested) { throw 'stop' }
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
            }
        }
    } catch {
        if ($_.Exception.Message -ne 'stop') { $runError = $_.Exception.Message }
    } finally {
        $script:Running = $false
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
    $lblStatus.Text = $msg
    Update-SuggestedName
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
$btnCopy.Add_Click({ if ($txtName.Text) { [System.Windows.Forms.Clipboard]::SetText($txtName.Text) } })
$btnStart.Add_Click({ Start-Batch })
$btnStop.Add_Click({ $script:StopRequested = $true })
$grid.Add_CurrentCellDirtyStateChanged({ if ($grid.IsCurrentCellDirty) { $grid.CommitEdit('CurrentCellChange') } })
$grid.Add_CellValueChanged({ if ($_.ColumnIndex -eq 0 -and -not $script:Running) { Update-SuggestedName } })
$grid.Add_CellDoubleClick({
    if ($_.RowIndex -lt 0) { return }
    $f = $grid.Rows[$_.RowIndex].Tag
    $text = "残留图片（有同名 PSD，可以删）：`n" + ($(if ($f.Leftover.Count) { $f.Leftover -join "`n" } else { '无' })) +
            "`n`n缺 PSD 的图片：`n" + ($(if ($f.MissingPsd.Count) { $f.MissingPsd -join "`n" } else { '无' }))
    Show-Info $text
})

[void]$form.ShowDialog()
