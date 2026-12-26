# Drives the Mengtai auto-layout window. Needs Win32.ps1, Ocr.ps1, DragDrop.ps1, TitleParse.ps1, ImageCheck.ps1, Locate.ps1 first.

# Positions relative to the window's visible top-left corner, measured 2026-12-21 at 100% display scaling.
# They are multiplied by $script:Scale. The buttons themselves are looked up in a picture of the window;
# their positions here are only used on a 100% PC when the picture does not show them.
$script:Layout = @{
    Plus     = @(19, 53)    # green +
    Delete   = @(60, 53)    # red X
    Send     = @(102, 53)   # 3rd paper plane, "发送到蒙泰"
    ListRow  = @(414, 79)   # first row of the file list (name column)
    ListDrop = @(414, 200)  # where dragged files are dropped
    DragFrom = @(560, 590)  # empty bottom-right corner of the list, where a drag starts
    Title    = @(34, 0, 530, 30)
    Names    = @(320, 70, 140, 80)  # name cells of the first rows, below the text of the list header
    Settings = @(4, 130, 256, 395)  # left settings panel (算法 ... 版内分组文字描述)
}
$script:Scale = 1.0                 # display scaling of this PC, set by Update-LayoutScale
$script:AddMethod = 'Drop'          # 'Drop' or 'Dialog'
$script:BaselineSize = $null
$script:StopRequested = $false
$script:SettingsBaseline = $null

function Test-StopRequested {
    if ($script:StopRequested) { return $true }
    if ([MtWin]::GetAsyncKeyState(0x1B) -band 0x8000) { $script:StopRequested = $true }
    return $script:StopRequested
}
function Assert-NotStopped { if (Test-StopRequested) { throw '已停止（按了 Esc 或【停止】）。' } }

# Remember the window size at the start of a run; later checks fail if it changes.
function Set-LayoutBaseline {
    $h = Find-LayoutWindow
    if ($h -eq [IntPtr]::Zero) { throw '找不到"蒙泰自动排版系统"窗口，请先打开它。' }
    $script:BaselineSize = (Get-WindowBounds $h).Size
    Update-LayoutScale
}

function Assert-LayoutReady {
    Assert-NotStopped
    $h = Find-LayoutWindow
    if ($h -eq [IntPtr]::Zero) { throw '找不到"蒙泰自动排版系统"窗口（被关掉了？）。' }
    if ([MtWin]::IsIconic($h)) { throw '排版窗口被最小化了。' }
    $b = Get-WindowBounds $h
    if ($script:BaselineSize -and ([Math]::Abs($b.Width - $script:BaselineSize.Width) -gt 4 -or [Math]::Abs($b.Height - $script:BaselineSize.Height) -gt 4)) {
        throw '排版窗口的大小被改动了，按钮位置会对不上。请恢复原来的大小再继续。'
    }
    if ([MtWin]::GetForegroundWindow() -ne $h) { [MtWin]::Activate($h); Start-Sleep -Milliseconds 200 }
    if ([MtWin]::GetForegroundWindow() -ne $h) { throw '排版窗口没能放到最前面（可能被别的窗口或弹窗挡住）。请点一下排版窗口再重试。' }
    return $h
}

# A measured rectangle in pixels of this PC, cut off at the window edge.
function Get-LayoutRegion([string]$name) {
    $r = $script:Layout[$name]; $s = $script:Scale
    $size = (Get-WindowBounds (Find-LayoutWindow)).Size
    $x = [int]($r[0] * $s); $y = [int]($r[1] * $s)
    $w = [Math]::Max(1, [Math]::Min([int]($r[2] * $s), $size.Width - $x))
    $h = [Math]::Max(1, [Math]::Min([int]($r[3] * $s), $size.Height - $y))
    return New-Object System.Drawing.Rectangle $x, $y, $w, $h
}

function Get-ToolbarImage {
    $h = Assert-LayoutReady
    $size = (Get-WindowBounds $h).Size
    return Get-WindowImage $h (New-Object System.Drawing.Rectangle 0, 0, ([int]($size.Width / 2)), ([int]($size.Height / 3))) 'Screen'
}

# Display scaling: from the distance between the buttons, or what Windows reports when they are not found
# (with an empty list some buttons can be grey).
function Update-LayoutScale {
    $script:Scale = Get-SystemScale
    $img = Get-ToolbarImage
    try { $bar = Find-LayoutToolbar $img } finally { $img.Dispose() }
    if ($bar) { $script:Scale = ConvertTo-LayoutScale $bar.Pitch }
}

# Saves a picture on the desktop so the problem can be looked at. Returns its name.
function Save-ProblemPicture([System.Drawing.Bitmap]$bmp) {
    $name = 'mengtai_problem_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '.png'
    $bmp.Save((Join-Path ([Environment]::GetFolderPath('Desktop')) $name))
    return $name
}

