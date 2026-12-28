# The window for picking or making a folder inside the tool, and the「存到」button of the main window. Looks and buttons from
# Main.ps1, everything that decides is in SaveTo.ps1.

function Wait-ForSaveFolder { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 30 }

# $mode 'today': the files of today go exactly into the picked folder. 'base': the folder that holds a date folder for every
# day, 当天打印文件. $start: opened first. $name: a folder offered in it although it is not there yet. Returns the path, or '' without
# a choice; in 'today' the automatic folder itself means "no choice by hand any more".
function Show-FolderPicker([string]$mode, [string]$start, [string]$name = '') {
    if ($script:PixelMode) { [MtWin]::LeaveRealPixels($script:PixelMode) }
    $d = New-Object System.Windows.Forms.Form
    try {
        $today = Get-Date; $auto = $(if ($mode -eq 'today') { Get-AutoDayFolder } else { '' }); $offer = $(if ($name) { Join-Path $start $name } else { $auto })
        $d.Text = $(if ($mode -eq 'today') { '今天的排版文件存到哪' } else { '每天的打印文件放在哪' }); $d.FormBorderStyle = 'Sizable'; $d.MaximizeBox = $true; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
        if ($form.Icon) { $d.Icon = $form.Icon }
        $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink; $d.KeyPreview = $true
        $d.ClientSize = New-Object System.Drawing.Size(720, 540); $d.MinimumSize = New-Object System.Drawing.Size(600, 420)

        $up = New-FlatButton '上一层' $false; $up.Width = 78; $up.Location = '20,14'
        $where = New-Text '' $boldFont $ink; $where.AutoSize = $false; $where.TextAlign = 'MiddleLeft'; $where.UseMnemonic = $false; $where.Location = '108,14'; $where.Size = New-Object System.Drawing.Size(592, 32); $where.Anchor = 'Top,Left,Right'
        $jump = New-Text '去：' $smallFont $grey; $jump.Location = '22,56'
        $places = New-Object System.Collections.ArrayList   # what the link says, the folder to open, the folder to mark in it
        if ($mode -eq 'today') {
            [void]$places.Add(@{ Text = '今天的文件夹'; Open = [string](Split-Path -Parent $auto); Mark = $auto })
            [void]$places.Add(@{ Text = '当天打印文件'; Open = $script:PrintFolder; Mark = '' })
        } elseif ($script:PrintFolder) { [void]$places.Add(@{ Text = '现在用的'; Open = $script:PrintFolder; Mark = '' }) }
        [void]$places.Add(@{ Text = '桌面'; Open = [Environment]::GetFolderPath('Desktop'); Mark = '' })
        [void]$places.Add(@{ Text = '这台电脑'; Open = ''; Mark = '' })
        [void]$places.Add(@{ Text = '用 Windows 的窗口找…'; Ask = $true })
        $links = @(foreach ($p in $places) { $l = New-TextLink $p.Text; $l.Font = $smallFont; $l.Tag = $p; $l })

        $card = New-Object MtCard; $card.Location = '20,84'; $card.Size = New-Object System.Drawing.Size(680, 262); $card.Anchor = 'Top,Bottom,Left,Right'
        $list = New-Object System.Windows.Forms.DataGridView; $list.Location = '10,8'; $list.Size = New-Object System.Drawing.Size(660, 246); $list.Anchor = 'Top,Bottom,Left,Right'
        $list.AllowUserToAddRows = $false; $list.AllowUserToDeleteRows = $false; $list.AllowUserToResizeRows = $false; $list.ReadOnly = $true; $list.ColumnHeadersVisible = $false
        $list.RowHeadersVisible = $false; $list.SelectionMode = 'FullRowSelect'; $list.MultiSelect = $false; $list.BorderStyle = 'None'; $list.BackgroundColor = $paper; $list.CellBorderStyle = 'None'; $list.StandardTab = $true
        $list.RowTemplate.Height = [int](32 * $uiScale); $list.DefaultCellStyle.BackColor = $paper; $list.DefaultCellStyle.ForeColor = $ink; $list.DefaultCellStyle.SelectionBackColor = [MtUi]::Selected; $list.DefaultCellStyle.SelectionForeColor = $ink
        $list.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(6, 0, 6, 0); $list.AlternatingRowsDefaultCellStyle.BackColor = [MtUi]::RowAlt
        foreach ($c in @(@('name', 68), @('note', 32))) { $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn; $col.Name = $c[0]; $col.AutoSizeMode = 'Fill'; $col.FillWeight = $c[1]; $col.SortMode = 'NotSortable'; [void]$list.Columns.Add($col) }
        $list.Columns['note'].DefaultCellStyle.ForeColor = $grey; $list.Columns['note'].DefaultCellStyle.Font = $smallFont
        $empty = New-Text '' $smallFont $grey; $empty.AutoSize = $false; $empty.TextAlign = 'MiddleCenter'; $empty.UseMnemonic = $false; $empty.Location = '10,8'; $empty.Size = $list.Size; $empty.Anchor = 'Top,Bottom,Left,Right'; $empty.Visible = $false
        $card.Controls.AddRange(@($empty, $list))

        $newLabel = New-Text '新建文件夹' $uiFont $grey; $newLabel.Location = '22,366'; $newLabel.Anchor = 'Bottom,Left'
        $newField = New-Object MtField; $newField.Location = '112,358'; $newField.Width = 300; $newField.Anchor = 'Bottom,Left,Right'; $box = $newField.Box; $box.Font = $uiFont; $box.ForeColor = $ink; $box.BackColor = $paper
        $make = New-FlatButton '新建' $false; $make.Width = 84; $make.Location = '422,359'; $make.Anchor = 'Bottom,Right'
        $newSay = New-Text '' $smallFont $errInk; $newSay.AutoSize = $false; $newSay.TextAlign = 'MiddleLeft'; $newSay.UseMnemonic = $false; $newSay.Location = '514,358'; $newSay.Size = New-Object System.Drawing.Size(186, 36); $newSay.Anchor = 'Bottom,Right'

        $target = New-Text '' $boldFont $ink; $target.AutoSize = $false; $target.UseMnemonic = $false; $target.TextAlign = 'MiddleLeft'; $target.Location = '22,400'; $target.Size = New-Object System.Drawing.Size(678, 26); $target.Anchor = 'Bottom,Left,Right'
        $note = New-Text '' $smallFont $grey; $note.AutoSize = $false; $note.UseMnemonic = $false; $note.Location = '22,427'; $note.Size = New-Object System.Drawing.Size(678, 66); $note.Anchor = 'Bottom,Left,Right'
        $back = New-FlatButton '改回自动' $false; $back.Width = 100; $back.Location = '20,496'; $back.Anchor = 'Bottom,Left'; $back.Visible = ($mode -eq 'today' -and [bool](Get-SaveTo))
        $no = New-FlatButton '取消' $false; $no.Width = 84; $no.Location = '470,496'; $no.Anchor = 'Bottom,Right'
        $yes = New-FlatButton '' $true; $yes.Width = 136; $yes.Location = '564,496'; $yes.Anchor = 'Bottom,Right'

        # At: the open folder, '' = the drives. Turn: a slow folder that was left meanwhile must not fill the list.
        $s = @{ At = ''; Turn = 0; Fill = $false; Busy = $false; Answer = '' }
        # What the button means: the name being written for a new folder, else the marked folder, else the open one.
        $pick = { $n = $box.Text.Trim(); if ($s.At -and $n -and -not (Get-NameProblem $n)) { $s.At.TrimEnd('\') + '\' + $n } elseif ($list.SelectedRows.Count) { [string]$list.SelectedRows[0].Tag } else { $s.At } }
        $say = {
            $p = & $pick
            $yes.Enabled = [bool]$p -and -not $s.Busy
            $width = $where.Width; $where.Text = $(if ($s.At) { Get-ShortPath $s.At { param($t) [System.Windows.Forms.TextRenderer]::MeasureText($t, $where.Font).Width -le $width } } else { '这台电脑' })
            if (-not $p) { $yes.Text = '存到这里'; $target.Text = '点开一个盘，选里面的文件夹'; $note.Text = ''; return }
            $goes = $p
            if ($mode -eq 'today') {
                $yes.Text = '存到这里'
                if (Test-SamePath $p $auto) { $note.ForeColor = $grey; $note.Text = '今天的日期文件夹，平时自动存在这里，不用每天选。' }
                else { $n = Get-SaveNote $p $script:PrintFolder $today; $note.Text = $n.Text; $note.ForeColor = $(if ($n.Warn) { $warnInk } else { $grey }) }
            } else {
                $yes.Text = '用这个文件夹'; $base = Get-PickedFolder $p; $goes = Get-DayFolderIn $base $today; $note.ForeColor = $grey
                $note.Text = "每天的日期文件夹都自动建在「$(Split-Path -Leaf $base)」里面，不用自己建。只要选一次，以后在「设置」里可以改。"
            }
            $width = $target.Width; $word = $(if ($mode -eq 'base' -and (Get-SaveTo)) { '不选别处时，今天会存到：' } else { '今天会存到：' })
            $target.Text = Get-ShortPath $goes { param($t) [System.Windows.Forms.TextRenderer]::MeasureText("$word$t", $target.Font).Width -le $width }
            $target.Text = "$word$($target.Text)"
        }
        # Opens a folder, or the nearest one around it that is there; $select: the folder inside it to mark.
        $open = {
            param([string]$path, [string]$select = '')
            $s.Turn++; $turn = $s.Turn; $newSay.Text = ''; $list.Visible = $false; $empty.Visible = $true; $empty.Text = '正在打开…'; $d.UseWaitCursor = $true
            $r = $null
            try {
                $end = (Get-Date).AddSeconds(15); $r = [MtDirs]::Start($path)
                while (-not $r.Done.IsCompleted -and (Get-Date) -lt $end) { Wait-ForSaveFolder; if ($s.Turn -ne $turn -or $d.IsDisposed) { return } }
            } finally { if (-not $d.IsDisposed) { $d.UseWaitCursor = $false } }
            $path = $r.Path; $s.At = $path; $s.Fill = $true
            try {
                $list.Rows.Clear()
                if (-not $r.Done.IsCompleted) { $empty.Text = '等了 15 秒没有反应，可能是网络盘没连上。' }
                elseif ($r.Error) { $empty.Text = "打不开：$($r.Error)" }
                else {
                    # Offered where it belongs, also before it is there; made when it is taken.
                    if ($offer -and $path -and (Test-SamePath $path (Split-Path -Parent $offer)) -and -not @($r.Items | Where-Object { Test-SamePath $_.Path $offer }).Count) {
                        $n = $list.Rows.Add((Split-Path -Leaf $offer), $(if ($mode -eq 'today') { '今天的，存的时候自动建' } else { '还没有，选它就新建' })); $list.Rows[$n].Tag = $offer
                    }
                    foreach ($i in $r.Items) { $n = $list.Rows.Add($i.Name, $i.Note); $list.Rows[$n].Tag = $i.Path; $list.Rows[$n].Cells['name'].ToolTipText = $i.Path }
                    $empty.Text = '里面还没有文件夹'
                }
                $list.Visible = ($list.Rows.Count -gt 0); $empty.Visible = -not $list.Visible
                $list.CurrentCell = $null; $list.ClearSelection()
                if ($select) { foreach ($row in $list.Rows) { if (Test-SamePath $row.Tag $select) { $list.CurrentCell = $row.Cells['name']; $row.Selected = $true; break } } }
            } finally { $s.Fill = $false }
            $up.Enabled = [bool]$path; $newField.Enabled = [bool]$path; $make.Enabled = [bool]$path
            & $say
        }
        $create = {
            if (-not $s.At -or $s.Busy) { return }
            $n = $box.Text.Trim(); $why = Get-NameProblem $n
            if (-not $why) { $p = Join-Path $s.At $n; $why = Get-PathProblem $p }
            if (-not $why) { try { [void][System.IO.Directory]::CreateDirectory($p) } catch { $why = "没建成：$($_.Exception.Message)" } }
            if ($why) { $newSay.Text = $why; return }
            $box.Text = ''
            & $open $s.At $p   # marked in the list, so the button below already means it
            if ($list.Visible) { [void]$list.Focus() }
        }
        $take = {
            if ($box.Text.Trim()) { $why = Get-NameProblem $box.Text; if ($why) { $newSay.Text = $why; return } }
            $p = & $pick; if (-not $p -or $s.Busy) { return }
            if ($mode -eq 'today' -and (Test-SamePath $p $auto)) { $s.Answer = $auto; $d.Close(); return }
            $s.Busy = $true; $yes.Enabled = $false; $d.UseWaitCursor = $true
            try { $why = Test-SaveFolder $p } finally { $s.Busy = $false; $d.UseWaitCursor = $false }
            if ($why) { & $say; $note.Text = "这里存不了：$why"; $note.ForeColor = $errInk; return }
            $s.Answer = $(if ($mode -eq 'today') { $p } else { Get-PickedFolder $p }); $d.Close()
        }

        $up.Add_Click({ if ($s.At) { $o = Split-Path -Parent $s.At; & $open ([string]$o) $s.At } })
        foreach ($l in $links) { $l.Add_LinkClicked({
            $p = $this.Tag; if (-not $p.Ask) { & $open $p.Open $p.Mark; return }
            $w = New-Object System.Windows.Forms.FolderBrowserDialog; $w.Description = '选一个文件夹'; if ($s.At) { $w.SelectedPath = $s.At }
            if ($w.ShowDialog($d) -eq 'OK') { & $open $w.SelectedPath }
        }) }
        $list.Add_SelectionChanged({ if (-not $s.Fill) { if ($box.Text) { $box.Text = '' }; & $say } })
        $list.Add_CellDoubleClick({ if ($_.RowIndex -ge 0) { & $open ([string]$list.Rows[$_.RowIndex].Tag) } })
        $list.Add_KeyDown({
            if ($_.KeyCode -eq 'Enter') { $_.Handled = $true; $_.SuppressKeyPress = $true; if ($list.SelectedRows.Count) { & $open ([string]$list.SelectedRows[0].Tag) } }
            elseif ($_.KeyCode -eq 'Back') { $_.Handled = $true; $up.PerformClick() }
        })
        $box.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.Handled = $true; $_.SuppressKeyPress = $true; & $create } })
        $box.Add_TextChanged({ $newSay.Text = ''; & $say })
        $make.Add_Click({ & $create })
        $yes.Add_Click({ & $take })
        $no.Add_Click({ $d.Close() })
        $back.Add_Click({ $s.Answer = $auto; $d.Close() })
        $d.Add_KeyDown({ if ($_.KeyCode -eq 'Escape') { $_.Handled = $true; $d.Close() } })
        $d.Add_FormClosing({ if ($s.Busy) { $_.Cancel = $true } else { $s.Turn++ } })
        $d.Add_Resize({ if ($s.At) { & $say } })
        $d.Controls.AddRange(@($up, $where, $jump) + $links + @($card, $newLabel, $newField, $make, $newSay, $target, $note, $back, $no, $yes))

        # Fitted to the screen first, then made larger with the display scaling (see Main.ps1).
        $area = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea; $by = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
        $w = [int][Math]::Min($d.Width, $area.Width / $by); $h = [int][Math]::Min($d.Height, $area.Height / $by)
        if ($by -gt 1 -or $w -lt $d.Width -or $h -lt $d.Height) { $d.MinimumSize = New-Object System.Drawing.Size(0, 0); $d.Size = New-Object System.Drawing.Size $w, $h }
        if ($by -gt 1) { try { $d.Scale((New-Object System.Drawing.SizeF $by, $by)) } catch { } }
        $x = $jump.Left + $jump.PreferredSize.Width; foreach ($l in $links) { $l.Location = New-Object System.Drawing.Point $x, $jump.Top; $x += $l.PreferredSize.Width + [int](14 * $uiScale) }
        $d.Add_Shown({
            $d.Location = New-Object System.Drawing.Point ([Math]::Max($area.Left, [Math]::Min($d.Left, $area.Right - $d.Width))), ([Math]::Max($area.Top, [Math]::Min($d.Top, $area.Bottom - $d.Height)))
            if ($mode -eq 'today') { & $open ([string](Split-Path -Parent $start)) $start } else { & $open $start $offer }
        })
        if (Get-Command Set-WindowLook -ErrorAction SilentlyContinue) { Set-WindowLook $d }
        [void]$d.ShowDialog($form)
        return $s.Answer
    } finally { $d.Dispose(); if ($script:PixelMode) { [void][MtWin]::EnterRealPixels() } }
}

