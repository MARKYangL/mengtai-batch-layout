# What the other machines have laid out: the line in the main window, the window behind it, and connecting this PC once.
# Looks and buttons from Main.ps1, the work is in Others.ps1.

# ---------- the line at the top right of the main window ----------
$lnkOther = New-TextLink ''; $lnkOther.Font = $smallFont; $lnkOther.Anchor = 'Top,Right'; $lnkOther.Top = $lblVer.Top
$tipOther = New-Object System.Windows.Forms.ToolTip
$form.Controls.Add($lnkOther); $lnkOther.BringToFront()
$lnkOther.Add_LinkClicked({ if (-not $script:Busy) { Show-OtherWindow } })

function Show-OtherLine {
    $now = Get-Date; $l = Get-OtherLine $now
    $c = $(switch ($l.Color) { 'red' { $errInk } 'orange' { $warnInk } 'grey' { $grey } default { [MtUi]::Blue } })
    # The other looks have a strip at the top that draws the name and the version itself, each at its own height. The line has to
    # stand on that strip, else the strip would cover it.
    $on = [MtLook]::On; $under = $(if ($on) { $strip } else { $form }); $moved = ($lnkOther.Parent -ne $under)
    if ($moved) { $lnkOther.Parent = $under; $lnkOther.BringToFront(); $lnkOther.LinkBehavior = Get-LinkLine }
    $lnkOther.Text = $l.Text; $wide = $lnkOther.PreferredSize.Width   # it sizes itself to its letters
    if ($on) {
        $k = $uiScale; $y = $(switch ([MtLook]::Now.Id) { 'device' { 19 } 'tracks' { 44 } default { 66 } }); $edge = $(if ([MtLook]::Now.Id -eq 'tracks') { 12 } else { 24 })
        $x = $strip.Width - [int]($edge * $k) - [System.Windows.Forms.TextRenderer]::MeasureText($version, $smallFont).Width - $wide - [int](14 * $k); $lnkOther.LinkBehavior = Get-LinkLine
        $lnkOther.Location = New-Object System.Drawing.Point $x, ([int]($y * $k - $lnkOther.Height / 2)); $strip.LineRight = $x - [int](12 * $k)
    } elseif ($moved -or $lnkOther.Tag -ne $l.Text) { $lnkOther.LinkBehavior = 'HoverUnderline'; $lnkOther.Location = New-Object System.Drawing.Point ($lblVer.Left - $wide - [int](14 * $uiScale)), $lblVer.Top }
    $lnkOther.Tag = $l.Text
    $lnkOther.LinkColor = $c; $lnkOther.VisitedLinkColor = $c
    $tipOther.SetToolTip($lnkOther, $(if ($script:OtherOk) { "$(Get-MomentText $script:OtherOk $now) 读过。点一下看每台机器" } else { '点一下设置或查看' }))
}

function Show-OtherWindow {
    if ($null -eq $script:Share) { if (-not (Show-OtherSetup)) { return } }
    Show-OtherMachines
}

#「只选没排过的」. An order that another machine laid out from another pack is neither ticked nor left out without a word:
# it was nearly always just downloaded twice, but it may have been corrected.
# A new record can come in while the question is open. The answer only goes for the orders listed in it: the others keep
# the tick they would have got, and are asked about before the batch starts.
function Select-NotLaid {
    if ($script:Running) { return }
    $ask = @(Get-OrderRows | ForEach-Object { $_.Tag } | Where-Object { $_.LaidKind -eq 'othernew' -and (Test-LaidTick $_.Status $_.LaidKind) }); $again = $false
    $listed = @{}; foreach ($f in $ask) { $listed[$f.Path] = $true }
    $there = @{}; foreach ($r in Get-OrderRows) { if ($r.Tag.LaidKind -eq 'other') { $there[$r.Tag.Path] = $true } }
    if ($ask.Count) {
        $again = (Show-Ask "这 $($ask.Count) 个单别的机器排过，但那边不是同一次打的包，或者这边的图更新：`n`n$(Get-LaidLines $ask)`n`n一般只是两台都下载了。图要是改过，就要重新排。`n`n【是】勾上，重新排；`n【否】不勾它们。" 'YesNo' 'Warning' 'Button2') -eq 'Yes'
    }
    Select-Rows { param($r) (Test-LaidTick $r.Tag.Status $r.Tag.LaidKind) -and -not $there[$r.Tag.Path] -and ($again -or -not $listed[$r.Tag.Path]) }
}

