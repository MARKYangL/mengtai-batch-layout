# The window for sorting a mixed folder into group folders, and for dividing the groups into parts of the same size. Looks
# and buttons from Main.ps1, the work is in Sort.ps1 and Split.ps1.
# It has nothing to do with laying out: the list, the ticks and the document name of the main window stay as they are.

$script:SortDir = ''   # picked last
$script:SplitLast = 0   # how many parts were chosen last, kept in split_parts.txt

# 分成 八组 5 个、九组 4 个
function Get-SortCounts($items) {
    $keys = @(Get-SortedKeys @($items | ForEach-Object { $_.Key } | Select-Object -Unique))
    return (@($keys | ForEach-Object { $k = $_; "$(Get-GroupLabel $k) $(@($items | Where-Object { $_.Key -eq $k }).Count) 个" }) -join '、')
}
function Start-SortWindow {
    if ($script:Busy) { return }
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选择要整理的文件夹：几个组混在一起的，或者放着几个组的（比如 12.28）'
    $dlg.ShowNewFolderButton = $false
    $start = $(if ($script:SortDir) { $script:SortDir } else { $script:GroupDir }); if ($start) { $dlg.SelectedPath = $start }
    if ($dlg.ShowDialog($form) -ne 'OK') { return }
    Show-SortFor $dlg.SelectedPath
}

# Both ways to tidy the folder: every group in a folder of its own, or whole groups divided into parts of the same size.
function Get-SortPlans([string]$dir, [string]$want) {
    $form.UseWaitCursor = $true; [System.Windows.Forms.Application]::DoEvents()
    try { return @{ Sort = Get-SortPlan $dir $want; Split = Get-SplitPlan $dir $want } } finally { $form.UseWaitCursor = $false }
}
function Show-SortFor([string]$dir) {
    $script:SortDir = $dir
    try { $both = Get-SortPlans $dir '' } catch { Show-Info "这个文件夹打不开：$dir`n$($_.Exception.Message)"; return }
    $plan = $both.Sort; $can = Test-CanSplit $both.Split
    if ($plan.TooMany -and -not $can) { Show-Info "「$(Split-Path -Leaf $dir)」里面文件夹太多，看着不像放订单的地方。`n请选直接放着订单文件夹的那一个。什么都没动。"; return }
    if (-not $can -and -not @($plan.Items | Where-Object { $_.To }).Count) {
        $t = $(if ($plan.Items.Count) { '这里没有要分的，什么都没动。' } else { '这里没看到订单文件夹，什么都没动。' })
        $why = @($plan.Items | Group-Object Why)
        if ($why.Count) { $t += "`n`n" + (@($why | ForEach-Object { "$($_.Name)：$($_.Count) 个$(if ($_.Name -match '认不准|没写|同名') { "`n" + ((@($_.Group | Select-Object -First 8 | ForEach-Object { "    $($_.Name)" })) -join "`n") })" }) -join "`n") }
        if ($both.Split.Parts) { $t += "`n`n已经分成 $($both.Split.Parts) 份了。要重新分，先在「设置」里点「撤回上次整理分组」，或者把里面的组文件夹拿出来。" }
        elseif ($both.Split.Groups.Count -eq 1) { $t += "`n`n只有一个组，不拆组就没法按大小均分。" }
        if ($plan.Closed.Count) { $t += "`n`n这些打不开，没看：`n" + ((@($plan.Closed | Select-Object -First 5)) -join "`n") }
        Show-Info $t
        return
    }
    Show-SortWindow $both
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
    foreach ($c in @(@('name', '文件夹', 50), @('to', '放到', 18), @('state', '说明', 32))) {
        $col = New-Object System.Windows.Forms.DataGridViewTextBoxColumn
        $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.AutoSizeMode = 'Fill'; $col.FillWeight = $c[2]; $col.SortMode = 'NotSortable'
        [void]$g.Columns.Add($col)
    }
    return $g
}

