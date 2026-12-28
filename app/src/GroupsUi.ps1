# The rows of the groups in the main list when the folder of a day is open: one tick for a whole group, its orders folded
# away until the row is pressed. Looks from Main.ps1, the work is in Groups.ps1.

$script:GroupNote = ''       # what was last said about a group in the status line
$groupPaper = [MtUi]::GroupRow

function Add-GroupRow($g) {
    $i = $grid.Rows.Add($false, '', $g.Label, '', '', '', '', '')
    $row = $grid.Rows[$i]; $row.Tag = $g; $row.Cells['name'].Tag = $g.Label
    $row.Cells['pick'].ReadOnly = $true   # ticked by Invoke-GroupClick, not by the box itself
    $row.DefaultCellStyle.BackColor = $groupPaper
    $row.Cells['name'].Style.Font = $boldFont; foreach ($c in 'psd', 'left', 'miss') { $row.Cells[$c].Style.Font = $countFont }
}
# Something beside the groups that is not listed.
function Add-LeftRow($l) {
    $i = $grid.Rows.Add($false, '', $l.Name, '', '', '', '没列进来', $l.Why)
    $row = $grid.Rows[$i]; $row.Tag = [PSCustomObject]@{ IsGroup = $true; Skipped = $true }
    $row.ReadOnly = $true; $row.DefaultCellStyle.ForeColor = $grey; $row.Cells['pick'].Tag = 'none'
    $row.Cells['name'].ToolTipText = $l.Path; $row.Cells['result'].ToolTipText = $l.Why
    if ($l.Why -notmatch '没看到单') { $row.Cells['state'].Style.ForeColor = $warnInk; $row.Cells['result'].Style.ForeColor = $warnInk }
}

function Show-OpenGroups {
    $open = $true
    foreach ($row in $grid.Rows) {
        if ($row.Tag.IsGroup) {
            if ($row.Tag.Skipped) { $open = $true; continue }
            $open = $row.Tag.Open; $row.Cells['num'].Tag = $(if ($open) { 'open' } else { 'closed' }); $head = $row
            $grid.InvalidateRow($row.Index)
            continue
        }
        if ($row.Visible -eq $open) { continue }
        if (-not $open -and $grid.CurrentCell -and $grid.CurrentCell.RowIndex -eq $row.Index) { $grid.CurrentCell = $head.Cells['name'] }
        $row.Visible = $open
    }
}
# During a run the orders are seen one after the other, so their groups are unfolded.
function Open-GroupsOf($rows) { foreach ($r in $rows) { $r.Tag.Group.Open = $true }; Show-OpenGroups }

