# The window for sorting a mixed folder into group folders. Looks and buttons from Main.ps1, the work is in Sort.ps1.
# It has nothing to do with laying out: the list, the ticks and the document name of the main window stay as they are.

$script:SortDir = ''   # picked last

# 分成 八组 5 个、九组 4 个
function Get-SortCounts($items) {
    $keys = @(Get-SortedKeys @($items | ForEach-Object { $_.Key } | Select-Object -Unique))
    return (@($keys | ForEach-Object { $k = $_; "$(Get-GroupLabel $k) $(@($items | Where-Object { $_.Key -eq $k }).Count) 个" }) -join '、')
}
function Start-SortWindow {
    if ($script:Busy) { return }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择要整理的文件夹（里面几个组的订单文件夹混在一起）'
    $dlg.ShowNewFolderButton = $false
    $start = $(if ($script:SortDir) { $script:SortDir } else { $script:GroupDir }); if ($start) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog($form) -ne 'OK') { return }
    Show-SortFor $dlg.SelectedPath
}

function Show-SortFor([string]$dir) {
    $script:SortDir = $dir
    $form.UseWaitCursor = $true; [System.Windows.Forms.Application]::DoEvents()
    try { $plan = Get-SortPlan $dir } catch { Show-Info "这个文件夹打不开：$dir`n$($_.Exception.Message)"; return } finally { $form.UseWaitCursor = $false }
    if ($plan.TooMany) { Show-Info "「$(Split-Path -Leaf $dir)」里面文件夹太多，看着不像放订单的地方。`n请选直接放着订单文件夹的那一个。什么都没动。"; return }
    $go = @($plan.Items | Where-Object { $_.To })
    if ($go.Count -eq 0) {
        $t = $(if ($plan.Items.Count) { '这里没有要分的，什么都没动。' } else { '这里没看到订单文件夹，什么都没动。' })
        $why = @($plan.Items | Group-Object Why)
        if ($why.Count) { $t += "`n`n" + (@($why | ForEach-Object { "$($_.Name)：$($_.Count) 个$(if ($_.Name -match '认不准|没写|同名') { "`n" + ((@($_.Group | Select-Object -First 8 | ForEach-Object { "    $($_.Name)" })) -join "`n") })" }) -join "`n") }
        if ($plan.Closed.Count) { $t += "`n`n这些打不开，没看：`n" + ((@($plan.Closed | Select-Object -First 5)) -join "`n") }
        Show-Info $t
        return
    }
    Show-SortWindow $plan
}

function New-SortGrid {
    $g = New-Object System.Windows.Forms.DataGridView
    $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false; $g.AllowUserToResizeRows = $false; $g.ReadOnly = $true
    $g.RowHeadersVisible = $false; $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false; $g.BorderStyle = 'None'
    $g.BackgroundColor = $paper; $g.CellBorderStyle = 'None'; $g.ColumnHeadersBorderStyle = 'None'; $g.EnableHeadersVisualStyles = $false
    $g.ColumnHeadersHeightSizeMode = 'DisableResizing'; $g.ColumnHeadersHeight = [int](32 * $uiScale); $g.RowTemplate.Height = [int](30 * $uiScale)
    $g.ColumnHeadersDefaultCellStyle.BackColor = $paper; $g.ColumnHeadersDefaultCellStyle.ForeColor = $grey; $g.ColumnHeadersDefaultCellStyle.SelectionBackColor = $paper; $g.ColumnHeadersDefaultCellStyle.Font = $smallFont
    $g.DefaultCellStyle.BackColor = $paper; $g.DefaultCellStyle.ForeColor = $ink; $g.DefaultCellStyle.SelectionBackColor = [MtUi]::Selected; $g.DefaultCellStyle.SelectionForeColor = $ink
    $g.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(6, 0, 6, 0); $g.AlternatingRowsDefaultCellStyle.BackColor = [MtUi]::RowAlt
    foreach ($c in @(@('name', '文件夹', 50), @('to', '放到', 22), @('state', '说明', 28))) {
        $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
        $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.AutoSizeMode = 'Fill'; $col.FillWeight = $c[2]; $col.SortMode = 'NotSortable'
        [void]$g.Columns.Add($col)
    }
    return $g
}