# ---------- the「存到」button of the main window ----------
$script:SaveNow = @{ Path = ''; Hand = $false; Day = ''; State = '' }   # what the button shows

# Which folder is used now. Looks at the disk, so only when something may have changed.
function Show-SaveTo {
    $hand = Get-SaveTo
    $script:SaveNow = @{ Path = $(if ($hand) { $hand } elseif ($script:PrintFolder) { Get-AutoDayFolder } else { '' }); Hand = [bool]$hand; Day = (Get-DayKey); State = $script:FolderState }
    Set-SaveText
}
# The text that fits; again whenever the window gets wider or narrower.
function Set-SaveText {
    if ($form.WindowState -eq 'Minimized') { return }
    # Sizes are set the way the main window was made, see Set-StatusRoom.
    if ($script:PixelMode) { [MtWin]::LeaveRealPixels($script:PixelMode); try { Set-SaveTextNow } finally { [void][MtWin]::EnterRealPixels() } } else { Set-SaveTextNow }
}
function Set-SaveTextNow {
    $n = $script:SaveNow; $k = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
    $right = $cardRun.ClientSize.Width - [int](18 * $k)
    if ([MtLook]::On -and $script:SaveRight) { $right = $script:SaveRight }   # the other looks have the tick boxes beside it
    $btnSave.Width = [Math]::Max([int](60 * $k), $right - $btnSave.Left)
    if (-not $script:SaveTip) { $script:SaveTip = New-Object System.Windows.Forms.ToolTip }
    if (-not $n.Path) { $btnSave.Text = $(if ($n.State -eq 'found') { '还没定，点这里选' } else { '正在找…' }); $script:SaveTip.SetToolTip($btnSave, ''); return }
    $room = $btnSave.Width - [int](20 * $uiScale); $font = $btnSave.Font; $tail = $(if ($n.Hand) { '（只管今天）' } else { '' })
    # Inside 当天打印文件 the last two parts say enough.
    $shown = $(if ($n.Hand) { $n.Path } else { Join-Path (Split-Path -Leaf (Split-Path -Parent $n.Path)) (Split-Path -Leaf $n.Path) })
    $btnSave.Text = ((Get-ShortPath $shown { param($t) [System.Windows.Forms.TextRenderer]::MeasureText("$t$tail", $font).Width -le $room }) + $tail).Replace('&', '&&')
    $script:SaveTip.SetToolTip($btnSave, "排版文件和打印文件存到：`n$($n.Path)`n$(if ($n.Hand) { '自己选的，只管今天。' } else { '每天自动换成当天的日期文件夹。' })`n点一下可以换，也可以新建文件夹。")
}