# Fitted to the screen first, then made larger with the display scaling (see Main.ps1). What is anchored to the bottom
# stays inside the window that way.
function Set-DialogScale($d) {
    $a = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea; $by = $(if ($uiScale -ge 1.4) { $uiScale } else { 1 })
    $d.Size = New-Object System.Drawing.Size ([int][Math]::Min($d.Width, $a.Width / $by)), ([int][Math]::Min($d.Height, $a.Height / $by))
    if ($by -gt 1) { try { $d.Scale((New-Object System.Drawing.SizeF $by, $by)) } catch { } }
    if ($d.Width -gt $a.Width -or $d.Height -gt $a.Height) { $d.Size = New-Object System.Drawing.Size ([Math]::Min($d.Width, $a.Width)), ([Math]::Min($d.Height, $a.Height)) }
    $d.Add_Shown({
        $a = [System.Windows.Forms.Screen]::FromControl($form).WorkingArea
        $d.Location = New-Object System.Drawing.Point ([Math]::Max($a.Left, [Math]::Min($d.Left, $a.Right - $d.Width))), ([Math]::Max($a.Top, [Math]::Min($d.Top, $a.Bottom - $d.Height)))
    })
}
function New-OtherDialog([string]$title, [int]$w, [int]$h) {
    $d = New-Object System.Windows.Forms.Form
    $d.Text = $title; $d.FormBorderStyle = 'FixedDialog'; $d.MaximizeBox = $false; $d.MinimizeBox = $false; $d.ShowInTaskbar = $false
    if ($form.Icon) { $d.Icon = $form.Icon }
    $d.StartPosition = 'CenterParent'; $d.Font = $uiFont; $d.BackColor = [MtUi]::Bg; $d.ForeColor = $ink
    $d.ClientSize = New-Object System.Drawing.Size $w, $h
    return $d
}