function Show-SortWindow($plan) {
    $go = @($plan.Items | Where-Object { $_.To } | Sort-Object { Get-GroupRank $_.Key }, Key, { if (($_.Name -split '[，,]', 2)[0] -match '-(\d{1,9})\s*$') { [int]$Matches[1] } else { [int]::MaxValue } }, Name)
    $stay = @($plan.Items | Where-Object { -not $_.To } | Sort-Object { $_.Why -match '丙、丁|已经分好|已经在' }, Why, Name)
    $unsure = @($stay | Where-Object { $_.Why -notmatch '丙、丁|已经分好|已经在' })
    $d = New-Object System.Windows.Forms.Form
    try {
        $d.Text = '整理分组'; $d.FormBorderStyle = 'Sizable'; $d.MaximizeBox = $true; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
        if ($form.Icon) { $d.Icon = $form.Icon }
        $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink
        $d.ClientSize = New-Object System.Drawing.Size(860, 560); $d.MinimumSize = New-Object System.Drawing.Size(620, 380)
        $head = New-Text "分成 $(Get-SortCounts $go)" $boldFont $ink; $head.AutoSize = $false; $head.AutoEllipsis = $true; $head.Location = '22,12'; $head.Size = New-Object System.Drawing.Size(816, 28); $head.Anchor = 'Top,Left,Right'
        $where = New-Text $plan.Root $smallFont $grey; $where.AutoSize = $false; $where.AutoEllipsis = $true; $where.Location = '22,41'; $where.Size = New-Object System.Drawing.Size(816, 26); $where.Anchor = 'Top,Left,Right'
        $card = New-Object MtCard; $card.Location = '20,70'; $card.Size = New-Object System.Drawing.Size(820, 380); $card.Anchor = 'Top,Bottom,Left,Right'
        $list = New-SortGrid; $list.Location = '10,8'; $list.Size = New-Object System.Drawing.Size(800, 364); $list.Anchor = 'Top,Bottom,Left,Right'
        $card.Controls.Add($list)
        $bar = New-Object MtProgress; $bar.Location = '22,462'; $bar.Width = 816; $bar.Anchor = 'Bottom,Left,Right'; $bar.Visible = $false
        $say = New-Text '' $smallFont $grey; $say.AutoSize = $false; $say.Location = '22,474'; $say.Size = New-Object System.Drawing.Size(816, 40); $say.Anchor = 'Bottom,Left,Right'
        $yes = New-FlatButton '开始分' $true; $yes.Width = 120; $yes.Location = '720,518'; $yes.Anchor = 'Bottom,Right'
        $no = New-FlatButton '先不分' $false; $no.Width = 90; $no.Location = '622,518'; $no.Anchor = 'Bottom,Right'
        $undo = New-FlatButton '撤回' $false; $undo.Width = 90; $undo.Location = '20,518'; $undo.Anchor = 'Bottom,Left'; $undo.Visible = $false

        # The group first, so that it can be read also in a narrow window; where it is only when there are several places.
        $places = @($go | ForEach-Object { Split-Path -Parent (Split-Path -Parent $_.To) } | Select-Object -Unique)
        foreach ($i in $go) {
            $to = Split-Path -Parent $i.To; $t = Split-Path -Leaf $to
            if ($places.Count -gt 1) { $t += "（$(Split-Path -Leaf (Split-Path -Parent $to)) 里）" }
            $n = $list.Rows.Add($i.Name, $t, ''); $list.Rows[$n].Cells['to'].ToolTipText = $to
            $list.Rows[$n].Tag = $i; $list.Rows[$n].Cells['name'].ToolTipText = $i.Path
        }
        foreach ($i in $stay) {
            $n = $list.Rows.Add($i.Name, '不动', $i.Why); $r = $list.Rows[$n]; $r.Tag = $i; $r.Cells['name'].ToolTipText = $i.Path; $r.Cells['state'].ToolTipText = $i.Why
            $r.DefaultCellStyle.ForeColor = $(if ($unsure -contains $i) { $warnInk } else { $grey })
        }
        foreach ($f in @($plan.Loose | Select-Object -First 200)) { $n = $list.Rows.Add((Split-Path -Leaf $f), '不动', '单独的文件，不在订单文件夹里'); $list.Rows[$n].DefaultCellStyle.ForeColor = $grey; $list.Rows[$n].Cells['name'].ToolTipText = $f }
        foreach ($f in $plan.Closed) { $n = $list.Rows.Add((Split-Path -Leaf $f), '不动', '打不开，没看里面'); $list.Rows[$n].DefaultCellStyle.ForeColor = $warnInk; $list.Rows[$n].Cells['name'].ToolTipText = $f }
        $t = '文件夹是整个挪过去，不复制、不改名、不覆盖。点「开始分」之前什么都不动。'
        if ($unsure.Count) { $t = "有 $($unsure.Count) 个分不了，留在原处（橙色的）。`n$t" }
        # A .tpf holds the full path of every picture.
        $sent = Get-SentLog; $laid = @($go | Where-Object { $sent.ContainsKey($_.Path) })
        if ($laid.Count) { $t = "有 $($laid.Count) 个已经排过版：挪走以后，蒙泰再打开以前存的 .tpf 可能找不到图，要重打的先别分。`n$t"; $say.ForeColor = $warnInk }
        $say.Text = $t

        $s = @{ Step = 'ask'; Open = $plan.Root }
        $yes.Add_Click({
            if ($s.Step -eq 'done') { $d.Close(); return }
            if ($s.Step -ne 'ask') { return }
            $say.ForeColor = $grey; $s.Step = 'busy'; $yes.Enabled = $false; $no.Enabled = $false; $bar.Visible = $true; $script:Busy = $true
            $plan.Items = $go
            $r = $null; $err = ''
            try {
                $r = Invoke-Sort $plan {
                    param($n, $why)
                    $list.Rows[$n].Cells['state'].Value = $(if ($why) { $why } else { '✓ 分好了' })
                    $list.Rows[$n].Cells['state'].ToolTipText = $why
                    if ($why) { $list.Rows[$n].DefaultCellStyle.ForeColor = $errInk }
                    $bar.Value = ($n + 1) / $go.Count; $say.Text = "正在分 $($n + 1) / $($go.Count)…"
                    try { $list.FirstDisplayedScrollingRowIndex = [Math]::Max(0, $n - 6) } catch { }
                    [System.Windows.Forms.Application]::DoEvents()
                }
            } catch { $err = $_.Exception.Message } finally { $script:Busy = $false }
            if ($r) { Update-MovedRows $r.Moved }
            $yes.Enabled = $true; $no.Enabled = $true; $s.Step = 'done'; $yes.Text = '完成'
            if ($err) {
                $head.Text = '没有分成'; $head.ForeColor = $errInk; $say.Text = "$err`n订单文件夹都是整个挪的，不会只挪一半。"; $say.ForeColor = $errInk
            } else {
                $t = Get-SortResult $r '分好了'
                $head.Text = $t.Head; $say.Text = $t.Text
                if ($t.Bad) { $head.ForeColor = $errInk; $say.ForeColor = $errInk } elseif ($r.Left.Count) { $head.ForeColor = $warnInk }
                $to = @($go | ForEach-Object { Split-Path -Parent (Split-Path -Parent $_.To) } | Select-Object -Unique); if ($to.Count -eq 1) { $s.Open = $to[0] }
            }
            $no.Text = '打开文件夹'; $no.Width = [int](110 * $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })); $no.Left = $yes.Left - $no.Width - 10
            $undo.Visible = ($null -ne (Get-SortUndo))
        })
        $no.Add_Click({ if ($s.Step -eq 'done') { try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $s.Open) } catch { } } elseif ($s.Step -eq 'ask') { $d.Close() } })
        $undo.Add_Click({ if ($s.Step -eq 'done' -and (Start-SortUndo)) { $d.Close() } })
        $d.Add_FormClosing({ if ($s.Step -eq 'busy') { $_.Cancel = $true } })
        $d.Controls.AddRange(@($head, $where, $card, $bar, $say, $undo, $no, $yes))
        # Fitted to the screen first, then made larger with the display scaling (see Main.ps1).
        $area = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea; $by = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
        $w = [int][Math]::Min($d.Width, $area.Width / $by); $h = [int][Math]::Min($d.Height, $area.Height / $by)
        if ($by -gt 1 -or $w -lt $d.Width -or $h -lt $d.Height) { $d.MinimumSize = New-Object System.Drawing.Size(0, 0); $d.Size = New-Object System.Drawing.Size $w, $h }
        if ($by -gt 1) { try { $d.Scale((New-Object System.Drawing.SizeF $by, $by)) } catch { } }
        $d.Add_Shown({
            $list.ClearSelection()
            $d.Location = New-Object System.Drawing.Point ([Math]::Max($area.Left, [Math]::Min($d.Left, $area.Right - $d.Width))), ([Math]::Max($area.Top, [Math]::Min($d.Top, $area.Bottom - $d.Height)))
        })
        Set-WindowLook $d
        [void]$d.ShowDialog($form)
    } finally { $d.Dispose() }
}