function Stop-NotFound([IntPtr]$h, [string]$what) {
    $img = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Screen'
    try { $file = Save-ProblemPicture $img } finally { $img.Dispose() }
    throw "认不出排版窗口里的$what，没有点。（这台电脑显示缩放 $([int]($script:Scale * 100))%）截图在桌面：$file"
}

# Where to click, relative to the window. Looks at the window right before every click.
function Get-LayoutPoint([string]$name) {
    $fixed = $script:Layout[$name]
    for ($try = 1; $try -le 5; $try++) {
        $h = Assert-LayoutReady
        if ($name -eq 'ListRow') {
            $rows = Get-LayoutRows
            if ($rows.Count -gt 0) { return @([int]($fixed[0] * $script:Scale), $rows[0]) }
        } else {
            $img = Get-ToolbarImage
            try { $bar = Find-LayoutToolbar $img } finally { $img.Dispose() }
            if ($bar) {
                $script:Scale = ConvertTo-LayoutScale $bar.Pitch
                if ($name -ne 'Send' -or $bar.SendSeen -or $script:Scale -eq 1) { return $bar[$name] }
            }
        }
        if ($script:Scale -eq 1) { return $fixed }
        Start-Sleep -Milliseconds 300   # the window may still be drawing
    }
    Stop-NotFound $h (@{ Plus = '绿色加号'; Delete = '红叉'; Send = '【发送】按钮'; ListRow = '文件列表第一行' }[$name])
}

function Invoke-LayoutClick([string]$name) {
    $p = Get-LayoutPoint $name
    $h = Assert-LayoutReady
    $b = Get-WindowBounds $h
    $x = $b.X + $p[0]; $y = $b.Y + $p[1]
    if ([MtWin]::RootAt($x, $y) -ne $h) { throw "要点的位置（$name）被别的窗口挡住了，或不在屏幕上，没有点。" }
    $old = [System.Windows.Forms.Cursor]::Position
    [MtWin]::ClickAt($x, $y)
    Start-Sleep -Milliseconds 80
    [System.Windows.Forms.Cursor]::Position = $old
}

# Middle (y, relative to the window) of the first rows of the file list; empty when the list is empty.
# The header can be higher on another PC (its text wraps), so the rows are searched, not assumed.
function Get-LayoutRows {
    $h = Assert-LayoutReady
    $r = Get-LayoutRegion 'Names'
    $img = Get-WindowImage $h $r 'Screen'
    try { $lines = Find-TextLines $img $script:Scale $r.Y } finally { $img.Dispose() }
    if ($lines.Count -eq 0 -or $lines[0] -gt 115 * $script:Scale) { return , @() }
    return , $lines
}

function Get-LayoutSettingsImage {
    $h = Assert-LayoutReady
    # 'Print' can come back unscaled on a scaled display, so take the picture from the screen there.
    $method = $(if ($script:Scale -eq 1) { 'Print' } else { 'Screen' })
    return Get-WindowImage $h (Get-LayoutRegion 'Settings') $method
}

# Start of a run: forget the old picture. The panel greys some buttons while the list has files,
# so the reference picture is taken at the first send of the run (list filled), not at Start.
function Save-LayoutSettings {
    if ($script:SettingsBaseline) { $script:SettingsBaseline.Dispose() }
    $script:SettingsBaseline = $null
}