# After the folder changed: the running number of the name depends on what is in it.
function Update-SaveTo {
    Show-SaveTo
    if ($txtName.Text -eq $script:LastSuggested) { Update-SuggestedName }
}

function Start-SavePick {
    if ($script:Busy) { return }
    Wait-PrintFolder
    if ($script:FolderState -ne 'settled') { Request-PrintFolder; Show-SaveTo; return }
    $p = Show-FolderPicker 'today' (Get-DayFolder)
    if (-not $p) { Show-SaveTo; return }   # a folder may have been made in the meantime
    Use-SaveTo $p
    $lblStatus.Text = $(if (Get-SaveTo) { "今天会存到：$p`n只管今天，明天自动存回当天的日期文件夹。" } else { "会存到：$p" }); $lblStatus.ForeColor = $ink
}
function Use-SaveTo([string]$path) {
    if (Test-SamePath $path (Get-AutoDayFolder)) { Set-SaveTo '' } else { Set-SaveTo $path }
    Update-SaveTo
}

# Every second from the window and before a run. Returns what to say when a folder picked by hand is not used any more
# because a new day has begun, else ''.
function Step-SaveTo {
    $old = $script:SaveTo
    if ($old -and $old.Day -ne (Get-DayKey)) {
        Set-SaveTo ''; Update-SaveTo
        return "上次选的「$(Split-Path -Leaf $old.Path)」只管那一天，今天存回$(if ($script:FolderState -eq 'settled') { "：$(Get-DayFolder)" } else { '当天的日期文件夹。' })"
    }
    if ($script:SaveNow.Day -ne (Get-DayKey)) { Update-SaveTo } elseif ($script:SaveNow.State -ne $script:FolderState) { Show-SaveTo }
    return ''
}

# Before a run: the folder the files will go to, made when it was not there yet. '' = do not start. The run keeps this
# folder also when it goes on past midnight.
function Confirm-SaveTo {
    $day = Get-DayFolder; $why = Test-SaveFolder $day
    if (-not $why) { return $day }
    if ((Show-Ask "排版文件存不进这个文件夹：`n$day`n$why`n`n【是】另选一个；`n【否】先不开始。" 'YesNo' 'Warning') -ne 'Yes') { return '' }
    $p = Show-FolderPicker 'today' $day
    if (-not $p -or (Test-SamePath $p $day)) { return '' }
    Use-SaveTo $p
    return $(if (Test-SaveFolder $p) { '' } else { $p })
}