# What is in a folder that is there already: 已有「八组」，12 个单. Late = it was last changed before today, and nothing around it
# says the day, so it may be the folder of another day.
function Get-IntoNote([string]$path) {
    $d = New-Object System.IO.DirectoryInfo $path
    if (-not $d.Exists) { return $null }
    $n = 0; try { $n = @(Get-SubFolders $path).Count } catch { }
    $late = $d.LastWriteTime.Date -lt (Get-Date).Date -and -not (Test-InDay $d)
    return @{ Text = "已有「$($d.Name)」，$n 个单$(if ($late) { "，$($d.LastWriteTime.ToString('M.d')) 的" })"; Late = $late }
}
# What will keep the mixed folder from going away, or ''. $names: what is known to stay in it.
function Get-StayText([string]$root, [int]$orders, [int]$others) {
    $t = @(); if ($orders) { $t += "$orders 个没分的单" }; if ($others) { $t += "$others 个别的文件或文件夹" }
    if (-not $t.Count) { return '' }
    return "「$(Split-Path -Leaf $root)」会留着，里面还有 $($t -join '、')。"
}

function Show-SortWindow($both) {
    $d = New-Object System.Windows.Forms.Form
    try {
        $d.Text = '整理分组'; $d.FormBorderStyle = 'Sizable'; $d.MaximizeBox = $true; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
        if ($form.Icon) { $d.Icon = $form.Icon }
        $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink
        $d.ClientSize = New-Object System.Drawing.Size(860, 600); $d.MinimumSize = New-Object System.Drawing.Size(660, 440)
        $how = New-Object MtSegment; $how.Items = [string[]]@('分进各组', '按大小均分'); $how.Font = $uiFont; $how.Location = '20,14'; $how.Width = 230
        $ask = New-Text '分成几份' $uiFont $grey; $ask.AutoSize = $false; $ask.TextAlign = 'MiddleRight'; $ask.Location = '262,14'; $ask.Size = New-Object System.Drawing.Size(80, 32)
        $many = New-Object MtSegment; $many.Font = $uiFont; $many.Location = '350,14'; $many.Width = 60
        $head = New-Text '' $boldFont $ink; $head.AutoSize = $false; $head.AutoEllipsis = $true; $head.Location = '22,56'; $head.Size = New-Object System.Drawing.Size(816, 28); $head.Anchor = 'Top,Left,Right'
        $where = New-Text '' $smallFont $grey; $where.AutoSize = $false; $where.AutoEllipsis = $true; $where.Location = '22,85'; $where.Size = New-Object System.Drawing.Size(816, 26); $where.Anchor = 'Top,Left,Right'
        $card = New-Object MtCard; $card.Location = '20,114'; $card.Size = New-Object System.Drawing.Size(820, 352); $card.Anchor = 'Top,Bottom,Left,Right'
        $orders = New-SortGrid; $orders.Location = '10,8'; $orders.Size = New-Object System.Drawing.Size(800, 336); $orders.Anchor = 'Top,Bottom,Left,Right'
        $parts = New-PlanGrid @(@('on', '', 40), @('name', '组', -34), @('count', '单', 64), @('size', '大小', 96), @('state', '说明', -66)); $parts.Location = '10,8'; $parts.Size = New-Object System.Drawing.Size(800, 336); $parts.Anchor = 'Top,Bottom,Left,Right'
        $parts.ReadOnly = $false; $parts.EditMode = 'EditProgrammatically'   # as in PlansUi.ps1
        foreach ($c in 'count', 'size') { $parts.Columns[$c].DefaultCellStyle.Alignment = 'MiddleRight'; $parts.Columns[$c].HeaderCell.Style.Alignment = 'MiddleRight' }
        [MtUi]::UseRoundChecks($parts, 0)
        $card.Controls.AddRange(@($orders, $parts))
        $bar = New-Object MtProgress; $bar.Location = '22,475'; $bar.Width = 816; $bar.Anchor = 'Bottom,Left,Right'; $bar.Visible = $false
        $say = New-Text '' $smallFont $grey; $say.AutoSize = $false; $say.Location = '22,484'; $say.Size = New-Object System.Drawing.Size(816, 68); $say.Anchor = 'Bottom,Left,Right'
        $yes = New-FlatButton '开始分' $true; $yes.Width = 120; $yes.Location = '720,556'; $yes.Anchor = 'Bottom,Right'
        $no = New-FlatButton '先不分' $false; $no.Width = 90; $no.Location = '622,556'; $no.Anchor = 'Bottom,Right'
        $undo = New-FlatButton '撤回' $false; $undo.Width = 90; $undo.Location = '20,556'; $undo.Anchor = 'Bottom,Left'; $undo.Visible = $false
        $side = New-Object MtSwitch; $side.Location = '20,559'; $side.Width = 440; $side.BackColor = [MtUi]::Bg; $side.Anchor = 'Bottom,Left'; $side.Visible = $false

        $s = @{ Step = 'ask'; Open = $both.Sort.Root; Both = $both; Go = @(); Rows = @{}; Fill = $false }

        # ----- every group in a folder of its own -----
        $showSort = {
            $plan = $s.Both.Sort
            $s.Go = @($plan.Items | Where-Object { $_.To } | Sort-Object { Get-GroupRank $_.Key }, Key, { if (($_.Name -split '[，,]', 2)[0] -match '-(\d{1,9})\s*$') { [int]$Matches[1] } else { [int]::MaxValue } }, Name)
            $go = $s.Go
            $stay = @($plan.Items | Where-Object { -not $_.To } | Sort-Object { $_.Why -match '丙、丁|已经分好|已经在' }, Why, Name)
            $unsure = @($stay | Where-Object { $_.Why -notmatch '丙、丁|已经分好|已经在' })
            $head.Text = $(if ($go.Count) { "分成 $(Get-SortCounts $go)" } else { '每个组都在自己的文件夹里了，没有要分的' })
            # The group first, so that it can be read also in a narrow window; where it is only when there are several places.
            $places = @($go | ForEach-Object { Split-Path -Parent (Split-Path -Parent $_.To) } | Select-Object -Unique)
            $where.Text = $(if ($places.Count -eq 1) { "放到 $($places[0])" } else { $plan.Root })
            $orders.Rows.Clear(); $into = @{}; $late = $false
            foreach ($i in $go) {
                $to = Split-Path -Parent $i.To; $t = Split-Path -Leaf $to
                if ($places.Count -gt 1) { $t += "（$(Split-Path -Leaf (Split-Path -Parent $to)) 里）" }
                if (-not $into.ContainsKey($to)) { $into[$to] = Get-IntoNote $to }
                $w = $into[$to]
                $n = $orders.Rows.Add($i.Name, $t, $(if ($w) { $w.Text } else { '' })); $r = $orders.Rows[$n]
                $r.Tag = $i; $r.Cells['name'].ToolTipText = $i.Path; $r.Cells['to'].ToolTipText = $to
                if ($w) { $r.Cells['state'].ToolTipText = "$($w.Text)`n放进这个文件夹，里面原来的不动，同名的不覆盖"; $r.Cells['state'].Style.ForeColor = $(if ($w.Late) { $late = $true; $warnInk } else { $grey }) }
            }
            foreach ($i in $stay) {
                $n = $orders.Rows.Add($i.Name, '不动', $i.Why); $r = $orders.Rows[$n]; $r.Tag = $i; $r.Cells['name'].ToolTipText = $i.Path; $r.Cells['state'].ToolTipText = $i.Why
                $r.DefaultCellStyle.ForeColor = $(if ($unsure -contains $i) { $warnInk } else { $grey })
            }
            foreach ($f in @($plan.Loose | Select-Object -First 200)) { $n = $orders.Rows.Add((Split-Path -Leaf $f), '不动', '单独的文件，不在订单文件夹里'); $orders.Rows[$n].DefaultCellStyle.ForeColor = $grey; $orders.Rows[$n].Cells['name'].ToolTipText = $f }
            foreach ($f in $plan.Closed) { $n = $orders.Rows.Add((Split-Path -Leaf $f), '不动', '打不开，没看里面'); $orders.Rows[$n].DefaultCellStyle.ForeColor = $warnInk; $orders.Rows[$n].Cells['name'].ToolTipText = $f }
            $t = @(); $warn = $false
            if ($late) { $t += '橙色的组文件夹不是今天的，会混在一起。不想混就先把旧的改个名字。'; $warn = $true }
            if ($unsure.Count) { $t += "有 $($unsure.Count) 个分不了，留在原处（橙色的）。" }
            $empty = @()
            foreach ($g in $plan.Gone) { $k = Get-StayText $g @($stay | Where-Object { $_.In -eq $g }).Count (@($plan.Loose | Where-Object { (Split-Path -Parent $_) -eq $g }).Count + @(Get-SubFolders $g | Where-Object { $x = $_.FullName; -not @($plan.Items | Where-Object { $_.Path -eq $x }).Count }).Count); if ($k) { $t += $k } else { $empty += Split-Path -Leaf $g } }
            if ($empty.Count) { $where.Text += "　「$($empty -join '、')」空了会自动删掉" }
            return @{ Text = $t; Warn = $warn; Moves = @($go | ForEach-Object { $_.Path }) }
        }
        # ----- whole groups in parts of about the same size -----
        $showParts = {
            $plan = $s.Both.Split; $s.Rows = @{}
            Set-SplitParts $plan $s.Choices[$many.SelectedIndex]
            $b = Get-SplitBalance $plan; $head.Text = $b.Text
            $where.Text = "放到 $($plan.Base)"
            $parts.Rows.Clear(); $missing = 0; $late = @{}
            foreach ($p in Get-SplitParts $plan) {
                $n = $parts.Rows.Add($false, $p.Name, $p.Orders, (Get-SizeText $p.Size), $(if ($p.Groups.Count) { "$($p.Groups.Count) 个组" } else { '没有组' })); $r = $parts.Rows[$n]
                $r.Cells['on'].Tag = 'none'; $r.DefaultCellStyle.BackColor = $groupPaper; $r.DefaultCellStyle.Font = $boldFont
                foreach ($g in $p.Groups) { & $addGroup $g }
            }
            foreach ($g in @($plan.Groups | Where-Object { -not $_.Part })) { & $addGroup $g }
            foreach ($l in @($plan.Stuck) + @($plan.Left | Sort-Object { -not $_.Order }, { $_.Name })) {
                $n = $parts.Rows.Add($false, $l.Name, '', '', "不动，$($l.Why)"); $r = $parts.Rows[$n]; $r.Cells['on'].Tag = 'none'
                $r.DefaultCellStyle.ForeColor = $(if ($l.Order) { $warnInk } else { $grey }); foreach ($c in 'name', 'state') { $r.Cells[$c].ToolTipText = $(if ($c -eq 'name') { $l.Path } else { $l.Why }) }
            }
            foreach ($f in $plan.Closed) { $n = $parts.Rows.Add($false, (Split-Path -Leaf $f), '', '', '不动，打不开，没看里面'); $parts.Rows[$n].Cells['on'].Tag = 'none'; $parts.Rows[$n].DefaultCellStyle.ForeColor = $warnInk }
            $t = @(); $warn = $false
            if ($b.Uneven) { $t += $b.Uneven; $warn = $true }
            $none = @($plan.Groups | Where-Object { $_.Part }| Measure-Object Missing -Sum).Sum
            if ($plan.ByPictures) { $t += '这里还没有 PSD，先按图片的大小算。' } elseif ($none) { $t += "有 $none 张图还没有 PSD，没算进大小，写在那个组后面。"; $warn = $true }
            else { $t += '大小只算 PSD。整个组一起挪，不拆组；去掉勾的组留在原处。' }
            if (@($plan.Groups | Where-Object { $_.Part -and $_.Beside }).Count) { $t += '橙色的组旁边还有一个，没算进来。要一起分，就选外面那个大文件夹。'; $warn = $true }
            if ($plan.Out) {
                $off = 0; foreach ($g in $plan.Groups) { if (-not $g.On) { $off += $g.Loose.Count } }
                $k = Get-StayText $plan.Root (@($plan.Left | Where-Object { $_.Order -and (Split-Path -Parent $_.Path) -eq $plan.Root }).Count + @($plan.Stuck).Count + $off) ($plan.Loose.Count + @($plan.Left | Where-Object { -not $_.Order }).Count)
                if ($k) { $t += $k } else { $where.Text += "　「$(Split-Path -Leaf $plan.Root)」空了会自动删掉" }
            }
            return @{ Text = $t; Warn = $warn; Moves = @(Get-OrderMoves $plan.Moves | ForEach-Object { $_.From }) }
        }
        $addGroup = {
            param($g)
            $t = @()
            if (-not $g.On) { $t += '不分，留在原处' }
            elseif ($g.Home -and -not $g.Moves) { $t += "已经在第$($g.Home)份" }
            elseif ($g.Home) { $t += "第$($g.Home)份里已经有这个组，新来的放进去" }
            if ($g.Missing -and -not $s.Both.Split.ByPictures) { $t += "$($g.Missing) 张图还没有 PSD" }
            if ($g.Stuck) { $t += "$($g.Stuck) 个因为同名不动" }
            if ($g.On -and $g.Beside) { $t += "旁边已有一个「$($g.Beside)」，没算进来" }
            $n = $parts.Rows.Add($g.On, $g.Label, $g.Orders, (Get-SizeText $g.Size), ($t -join '，')); $r = $parts.Rows[$n]; $r.Tag = $g; $s.Rows[$g.Key] = $r
            if ($g.Home) { $r.Cells['on'].Tag = 'none' }
            $r.Cells['state'].ToolTipText = $t -join '，'
            if (-not $g.On -or ($g.Home -and -not $g.Moves)) { $r.DefaultCellStyle.ForeColor = $grey }
            if (($g.On -and $g.Beside) -or ($g.Missing -and -not $s.Both.Split.ByPictures)) { $r.Cells['state'].Style.ForeColor = $warnInk }
        }
        $paint = {
            $split = $how.SelectedIndex -eq 1
            $s.Fill = $true
            try {
                $orders.Visible = -not $split; $parts.Visible = $split; $many.Visible = $split; $ask.Visible = $split
                $head.ForeColor = $ink; $say.ForeColor = $grey
                $can = $(if ($split) { Test-CanSplit $s.Both.Split } else { $true })
                if (-not $can) {
                    $many.Visible = $false; $ask.Visible = $false; $parts.Rows.Clear(); $yes.Enabled = $false; $where.Text = $s.Both.Split.Root
                    $head.Text = $(if ($s.Both.Split.Parts) { "已经分成 $($s.Both.Split.Parts) 份了" } elseif ($s.Both.Split.TooMany) { '文件夹太多，看着不像放订单的地方' } else { '这里不到两个组，没法均分' })
                    $say.Text = $(if ($s.Both.Split.Parts) { '要重新分，先在「设置」里点「撤回上次整理分组」，或者把里面的组文件夹拿出来。' } else { '同一个组不拆开，所以要有两个组以上。' })
                } else {
                    $r = $(if ($split) { & $showParts } else { & $showSort })
                    $t = @($r.Text)
                    # A .tpf holds the full path of every picture.
                    $sent = Get-SentLog; $laid = @($r.Moves | Where-Object { $sent.ContainsKey($_) }).Count
                    if ($laid) { $t = @("有 $laid 个单已经排过版：挪走以后，蒙泰再打开以前存的 .tpf 可能找不到图，要重打的先别分。") + $t; $r.Warn = $true }
                    if ($t.Count -lt 3) { $t += '文件夹是整个挪过去，不复制、不改名、不覆盖。点「开始分」之前什么都不动。' }
                    $say.Text = @($t | Select-Object -First 3) -join "`n"; if ($r.Warn) { $say.ForeColor = $warnInk }
                    $yes.Enabled = $r.Moves.Count -gt 0 -and (-not $split -or @($s.Both.Split.Groups | Where-Object { $_.Part }).Count -ge 2)
                }
                $orders.ClearSelection(); $parts.ClearSelection()
            } finally { $s.Fill = $false }
        }
        # The numbers of parts to choose from, the one used last if it is there.
        $offer = {
            $s.Choices = @(Get-SplitChoices $s.Both.Split); $s.Fill = $true
            if (-not $script:SplitLast) { $script:SplitLast = 2; try { $script:SplitLast = [int][System.IO.File]::ReadAllText((Join-Path $script:DataDir 'split_parts.txt')) } catch { } }
            try {
                $many.Items = [string[]]@($s.Choices | ForEach-Object { "$_" }); $many.Width = [int](46 * $s.By * $s.Choices.Count)
                $n = $(if ($s.Both.Split.From) { $s.Both.Split.From } elseif ($s.Both.Split.Parts) { $s.Both.Split.Parts } else { $script:SplitLast })
                $many.SelectedIndex = [Math]::Max(0, [array]::IndexOf($s.Choices, [int]$n)); $many.Invalidate()
            } finally { $s.Fill = $false }
        }
        $run = {
            param($split)
            $s.Step = 'busy'; foreach ($c in $yes, $no, $how, $many, $side) { $c.Enabled = $false }
            $side.Visible = $false; $say.ForeColor = $grey; $bar.Visible = $true; $script:Busy = $true
            $s.At = 0; $s.Sum = $(if ($split) { $s.Both.Split.Moves.Count } else { $s.Go.Count }); $r = $null; $err = ''
            $step = {
                param($row, [string]$why, [string]$done)
                $s.At++
                if ($why) { $row.DefaultCellStyle.ForeColor = $errInk; $row.Cells['state'].Style.ForeColor = $errInk } elseif ($done) { $row.Cells['state'].Style.ForeColor = $grey }
                if ($why -or $done) { $row.Cells['state'].Value = $(if ($why) { $why } else { $done }); $row.Cells['state'].ToolTipText = $why }
                $bar.Value = $s.At / $s.Sum; $say.Text = "正在分 $($s.At) / $($s.Sum)…"
                try { $row.DataGridView.FirstDisplayedScrollingRowIndex = [Math]::Max(0, $row.Index - 6) } catch { }
                [System.Windows.Forms.Application]::DoEvents()
            }
            try {
                if ($split) {
                    $s.Left = @{}; foreach ($g in $s.Both.Split.Groups) { $s.Left[$g.Key] = $g.Moves }; $s.Failed = @{}
                    $script:SplitLast = $s.Both.Split.Count; try { Write-DataFile 'split_parts.txt' "$($script:SplitLast)" } catch { }
                    $r = Invoke-Split $s.Both.Split {
                        param($g, $why)
                        $s.Left[$g.Key]--; if ($why) { $s.Failed[$g.Key] = $why }
                        & $step $s.Rows[$g.Key] $s.Failed[$g.Key] $(if ($s.Left[$g.Key]) { '' } else { '✓ 分好了' })
                    }
                } else {
                    $s.Both.Sort.Items = $s.Go
                    $r = Invoke-Sort $s.Both.Sort { param($n, $why) & $step $orders.Rows[$n] $why '✓ 分好了' }
                }
            } catch { $err = $_.Exception.Message } finally { $script:Busy = $false }
            if ($r) { Update-MovedRows $r.Moved $r.Gone }
            foreach ($c in $yes, $no) { $c.Enabled = $true }
            $s.Step = 'done'; $yes.Text = '完成'
            if ($err) {
                $head.Text = '没有分成'; $head.ForeColor = $errInk; $say.Text = "$err`n订单文件夹都是整个挪的，不会只挪一半。"; $say.ForeColor = $errInk
            } else {
                $t = Get-SortResult $r '分好了'
                if ($split -and -not $t.Bad) { $t.Head = "$(if ($r.Moved.Count) { '分好了' } else { '没有挪动' })，$(@(Get-SplitParts $s.Both.Split | ForEach-Object { "$($_.Name) $(Get-SizeText $_.Size)" }) -join '、')$(if ($r.Left.Count) { "，有 $($r.Left.Count) 个没动" })" }
                $head.Text = $t.Head; $say.Text = $t.Text
                if ($t.Bad) { $head.ForeColor = $errInk; $say.ForeColor = $errInk } elseif ($r.Left.Count) { $head.ForeColor = $warnInk }
                if ($split) { $s.Open = $s.Both.Split.Base }
                else { $to = @($s.Go | ForEach-Object { Split-Path -Parent (Split-Path -Parent $_.To) } | Select-Object -Unique); if ($to.Count -eq 1) { $s.Open = $to[0] } }
                $where.Text = $s.Open
            }
            $no.Text = '打开文件夹'; $no.Width = [int](110 * $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })); $no.Left = $yes.Left - $no.Width - 10
            $undo.Visible = ($null -ne (Get-SortUndo))
        }
        $yes.Add_Click({
            if ($s.Step -eq 'done') { $d.Close() } elseif ($s.Step -eq 'ask') { & $run ($how.SelectedIndex -eq 1) }
        })
        $no.Add_Click({ if ($s.Step -eq 'done') { try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $s.Open) } catch { } } elseif ($s.Step -eq 'ask') { $d.Close() } })
        $undo.Add_Click({ if ($s.Step -eq 'done' -and (Start-SortUndo)) { $d.Close() } })
        $how.Add_SelectedIndexChanged({ if (-not $s.Fill) { & $paint } })
        $many.Add_SelectedIndexChanged({ if (-not $s.Fill) { & $paint } })
        $side.Add_CheckedChanged({
            if ($s.Fill -or $s.Step -ne 'ask') { return }
            $s.Both = Get-SortPlans $s.Both.Sort.Root $(if ($side.Checked) { 'out' } else { 'in' }); & $offer; & $paint
        })
        $flip = {
            param($row)
            if ($s.Step -ne 'ask' -or $null -eq $row.Tag -or $row.Tag.Home) { return }
            $key = $row.Tag.Key; $row.Tag.On = -not $row.Tag.On; $at = $parts.FirstDisplayedScrollingRowIndex
            & $paint
            try { $parts.FirstDisplayedScrollingRowIndex = $at; $parts.CurrentCell = $s.Rows[$key].Cells['name'] } catch { }
        }
        $parts.Add_CellMouseClick({ if ($_.RowIndex -ge 0 -and $_.ColumnIndex -eq 0 -and $_.Button -eq 'Left') { & $flip $parts.Rows[$_.RowIndex] } })
        $parts.Add_KeyDown({ if ($_.KeyCode -eq 'Space' -and $parts.CurrentRow) { $_.Handled = $true; & $flip $parts.CurrentRow } })
        $d.Add_FormClosing({ if ($s.Step -eq 'busy') { $_.Cancel = $true } })
        $d.Controls.AddRange(@($how, $ask, $many, $head, $where, $card, $bar, $say, $side, $undo, $no, $yes))
        # Fitted to the screen first, then made larger with the display scaling (see Main.ps1).
        $area = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea; $by = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 }); $s.By = $by
        $w = [int][Math]::Min($d.Width, $area.Width / $by); $h = [int][Math]::Min($d.Height, $area.Height / $by)
        if ($by -gt 1 -or $w -lt $d.Width -or $h -lt $d.Height) { $d.MinimumSize = New-Object System.Drawing.Size(0, 0); $d.Size = New-Object System.Drawing.Size $w, $h }
        if ($by -gt 1) { try { $d.Scale((New-Object System.Drawing.SizeF $by, $by)) } catch { } }
        & $offer
        if ($both.Sort.Ask -or $both.Split.Ask) { $side.Visible = $true; $side.Text = "放到「$(Split-Path -Leaf $both.Sort.Root)」外面，空了就删掉它" }
        $s.Fill = $true; $how.SelectedIndex = $(if (@($both.Sort.Items | Where-Object { $_.To }).Count) { 0 } else { 1 }); $s.Fill = $false
        & $paint
        $d.Add_Shown({
            $orders.ClearSelection(); $parts.ClearSelection()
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
    if ($r.Gone.Count) { $text += "`n「$(@($r.Gone | ForEach-Object { Split-Path -Leaf $_ }) -join '、')」空了，已经删掉。" }
    foreach ($k in @($r.Kept | Where-Object { $_ } | Select-Object -First 2)) { $text += "`n「$(Split-Path -Leaf $k.Path)」留着没删：$($k.Why)。" }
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
    Update-MovedRows $r.Moved @() $true
    $t = Get-SortResult $r '放回去了'
    $left = $(if ($r.Left.Count) { "`n`n没放回去的：`n" + (@($r.Left | Select-Object -First 8 | ForEach-Object { "$(Split-Path -Leaf $_.From)：$($_.Why)" }) -join "`n") } else { '' })
    Show-Info "$($t.Head)。`n$($t.Text)$left"
    return $true
}

# The sorted folder may be the one open in the main window: its rows go on pointing at the same orders in their new place.
# $gone: folders taken away because they were empty. $back: this was an undo.
$script:SortOpened = $null   # the folder that was open before a sorting took it away, and the one shown instead
function Update-MovedRows($moved, $gone = @(), [bool]$back = $false) {
    $to = Get-MoveMap $moved
    if ($to.Count -eq 0) { return }
    $gone = @($gone) + @($script:SortDir, $script:GroupDir | Where-Object { $_ -and -not (Test-Path -LiteralPath $_) })
    if ($script:SortDir) { $script:SortDir = Get-MovedFolder $script:SortDir $to $moved $gone }
    foreach ($f in @($script:Folders)) {
        if ($f.LaidTwin) { $f.LaidTwin = Get-NewPlace $to $f.LaidTwin }
        $old = $f.Path; $f.Path = Get-NewPlace $to $old
        if ($f.Path -ne $old) { $f.PsdFiles = [string[]]@($f.PsdFiles | ForEach-Object { $f.Path + $_.Substring($old.Length) }) }
    }
    if (-not $script:GroupDir) { return }
    $dir = Get-MovedFolder $script:GroupDir $to $moved $gone; $was = $script:SortOpened; $same = $false
    if ($back -and $was -and $was.To -eq $dir -and (Test-Path -LiteralPath $was.From)) { $dir = $was.From; $same = $true }
    $script:SortOpened = $null
    if ($dir -ne $script:GroupDir) {
        if (-not $back) { $script:SortOpened = @{ From = $script:GroupDir; To = $dir } }
        Open-MovedFolder $dir $same
        return
    }
    if ($script:Groups) { Update-MovedGroups; return }   # an order may now belong under another group
    if (-not $script:LaidShown) { Request-LaidScan }   # a look that is under way still has the old places
}
# Where the orders of a folder are now: the folder itself was moved, or it is gone and its orders went into one other
# folder, or into several beside it.
function Get-MovedFolder([string]$dir, $to, $moved, $gone) {
    $new = Get-NewPlace $to $dir
    if ($new -ne $dir -or @($gone) -notcontains $dir) { return $new }
    $into = @($moved | Where-Object { (Split-Path -Parent $_.From) -eq $dir } | ForEach-Object { Split-Path -Parent (Get-NewPlace $to $_.To) } | Select-Object -Unique)
    if ($into.Count -eq 1) { return $into[0] }
    return Split-Path -Parent $dir
}
# Shows another folder with the same orders in it; ticks and a name typed by hand stay. $sure: the folder that was open
# before, back in its place.
function Open-MovedFolder([string]$dir, [bool]$sure) {
    $name = $txtName.Text; $typed = $name -ne $script:LastSuggested
    $pick = @{}; foreach ($r in Get-OrderRows) { $pick[$r.Tag.Path] = @{ On = ($r.Cells['pick'].Value -eq $true); Touched = $r.Tag.Touched; Sent = $r.Tag.SentNow } }
    $doc = $script:OpenDoc; $old = $script:GroupDir
    # The other folder must list the same orders (not when it is the desktop, or its 第1份 lies beside other groups). If it
    # does not, the rows stay as they are; they point at the right places.
    $listed = @{ $dir = $true }; $found = Find-OrderGroups $dir; if ($found.Groups.Count) { $listed = @{}; foreach ($g in $found.Groups) { $listed[$g.Path] = $true } }
    if ($found.TooMany -or $found.Days.Count -or -not $sure -and @($pick.Keys | Where-Object { -not $listed.ContainsKey((Split-Path -Parent $_)) }).Count) { return }
    Import-GroupFolder $dir
    if ($doc -and $doc.Group -eq $old) {
        $doc.Group = $dir; $at = @{}; foreach ($f in @($script:Folders)) { $at[$f.Name] = $f.Path }
        foreach ($o in @($doc.Orders | Where-Object { $_ })) { if ($at.ContainsKey($o.Name)) { $o.Path = $at[$o.Name] } }
        Set-OpenDoc $doc
    }
    $script:Marking = $true
    try {
        foreach ($r in Get-OrderRows) {
            $p = $pick[$r.Tag.Path]; if ($null -eq $p -or $r.Tag.Status -eq 'nonumber') { continue }
            $r.Tag.Touched = $p.Touched; $r.Tag.SentNow = $p.Sent; if ($script:Groups) { $r.Tag.Wanted = $p.On }
            $r.Cells['pick'].Value = $p.On
        }
    } finally { $script:Marking = $false }
    Update-SuggestedName
    if ($typed) { $txtName.Text = $name }
    Update-Summary
}
