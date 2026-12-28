# The window 查漏单: which plans of a day are in no .tpf yet. Looks and buttons from Main.ps1, the work is in Plans.ps1.
# It only looks: the list, the ticks and the files stay as they are.

$script:PlanPick = $null    # the day looked at last while the tool is open

# The window stays alive while a look runs in the background.
function Wait-PlanTask($task, [int]$ms) {
    $end = (Get-Date).AddMilliseconds($ms)
    while (-not $task.IsCompleted -and (Get-Date) -lt $end) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 30 }
}

function New-PlanGrid($cols) {
    $g = New-Object System.Windows.Forms.DataGridView
    $g.AllowUserToAddRows = $false; $g.AllowUserToDeleteRows = $false; $g.AllowUserToResizeRows = $false; $g.ReadOnly = $true
    $g.RowHeadersVisible = $false; $g.SelectionMode = 'FullRowSelect'; $g.MultiSelect = $false; $g.BorderStyle = 'None'
    $g.BackgroundColor = $paper; $g.CellBorderStyle = 'None'; $g.ColumnHeadersBorderStyle = 'None'; $g.EnableHeadersVisualStyles = $false
    $g.ColumnHeadersHeightSizeMode = 'DisableResizing'; $g.ColumnHeadersHeight = [int](32 * $uiScale); $g.RowTemplate.Height = [int](30 * $uiScale)
    $g.ColumnHeadersDefaultCellStyle.BackColor = $paper; $g.ColumnHeadersDefaultCellStyle.ForeColor = $grey; $g.ColumnHeadersDefaultCellStyle.SelectionBackColor = $paper; $g.ColumnHeadersDefaultCellStyle.Font = $smallFont
    $g.DefaultCellStyle.BackColor = $paper; $g.DefaultCellStyle.ForeColor = $ink; $g.DefaultCellStyle.SelectionBackColor = [MtUi]::Selected; $g.DefaultCellStyle.SelectionForeColor = $ink
    $g.DefaultCellStyle.Padding = New-Object System.Windows.Forms.Padding(4, 0, 4, 0); $g.AlternatingRowsDefaultCellStyle.BackColor = [MtUi]::RowAlt
    foreach ($c in $cols) {
        $col = $(if ($c[0] -eq 'on') { New-Object System.Windows.Forms.DataGridViewCheckBoxColumn } else { New-Object System.Windows.Forms.DataGridViewTextBoxColumn })
        $col.Name = $c[0]; $col.HeaderText = $c[1]; $col.SortMode = 'NotSortable'
        if ($c[2] -lt 0) { $col.AutoSizeMode = 'Fill'; $col.FillWeight = - $c[2] } else { $col.Width = [int]($c[2] * $uiScale) }
        [void]$g.Columns.Add($col)
    }
    return $g
}

function Start-PlanWindow {
    if ($script:Busy) { return }
    $got = Read-PlanLists
    if ($got.Lists.Count -eq 0) {
        $t = "这台电脑上还没有计划清单。`n`n清单是浏览器插件存的（要 2.23.0 以上）：`n1. 在浏览器里打开公司后台的「生产计划」，搜好日期。`n2. 点一下插件，等它统计完。`n3. 回来在「设置」里再点「查漏单」。`n`n插件和这个工具要在同一台电脑上。还没装插件的话，点「设置」里的「安装打印计划插件」。"
        if ($got.Bad.Count) { $t += "`n`n有清单文件读不出来：$($got.Bad -join '、')" }
        Show-Info $t
        return
    }
    if (-not (Confirm-PrintFolder)) { Show-Info '还没定好「当天打印文件」在哪，没法知道哪些排过。'; return }
    Show-PlanWindow $got
}