# Once per PC: the invite link of the stats page and the group password. Returns whether this PC is connected now.
function Show-OtherSetup {
    $d = New-OtherDialog '看别的机器排过哪些单' 600 286
    try {
        $head = New-Text $(if ($script:ShareLost) { '要重新连一次：换了 Windows 用户，或者记录坏了。' } else { '连上统计网页的记录，每台电脑只要做一次。' }) $boldFont $ink; $head.Location = '22,14'
        $how = New-Text "1. 打开统计网页，点「同步设置」，在「邀请链接」旁边点「复制」。`n2. 回到这里，链接会自己填好；再填你们组的密码。" $uiFont $grey
        $how.AutoSize = $false; $how.Location = '22,40'; $how.Size = New-Object System.Drawing.Size(556, 48)
        $l1 = New-Text '邀请链接' $uiFont $ink; $l1.Location = '22,102'
        $f1 = New-Object MtField; $f1.Location = '110,94'; $f1.Width = 468; $f1.Box.Font = $uiFont; $f1.Box.UseSystemPasswordChar = $true   # it holds the access key: not for people standing by
        $l2 = New-Text '组密码' $uiFont $ink; $l2.Location = '22,144'
        $f2 = New-Object MtField; $f2.Location = '110,136'; $f2.Width = 468; $f2.Box.Font = $uiFont; $f2.Box.UseSystemPasswordChar = $true
        $say = New-Text '' $smallFont $grey; $say.AutoSize = $false; $say.Location = '22,178'; $say.Size = New-Object System.Drawing.Size(556, 54); $say.Anchor = 'Top,Bottom,Left,Right'; $say.UseMnemonic = $false
        $note = '只读记录，不会改网页上的东西。链接和密码只留在这台电脑上，加密保存。'
        $say.Text = $note
        $go = New-FlatButton '连接' $true; $go.Width = 110; $go.Location = '468,240'
        $no = New-FlatButton '取消' $false; $no.Width = 90; $no.Location = '368,240'
        $s = @{ Task = $null; Repo = ''; Token = ''; Ok = $false; Clip = '' }
        # The link that was copied last is taken by itself, when the window opens and when one comes back to it.
        $paste = {
            if ($s.Task) { return }
            $t = ''; try { $t = [System.Windows.Forms.Clipboard]::GetText() } catch { }
            if (-not $t -or $t -eq $s.Clip -or $null -eq (ConvertFrom-InviteLink $t)) { return }
            $s.Clip = $t; $f1.Box.Text = $t.Trim(); $say.Text = '链接已经填好，填组密码就行。'; $say.ForeColor = $grey; [void]$f2.Box.Focus()
        }
        $wait = New-Object System.Windows.Forms.Timer; $wait.Interval = 150
        $wait.Add_Tick({
            if (-not $s.Task -or -not $s.Task.IsCompleted) { return }
            $wait.Stop(); $r = $null; try { $r = $s.Task.Result } catch { }; $s.Task = $null
            $go.Enabled = $true; $f1.Enabled = $true; $f2.Enabled = $true
            $why = $(if ($null -eq $r) { '没连成，再试一次。' } else { Get-LinkProblem $r.Problem })
            if (-not $why) { try { Set-Share $s.Repo $s.Token $r } catch { $why = "连上了，但没法存在这台电脑上：$($_.Exception.Message)" } }
            if ($why) { $say.Text = $why; $say.ForeColor = $errInk; return }
            $s.Ok = $true; $d.Close()
        })
        $go.Add_Click({
            if ($s.Task) { return }
            $k = ConvertFrom-InviteLink $f1.Box.Text
            if ($null -eq $k) { $say.Text = '这不是邀请链接。要统计网页「同步设置」里复制的那一条，里面有 #join=。'; $say.ForeColor = $errInk; [void]$f1.Box.Focus(); return }
            $pass = $f2.Box.Text.Trim()   # the page trims it too
            if (-not $pass) { $say.Text = '还没填组密码。'; $say.ForeColor = $errInk; [void]$f2.Box.Focus(); return }
            $s.Repo = $k.Repo; $s.Token = $k.Token
            $say.Text = '正在连…'; $say.ForeColor = $grey; $go.Enabled = $false; $f1.Enabled = $false; $f2.Enabled = $false
            $s.Task = [MtShare]::Connect($k.Repo, $k.Token, $pass); $wait.Start()
        })
        $no.Add_Click({ $d.Close() })
        $d.AcceptButton = $null
        foreach ($b in $f1.Box, $f2.Box) { $b.Add_KeyDown({ if ($_.KeyCode -eq 'Enter') { $_.SuppressKeyPress = $true; $go.PerformClick() } }) }
        foreach ($b in $go, $no) { $b.Anchor = 'Bottom,Right' }
        $d.Controls.AddRange(@($head, $how, $l1, $f1, $l2, $f2, $say, $no, $go))
        Set-DialogScale $d
        $d.Add_Activated({ & $paste })
        Set-WindowLook $d
        [void]$d.ShowDialog($form)
        $wait.Stop(); $wait.Dispose()
        if ($s.Ok) { Start-OtherLook; Show-OtherLine }
        return $s.Ok
    } finally { $d.Dispose() }
}