# Writes what the orders of each group come to in its row. Returns the line above the list and how many orders of the
# ticked groups have no PSD.
function Update-GroupRows($orders) {
    $by = @{}; foreach ($g in $script:Groups) { $by[$g.Label] = New-Object System.Collections.Generic.List[object] }
    foreach ($r in $orders) { $by[$r.Tag.Group.Label].Add($r) }
    $groups = 0; $ticked = 0; $psd = 0; $bad = 0; $laid = 0; $look = 0; $script:GroupStates = @{}
    foreach ($row in $grid.Rows) {
        if (-not $row.Tag.IsGroup -or $row.Tag.Skipped) { continue }
        $mine = $by[$row.Tag.Label].ToArray(); $s = Get-GroupState $mine; $script:GroupStates[$row.Tag.Label] = $s
        $row.Cells['pick'].Value = ($s.Tick -eq 'on'); $row.Cells['pick'].Tag = $(if ($s.Tick -eq 'part') { 'part' } else { '' })
        $row.Cells['name'].Value = "$($row.Tag.Label)（$($s.Count) 个单）"
        $row.Cells['psd'].Value = $s.Psd; $row.Cells['left'].Value = $s.Leftover; $row.Cells['miss'].Value = $s.Missing
        $row.Cells['state'].Value = $(if ($s.Status -eq 'nonumber') { '有无编号' } else { $statusText[$s.Status] })
        $c = $(if ($s.Status -eq 'error') { $errInk } elseif ($s.Status -ne 'ok') { $warnInk } else { $ink })
        $row.Cells['state'].Style.ForeColor = $c; $row.Cells['miss'].Style.ForeColor = $(if ($s.Status -eq 'error') { $errInk } else { $ink }); $row.Cells['left'].Style.ForeColor = $(if ($s.Leftover) { $warnInk } else { $ink })
        $row.Cells['result'].Value = $s.Text; $row.Cells['result'].ToolTipText = $s.Text
        $row.Cells['result'].Style.ForeColor = $(if ($s.Ticked) { $ink } else { $grey })
        if (-not $s.Ticked) { continue }
        $groups++; $ticked += $s.Ticked
        foreach ($r in $mine) {
            $f = $r.Tag; $on = $r.Cells['pick'].Value -eq $true
            if ($on) { $psd += $f.PsdCount; if ($f.LaidKind -and $f.LaidKind -ne 'none') { $look++ } } elseif ($f.SentNow -or $f.LaidKind -in 'done', 'sent', 'twin') { $laid++ }
            if ($f.Status -in 'error', 'empty') { $bad++ }
        }
        $grid.InvalidateRow($row.Index)
    }
    if (-not $groups) { return @{ Text = "$($script:Groups.Count) 个组，$(@($orders).Count) 个单，还没勾。勾一个组就排那个组，勾几个组就按编号一起排"; Issues = 0 } }
    $t = "勾了 $groups 个组、$ticked 个单，共 $psd 个 PSD"
    if ($bad) { $t += "，$bad 个缺 PSD" }
    if ($laid) { $t += "，排过的 $laid 个没勾" }
    if ($look) { $t += "，$look 个要看一下" }
    return @{ Text = $t; Issues = $bad }
}

# A press on the row of a group: on its box it ticks or unticks the group, elsewhere it shows or hides the orders.
function Invoke-GroupClick($row, [bool]$box) {
    $g = $row.Tag
    if (-not $g.IsGroup -or $g.Skipped) { return }
    if (-not $box) { $g.Open = -not $g.Open; Show-OpenGroups; return }
    if ($script:Running -or $script:Busy) { return }
    $on = $script:GroupStates[$g.Label].Tick -ne 'on'
    foreach ($f in $script:Folders) { if ($f.Group.Label -eq $g.Label) { $f.Wanted = $on; $f.Touched = $false } }
    $script:Marking = $true
    try { foreach ($r in Get-OrderRows) { if (-not $on -and $r.Tag.Group.Label -eq $g.Label) { $r.Cells['pick'].Value = $false } } } finally { $script:Marking = $false }
    [void](Update-AutoTicks)
    Update-SuggestedName
    Update-Summary
    if ($lblStatus.Text -eq $script:GroupNote) { $lblStatus.Text = '' }
    if ($on -and -not $script:GroupStates[$g.Label].Ticked) {
        $script:GroupNote = "「$($g.Label)」没有可以勾的：$($script:GroupStates[$g.Label].Text)。要重新排，点开这个组，单独勾。"
        $lblStatus.Text = $script:GroupNote; $lblStatus.ForeColor = $warnInk
    }
}
# Space ticks a group, Enter and the arrows unfold and fold it. Returns whether the key was used.
function Invoke-GroupKey($key) {
    if ($null -eq $grid.CurrentRow -or -not $grid.CurrentRow.Tag.IsGroup -or $grid.CurrentRow.Tag.Skipped) { return $false }
    $row = $grid.CurrentRow; $open = $row.Tag.Open
    if ($key -eq 'Space') { Invoke-GroupClick $row $true; return $true }
    if ($key -eq 'Enter' -or ($key -eq 'Right' -and -not $open) -or ($key -eq 'Left' -and $open)) { Invoke-GroupClick $row $false; return $true }
    return $false
}