# Stops before sending if anything in the settings panel looks different from the first send of this run.
function Assert-LayoutSettingsUnchanged {
    if (-not $script:SettingsBaseline) { $script:SettingsBaseline = Get-LayoutSettingsImage; return }
    $now = Get-LayoutSettingsImage
    $diff = Compare-Bitmap $script:SettingsBaseline $now
    if ($diff -gt 30) {
        $dir = Join-Path ([Environment]::GetFolderPath('Desktop')) ('mengtai_settings_changed_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $script:SettingsBaseline.Save((Join-Path $dir 'before.png'))
        $now.Save((Join-Path $dir 'now.png'))
        $now.Dispose()
        throw "排版窗口左边的设置和开始时不一样了，没有发送。请检查设置。对比图在桌面：$(Split-Path -Leaf $dir)"
    }
    $now.Dispose()
}

function Read-LayoutTitle {
    $h = Assert-LayoutReady
    $img = Get-WindowImage $h (Get-LayoutRegion 'Title') 'Screen'
    try { $text = Read-ImageText $img } finally { $img.Dispose() }
    $r = ConvertFrom-TitleText $text
    $r.Text = $text
    # With an empty list the title shows no count (and OCR often reads nothing), so look at the first row.
    if ($null -eq $r.Images -and (Get-LayoutRows).Count -eq 0) { $r.Images = 0 }
    return $r
}

# Waits until the title shows the expected picture count; returns the last reading.
function Wait-LayoutCount([int]$expected, [int]$timeoutMs = 5000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    do {
        $r = Read-LayoutTitle
        if ($r.Images -eq $expected) { return $r }
        Start-Sleep -Milliseconds 200
    } while ($sw.ElapsedMilliseconds -lt $timeoutMs)
    return $r
}

function Add-FileViaDialog([string]$path) {
    $h = Assert-LayoutReady
    $procId = [MtWin]::PidOf($h)
    Invoke-LayoutClick 'Plus'
    $dlg = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($dlg -eq [IntPtr]::Zero -and $sw.ElapsedMilliseconds -lt 5000) {
        Start-Sleep -Milliseconds 100
        $dlg = [MtWin]::FindTopDialog('选择图片文件', $procId)
    }
    if ($dlg -eq [IntPtr]::Zero) { throw '点了绿色"+"，但 5 秒内没有弹出"选择图片文件"。' }
    $combo = [MtWin]::GetDlgItem($dlg, 1148)
    $edit = [IntPtr]::Zero
    if ($combo -ne [IntPtr]::Zero) { $edit = [MtWin]::FindChildByClass($combo, 'Edit') }
    if ($edit -eq [IntPtr]::Zero) { $edit = [MtWin]::FindChildByClass($dlg, 'Edit') }
    if ($edit -eq [IntPtr]::Zero) { throw '选择图片文件框里找不到文件名输入栏。' }
    [void][MtWin]::SetText($edit, $path)
    [MtWin]::Click([MtWin]::GetDlgItem($dlg, 1))
    $sw.Restart()
    while ([MtWin]::IsWindow($dlg) -and [MtWin]::IsWindowVisible($dlg)) {
        if ($sw.ElapsedMilliseconds -gt 5000) { throw "选择图片文件框没有关闭：$path" }
        Start-Sleep -Milliseconds 100
    }
}

# Drop mode drags the order folder itself, like a person does: Mengtai takes the PSDs inside and uses the
# folder for the group label. Dragging the single files gave every group the same (wrong) label.
function Add-FilesToLayout([string[]]$paths, [string]$folder) {
    if ($script:AddMethod -eq 'Dialog') {
        foreach ($p in $paths) { Add-FileViaDialog $p }
        return
    }
    $h = Assert-LayoutReady
    $s = $script:Scale
    $to = $script:Layout.ListDrop; $from = $script:Layout.DragFrom
    $size = (Get-WindowBounds $h).Size
    $dropAt = New-Object System.Drawing.Point ([int]($to[0] * $s)), ([int]($to[1] * $s))
    $dragFrom = New-Object System.Drawing.Point ([Math]::Min([int]($from[0] * $s), $size.Width - 90)), ([Math]::Min([int]($from[1] * $s), $size.Height - 60))
    $old = [System.Windows.Forms.Cursor]::Position
    try { $ok = Invoke-FileDrop @($folder) $h $dropAt $dragFrom }
    finally { [System.Windows.Forms.Cursor]::Position = $old }
    if (-not $ok) { throw '拖放没有被排版窗口接收。' }
}

# Before sending, the title must not still show an old "成功", so the next success seen is this one.
function Send-Layout {
    Assert-LayoutSettingsUnchanged
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ((Read-LayoutTitle).Success) {
        if ($sw.ElapsedMilliseconds -gt 5000) { throw '标题栏一直显示"成功"，没法判断这次是否成功，没有发送。' }
        Start-Sleep -Milliseconds 200
    }
    Invoke-LayoutClick 'Send'
}

function Wait-LayoutSuccess([int]$timeoutMs = 15000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $timeoutMs) {
        if ((Read-LayoutTitle).Success) { return $true }
        Start-Sleep -Milliseconds 50
    }
    return $false
}

# True when Ctrl+A took effect: the second row is selected, or there is no second row.
function Test-LayoutAllSelected {
    $h = Assert-LayoutReady
    $rows = Get-LayoutRows
    if ($rows.Count -eq 0) { return ($script:Scale -eq 1) }
    if ($rows.Count -eq 1) { return $true }
    $n = Get-LayoutRegion 'Names'
    $half = [int](7 * $script:Scale)
    $img = Get-WindowImage $h (New-Object System.Drawing.Rectangle $n.X, ($rows[1] - $half), $n.Width, (2 * $half)) 'Screen'
    try { return (Test-RowSelected $img) } finally { $img.Dispose() }
}

# Click a row, Ctrl+A until everything is selected, then the red X. Never presses X with only one row selected.
function Clear-LayoutList {
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        Invoke-LayoutClick 'ListRow'
        Start-Sleep -Milliseconds 300
        $selected = $false
        for ($k = 1; $k -le 3 -and -not $selected; $k++) {
            [void](Assert-LayoutReady)
            [MtWin]::CtrlA()
            Start-Sleep -Milliseconds 300
            $selected = Test-LayoutAllSelected
        }
        if (-not $selected) { throw '按了 3 次 Ctrl+A 列表都没有全选，没有点红叉。' }
        Invoke-LayoutClick 'Delete'
        $r = Wait-LayoutCount 0 3000
        if ($r.Images -eq 0) { return }
    }
    throw "清空 3 次后标题栏还不是 总图片数:0（识别到：'$($r.Text)'）。"
}