# What to say afterwards. Bad = something does not add up.
function Get-SortResult($r, [string]$word) {
    $wrong = @($r.Bad) + @($r.Lost | Where-Object { $_ })
    $head = "$word，$($r.Moved.Count) 个文件夹"
    if ($r.Left.Count) { $head += "，还有 $($r.Left.Count) 个没动" }
    if ($wrong.Count) { return @{ Bad = $true; Head = "$head，有 $($wrong.Count) 处对不上，请看一下"; Text = (@($wrong | Select-Object -First 3) -join "`n") } }
    if ($r.Note) { return @{ Bad = $true; Head = $head; Text = "每个挪过去的文件夹都核对过。$($r.Note)" } }
    $text = "核对过了：$($r.Files) 个文件都在，名字和大小跟原来一样。"
    if ($r.Left.Count) { $text += "`n没动的还完整地留在原处，处理好后再点一次「整理分组」。" }
    return @{ Bad = $false; Head = $head; Text = $text }
}

# Puts the last sorting back. Returns $true when it was done.
function Start-SortUndo {
    if ($script:Busy) { return $false }
    $j = Get-SortUndo
    if ($null -eq $j) { Show-Info '没有可以撤回的整理。'; return $false }
    $names = (@($j.Moves | Select-Object -First 8 | ForEach-Object { Split-Path -Leaf $_.To }) -join "`n"); if ($j.Moves.Count -gt 8) { $names += "`n…" }
    if ((Show-Ask "把这 $($j.Moves.Count) 个文件夹放回原来的地方吗？`n$($j.Root)`n`n$names" 'YesNo' 'Question') -ne 'Yes') { return $false }
    $script:Busy = $true
    try { $r = Undo-Sort { [System.Windows.Forms.Application]::DoEvents() } } catch { Show-Info "没有撤回：$($_.Exception.Message)"; return $false } finally { $script:Busy = $false }
    if ($null -eq $r) { return $false }
    Update-MovedRows $r.Moved
    $t = Get-SortResult $r '放回去了'
    $left = $(if ($r.Left.Count) { "`n`n没放回去的：`n" + (@($r.Left | Select-Object -First 8 | ForEach-Object { "$(Split-Path -Leaf $_.From)：$($_.Why)" }) -join "`n") } else { '' })
    Show-Info "$($t.Head)。`n$($t.Text)$left"
    return $true
}

# The sorted folder may be the one open in the main window: its rows go on pointing at the same orders in their new place.
function Update-MovedRows($moved) {
    $to = @{}; foreach ($m in @($moved)) { $to[$m.From] = $m.To }
    if ($to.Count -eq 0) { return }
    foreach ($f in @($script:Folders)) {
        if ($f.LaidTwin -and $to.ContainsKey($f.LaidTwin)) { $f.LaidTwin = $to[$f.LaidTwin] }
        if (-not $to.ContainsKey($f.Path)) { continue }
        $old = $f.Path; $f.Path = $to[$old]
        $f.PsdFiles = [string[]]@($f.PsdFiles | ForEach-Object { $f.Path + $_.Substring($old.Length) })
    }
    if ($script:Groups) { Update-MovedGroups; return }   # an order may now belong under another group
    if (-not $script:LaidShown) { Request-LaidScan }   # a look that is under way still has the old places
}