function Show-PlanWindow($got) {
    $d = New-Object System.Windows.Forms.Form
    try {
        $d.Text = '查漏单'; $d.FormBorderStyle = 'Sizable'; $d.MaximizeBox = $true; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
        if ($form.Icon) { $d.Icon = $form.Icon }
        $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink
        $d.ClientSize = New-Object System.Drawing.Size(1000, 640); $d.MinimumSize = New-Object System.Drawing.Size(760, 440)
        $head = New-Text '正在查…' $boldFont $ink; $head.AutoSize = $false; $head.AutoEllipsis = $true; $head.Location = '22,14'; $head.Size = New-Object System.Drawing.Size(640, 28); $head.Anchor = 'Top,Left,Right'
        $when = New-Text '' $smallFont $grey; $when.AutoSize = $false; $when.AutoEllipsis = $true; $when.Location = '22,43'; $when.Size = New-Object System.Drawing.Size(640, 24); $when.Anchor = 'Top,Left,Right'
        $days = New-Object System.Windows.Forms.ComboBox; $days.DropDownStyle = 'DropDownList'; $days.Font = $uiFont; $days.Location = '690,18'; $days.Width = 170; $days.Anchor = 'Top,Right'
        $again = New-FlatButton '重新查' $false; $again.Width = 100; $again.Location = '880,16'; $again.Anchor = 'Top,Right'
        $doubt = New-Text '' $smallFont $warnInk; $doubt.AutoSize = $false; $doubt.Location = '22,70'; $doubt.Size = New-Object System.Drawing.Size(956, 20); $doubt.Anchor = 'Top,Left,Right'

        $left = New-Object MtCard; $left.Location = '20,100'; $left.Size = New-Object System.Drawing.Size(236, 476); $left.Anchor = 'Top,Bottom,Left'
        $groups = New-PlanGrid @(@('on', '', 34), @('name', '组', -60), @('open', '还差', -40)); $groups.Location = '8,8'; $groups.Size = New-Object System.Drawing.Size(220, 460); $groups.Anchor = 'Top,Bottom,Left,Right'
        $groups.ReadOnly = $false; $groups.EditMode = 'EditProgrammatically'   # a click is handled below; read-only boxes would look switched off
        $groups.Columns['open'].DefaultCellStyle.Alignment = 'MiddleRight'; $groups.Columns['open'].HeaderCell.Style.Alignment = 'MiddleRight'
        [MtUi]::UseRoundChecks($groups, 0); $left.Controls.Add($groups)
        $card = New-Object MtCard; $card.Location = '268,100'; $card.Size = New-Object System.Drawing.Size(712, 476); $card.Anchor = 'Top,Bottom,Left,Right'
        $list = New-PlanGrid @(@('kind', '情况', 78), @('name', '计划', -44), @('qty', '件数', 58), @('text', '说明', -56)); $list.Location = '8,8'; $list.Size = New-Object System.Drawing.Size(696, 460); $list.Anchor = 'Top,Bottom,Left,Right'
        $list.Columns['qty'].DefaultCellStyle.Alignment = 'MiddleRight'; $list.Columns['qty'].HeaderCell.Style.Alignment = 'MiddleRight'
        $card.Controls.Add($list)

        $show = New-Object MtSegment; $show.Items = [string[]]@('要处理的', '全部'); $show.Font = $uiFont; $show.Location = '268,590'; $show.Width = 220; $show.Anchor = 'Bottom,Left'
        $tip = New-Text '左边去掉勾的组不查，会一直记住。双击一行看文件夹。' $smallFont $grey; $tip.AutoSize = $false; $tip.AutoEllipsis = $true; $tip.TextAlign = 'MiddleLeft'; $tip.Location = '500,590'; $tip.Size = New-Object System.Drawing.Size(380, 30); $tip.Anchor = 'Bottom,Left,Right'
        $close = New-FlatButton '关闭' $false; $close.Width = 90; $close.Location = '890,590'; $close.Anchor = 'Bottom,Right'
        $close.Add_Click({ $d.Close() })

        $s = @{ Got = $got; Run = $null; Rows = @(); Off = @(Get-PlanGroupsOff); Busy = $false; Fill = $false; Closing = $false }

        # Everything on screen from the last look.
        $paint = {
            $run = $s.Run; if ($null -eq $run) { return }
            $s.Rows = @(Get-PlanRows $run $s.Off); $on = @($s.Rows | Where-Object { -not $_.Off })
            $doubts = @(Get-PlanDoubts $run.List $run.Laid $run.Look (Get-Date) $script:PrintFolder $s.Got.Bad)
            $h = Get-PlanHeadline $on $doubts; $head.Text = $h.Text
            $head.ForeColor = $(switch ($h.Color) { 'red' { $errInk } 'orange' { $warnInk } default { $ink } })
            $skip = @($s.Rows | Where-Object { $_.Off })
            $t = "$($run.List.Day.Month)月$($run.List.Day.Day)日的计划，清单 $(Get-PlanAge $run.List.At (Get-Date))读的，共 $($s.Rows.Count) 个、$(Get-PlanSum $s.Rows) 件"
            if ($skip.Count) { $t += "；没勾的组有 $($skip.Count) 个、$(Get-PlanSum $skip) 件，没算" }
            $when.Text = $t
            $doubt.Text = $doubts -join "`n"
            $s.Fill = $true
            try {
                $top = [Math]::Max(0, $groups.FirstDisplayedScrollingRowIndex)
                $groups.Rows.Clear()
                foreach ($g in (Get-PlanGroups @($run.List.Plans.Values))) {
                    $mine = @($s.Rows | Where-Object { $_.Group -eq $g }); $open = @($mine | Where-Object { $_.Kind -ne 'done' }).Count; $use = ($s.Off -notcontains $g)
                    $n = $groups.Rows.Add($use, (Get-PlanGroupLabel $g), $(if ($open) { "$open / $($mine.Count)" } else { "✓ $($mine.Count)" })); $r = $groups.Rows[$n]; $r.Tag = $g
                    if (-not $use) { $r.DefaultCellStyle.ForeColor = $grey } elseif ($open) { $r.Cells['open'].Style.ForeColor = $(if (@($mine | Where-Object { $_.Kind -in 'todo', 'part', 'none' }).Count) { $errInk } else { $warnInk }) }
                }
                if ($groups.Rows.Count) { try { $groups.FirstDisplayedScrollingRowIndex = [Math]::Min($top, $groups.Rows.Count - 1) } catch { } }
                $groups.CurrentCell = $null; $groups.ClearSelection()
                $list.Rows.Clear()
                $want = @($on | Where-Object { $show.SelectedIndex -eq 1 -or $_.Kind -ne 'done' })
                foreach ($p in $want) {
                    $n = $list.Rows.Add($script:PlanKinds[$p.Kind], $p.Name, $(if ($null -ne $p.Qty) { $p.Qty } else { '?' }), $p.Text); $r = $list.Rows[$n]; $r.Tag = $p
                    $r.Cells['name'].ToolTipText = $p.Title; $r.Cells['text'].ToolTipText = $p.Text
                    if ($p.Kind -eq 'done') { $r.DefaultCellStyle.ForeColor = $grey } else { $r.Cells['kind'].Style.ForeColor = $(if ($p.Kind -eq 'look') { $warnInk } else { $errInk }) }
                }
                $list.CurrentCell = $null; $list.ClearSelection()
            } finally { $s.Fill = $false }
            & $place
        }
        # The warnings take as many lines as they need, the lists get the rest.
        $place = {
            $k = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
            $y = [int](72 * $k); $doubt.Visible = [bool]$doubt.Text
            if ($doubt.Text) {
                $w = [Math]::Max(200, $d.ClientSize.Width - [int](44 * $k))
                $h = [System.Windows.Forms.TextRenderer]::MeasureText($doubt.Text, $doubt.Font, (New-Object System.Drawing.Size $w, 0), [System.Windows.Forms.TextFormatFlags]::WordBreak).Height + 4
                $h = [Math]::Min($h, [int]($d.ClientSize.Height * 0.3))
                $doubt.SetBounds([int](22 * $k), $y, $w, $h); $y += $h
            }
            $y += [int](6 * $k)
            $bottom = $show.Top - [int](14 * $k)
            foreach ($c in $left, $card) { $c.SetBounds($c.Left, $y, $c.Width, [Math]::Max(80, $bottom - $y)) }
        }
        $look = {
            if ($s.Busy) { return }
            [void]$close.Focus()   # or the focus jumps into a grid when the box that has it is switched off
            $s.Busy = $true; $again.Enabled = $false; $days.Enabled = $false; $groups.Enabled = $false
            $head.Text = '正在查…'; $head.ForeColor = $ink; $d.UseWaitCursor = $true
            try {
                $l = $s.Got.Lists[$days.SelectedIndex]; $script:PlanPick = $l.Day
                $r = Start-PlanLook $l $s.Got.Lists $script:PrintFolder
                if ($s.Closing) { return }
                if (-not $r.Look.Done.IsCompleted) { $s.Run = $null; $list.Rows.Clear(); $groups.Rows.Clear(); $when.Text = ''; $doubt.Text = ''; $head.Text = '太慢了，没查完，结果不算数。等一下点「重新查」。'; $head.ForeColor = $errInk; return }
                if ($r.Look.Error) { $s.Run = $null; $list.Rows.Clear(); $groups.Rows.Clear(); $when.Text = ''; $doubt.Text = $r.Look.Error; $head.Text = '没查成，结果不算数。'; $head.ForeColor = $errInk; return }
                $s.Run = $r; & $paint
            } catch { $s.Run = $null; $list.Rows.Clear(); $head.Text = '没查成，结果不算数。'; $head.ForeColor = $errInk; $doubt.Text = $_.Exception.Message }
            finally { $s.Busy = $false; if (-not $s.Closing) { $again.Enabled = $true; $days.Enabled = $true; $groups.Enabled = $true; $d.UseWaitCursor = $false } else { $d.Close() } }
        }
        $fillDays = {
            $s.Fill = $true
            try {
                $days.Items.Clear(); $at = 0
                for ($i = 0; $i -lt $s.Got.Lists.Count; $i++) { $l = $s.Got.Lists[$i]; [void]$days.Items.Add("$($l.Day.Month)月$($l.Day.Day)日（$($l.Plans.Count) 个）"); if ($script:PlanPick -eq $l.Day) { $at = $i } }
                $days.SelectedIndex = $at
            } finally { $s.Fill = $false }
        }
        $days.Add_SelectedIndexChanged({ if (-not $s.Fill) { & $look } })
        $again.Add_Click({
            if ($s.Busy) { return }
            $n = Read-PlanLists; if ($n.Lists.Count) { $s.Got = $n; & $fillDays }
            & $look
        })
        $show.Add_SelectedIndexChanged({ & $paint })
        $groups.Add_CellClick({
            if ($_.RowIndex -lt 0 -or $s.Fill -or $s.Busy) { return }
            $g = [string]$groups.Rows[$_.RowIndex].Tag
            if ($s.Off -contains $g) { $s.Off = @($s.Off | Where-Object { $_ -ne $g }) } else { $s.Off = @($s.Off) + $g }
            try { Set-PlanGroupsOff $s.Off } catch { }
            & $paint; [void]$close.Focus()   # a grid with nothing picked draws a dotted box around itself while it has the focus
        })
        $list.Add_CellDoubleClick({ if ($_.RowIndex -ge 0) { Show-PlanDetail $list.Rows[$_.RowIndex].Tag } })
        $d.Add_Resize({ & $place })
        $d.Add_FormClosing({ if ($s.Busy) { $s.Closing = $true; $_.Cancel = $true } })
        $d.Controls.AddRange(@($head, $when, $days, $again, $doubt, $left, $card, $show, $tip, $close))
        & $fillDays
        # Fitted to the screen first, then made larger with the display scaling (see Main.ps1).
        $area = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea; $by = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
        $w = [int][Math]::Min($d.Width, $area.Width / $by); $h = [int][Math]::Min($d.Height, $area.Height / $by)
        if ($by -gt 1 -or $w -lt $d.Width -or $h -lt $d.Height) { $d.MinimumSize = New-Object System.Drawing.Size(0, 0); $d.Size = New-Object System.Drawing.Size $w, $h }
        if ($by -gt 1) { try { $d.Scale((New-Object System.Drawing.SizeF $by, $by)) } catch { } }
        $d.Add_Shown({
            $d.Location = New-Object System.Drawing.Point ([Math]::Max($area.Left, [Math]::Min($d.Left, $area.Right - $d.Width))), ([Math]::Max($area.Top, [Math]::Min($d.Top, $area.Bottom - $d.Height)))
            [void]$close.Focus(); & $place; & $look
        })
        Set-WindowLook $d
        [void]$d.ShowDialog($form)
    } finally { $d.Dispose() }
}

# One plan: what was found where. With a folder on this PC, it can be opened from here.
function Show-PlanDetail($p) {
    $a = $p.Answer
    $t = "$($p.Title)`n$($script:PlanKinds[$p.Kind])：$($p.Text)"
    if ($a.Files.Count) { $t += "`n`n在这些 .tpf 里：`n" + ((@($a.Files | Select-Object -First 8) | ForEach-Object { "    $_" }) -join "`n") }
    if ($a.Kind -eq 'part') { $t += "`n`n没排的图：`n" + ((@($a.Missing | Select-Object -First 10) | ForEach-Object { "    $_" }) -join "`n") + $(if ($a.Missing.Count -gt 10) { "`n    …共 $($a.Missing.Count) 张" }) }
    if ($a.Paths.Count) {
        $t += "`n`n文件夹：`n" + ((@($a.Paths | Select-Object -First 4) | ForEach-Object { "    $_" }) -join "`n") + "`n`n要打开这个文件夹吗？"
        if ((Show-Ask $t 'YesNo' 'None' 'Button2') -eq 'Yes') { try { Start-Process -FilePath 'explorer.exe' -ArgumentList ('"{0}"' -f $a.Paths[0]) } catch { } }
    } else { Show-Info $t }
}