# Every machine with its newest record, and how fresh that is.
function Show-OtherMachines {
    $d = New-OtherDialog '别的机器排过哪些单' 640 420
    try {
        $head = New-Text '' $boldFont $ink; $head.AutoSize = $false; $head.AutoEllipsis = $true; $head.Location = '22,16'; $head.Size = New-Object System.Drawing.Size(596, 26)
        $card = New-Object MtCard; $card.Location = '20,50'; $card.Size = New-Object System.Drawing.Size(600, 212)
        $list = New-PlanGrid @(@('name', '机器', 130), @('last', '最后一次记录', 150), @('files', '那天的排版文件', 120), @('page', '统计网页', -100)); $list.Location = '8,8'; $list.Size = New-Object System.Drawing.Size(584, 196)
        $list.Columns['files'].DefaultCellStyle.Alignment = 'MiddleRight'; $list.Columns['files'].HeaderCell.Style.Alignment = 'MiddleRight'
        $card.Controls.Add($list)
        $note = New-Text "网页开着、开了自动读取的机器才会有新记录；网页没开的，之后排的单这里看不到。`n标出来的单不会自动去掉勾，开始排版前会问。只看最近 $($script:OtherDays) 天，不会改网页上的东西。" $smallFont $grey
        $note.AutoSize = $false; $note.Location = '22,272'; $note.Size = New-Object System.Drawing.Size(596, 84)
        $off = New-FlatButton '断开' $false; $off.Width = 80; $off.Location = '20,370'
        $change = New-FlatButton '换链接或密码' $false; $change.Width = 126; $change.Location = '108,370'
        $again = New-FlatButton '再读一次' $false; $again.Width = 100; $again.Location = '410,370'
        $close = New-FlatButton '关闭' $true; $close.Width = 100; $close.Location = '520,370'
        $s = @{ Next = ''; Said = 'x' }
        $paint = {
            $now = Get-Date; $gap = Get-OtherGap $now; $busy = ($null -ne $script:OtherLook)
            $say = $(if ($busy) { '正在读…' } elseif ($gap) { "$gap。" } else { "$(Get-MomentText $script:OtherOk $now) 读到的：" })
            $key = "$say $([MtShare]::Version) $($now.Minute)"; if ($key -eq $s.Said) { return }; $s.Said = $key
            $head.Text = $say; $head.ForeColor = $(if ($busy -or -not $gap) { $ink } else { $warnInk }); $again.Enabled = -not $busy
            $list.Rows.Clear()
            foreach ($m in (Get-OtherMachines $now)) {
                $at = $(if ($m.Updated -eq [DateTime]::MinValue) { "$($m.Day.Month).$($m.Day.Day)" } else { Get-MomentText $m.Updated $now })
                $page = $(if (-not $m.Auto) { '没开自动读取' } elseif (-not [MtShare]::PeersKnown) { '不知道开没开' } elseif ($m.Open) { '开着' } else { '没开' })
                $r = $list.Rows[$list.Rows.Add("$($m.Name)$(if ($m.Mine) { '（这台）' })", $at, $m.Files, $page)]
                if ($page -ne '开着' -and -not $m.Mine) { $r.Cells['page'].Style.ForeColor = $warnInk }
            }
            $list.CurrentCell = $null; $list.ClearSelection()
        }
        $tick = New-Object System.Windows.Forms.Timer; $tick.Interval = 300
        $tick.Add_Tick({ try { if ($script:OtherLook -and $script:OtherLook.Done.IsCompleted) { [void](Receive-OtherLook) }; & $paint } catch { } })
        $again.Add_Click({ Start-OtherLook; & $paint })
        $change.Add_Click({ $s.Next = 'change'; $d.Close() })
        $off.Add_Click({ $s.Next = 'off'; $d.Close() })
        $close.Add_Click({ $d.Close() })
        # On a small screen the list gets shorter (it scrolls), text and buttons stay.
        $card.Anchor = 'Top,Bottom,Left,Right'; $list.Anchor = 'Top,Bottom,Left,Right'; $note.Anchor = 'Bottom,Left,Right'
        foreach ($b in $off, $change) { $b.Anchor = 'Bottom,Left' }; foreach ($b in $again, $close) { $b.Anchor = 'Bottom,Right' }
        $d.Controls.AddRange(@($head, $card, $note, $off, $change, $again, $close))
        Set-DialogScale $d
        $d.Add_Shown({ & $paint; $tick.Start(); [void]$close.Focus() })
        Set-WindowLook $d
        [void]$d.ShowDialog($form)
        $tick.Stop(); $tick.Dispose()
    } finally { $d.Dispose() }
    if ($s.Next -eq 'change') { if (Show-OtherSetup) { Show-OtherMachines } }
    elseif ($s.Next -eq 'off' -and (Show-Ask "断开以后，就看不到别的机器排过哪些单了。`n要再看得重新填链接和密码。断开吗？" 'YesNo' 'None' 'Button2') -eq 'Yes') { Clear-Share }
    Update-OtherMarks
    Show-OtherLine
}