# ---------- the same folder listed again ----------
function Get-GroupMemory {
    $m = @{ Wanted = @{}; Open = @{}; Full = @{} }
    foreach ($f in $script:Folders) { if ($f.Group) { $m.Wanted[$f.Path] = $f.Wanted } }
    foreach ($g in $script:Groups) { $m.Open[$g.Path] = $g.Open; $m.Full[$g.Path] = ($script:GroupStates[$g.Label].Tick -eq 'on') }
    return $m
}
# Orders that came since then are ticked when their whole group was.
function Restore-GroupMemory($m) {
    foreach ($g in $script:Groups) { $g.Open = [bool]$m.Open[$g.Path] }
    foreach ($f in $script:Folders) { if ($f.Group) { $f.Wanted = [bool]$(if ($m.Wanted.ContainsKey($f.Path)) { $m.Wanted[$f.Path] } else { $m.Full[$f.Group.Path] }) } }
}
# After 整理分组 moved orders of the list: listed again, ticks and a name typed by hand stay.
function Update-MovedGroups {
    $name = $txtName.Text; $typed = $name -ne $script:LastSuggested
    Import-GroupFolder $script:GroupDir $true
    if ($typed) { $txtName.Text = $name }
}

# Switching the list to read-only for a run forgets which cells were read-only before.
function Set-GridLocks {
    foreach ($c in $grid.Columns) { $c.ReadOnly = ($c.Name -ne 'pick') }
    foreach ($r in $grid.Rows) {
        if ($r.Tag.Skipped -or $r.Tag.Status -eq 'nonumber') { $r.ReadOnly = $true } elseif ($r.Tag.IsGroup) { $r.Cells['pick'].ReadOnly = $true }
    }
}

# ---------- the status text at the bottom ----------
# The bottom card grows upwards for a long text, so that no line is cut off; the list keeps its first rows.
function Set-StatusRoom {
    # Sizes are set the way the main window was made, not in the real-pixel mode a run works in.
    if ($script:PixelMode) { [MtWin]::LeaveRealPixels($script:PixelMode); try { Set-StatusRoomNow } finally { [void][MtWin]::EnterRealPixels() } } else { Set-StatusRoomNow }
}
function Set-StatusRoomNow {
    if ($form.WindowState -eq 'Minimized' -or $lblStatus.Width -lt 50) { return }
    if (-not $script:StatusHeight) { $script:StatusHeight = $lblStatus.Height }
    $k = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
    $size = New-Object System.Drawing.Size $lblStatus.Width, 0
    $need = 0
    if ($lblStatus.Text) { $need = [System.Windows.Forms.TextRenderer]::MeasureText($lblStatus.Text, $lblStatus.Font, $size, ([System.Windows.Forms.TextFormatFlags]'WordBreak, TextBoxControl, NoPrefix')).Height + [int](4 * $k) }
    $room = [Math]::Max(0, $need - $script:StatusHeight)
    $most = $cardList.Height + $script:StatusRoom - [int](170 * $k)
    if ($room -gt $most) {   # a small window: whole lines only, the message box has said the rest
        $line = [System.Windows.Forms.TextRenderer]::MeasureText('国', $lblStatus.Font).Height
        $room = [Math]::Max(0, [int][Math]::Floor(($script:StatusHeight + $most) / $line) * $line + [int](4 * $k) - $script:StatusHeight)
    }
    $d = $room - $script:StatusRoom
    if ($d -eq 0) { return }
    $script:StatusRoom = $room
    $cardList.Height -= $d
    $cardRun.SetBounds($cardRun.Left, $cardRun.Top - $d, $cardRun.Width, $cardRun.Height + $d)
    $lblStatus.SetBounds($lblStatus.Left, $lblStatus.Top - $d, $lblStatus.Width, $lblStatus.Height + $d)
    $progress.Top -= $d
}
