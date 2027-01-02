# Drives the Mengtai auto-layout window. Needs Win32.ps1, Ocr.ps1, DragDrop.ps1, TitleParse.ps1, ImageCheck.ps1, Locate.ps1, Digits.ps1 first.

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
$script:Toolbar = $null             # where the buttons were last seen in this run, relative to the window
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

# A short diary of the run, so a problem on another PC can be explained afterwards: %APPDATA%\mengtai_batch\run.log
function Write-RunLog([string]$text) {
    try {
        $dir = Join-Path $env:APPDATA 'mengtai_batch'
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        $file = Join-Path $dir 'run.log'
        if ((Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file).Length -gt 500KB) { Move-Item -LiteralPath $file ($file + '.old') -Force }
        [System.IO.File]::AppendAllText($file, ("{0} {1}`r`n" -f (Get-Date -Format 'MM-dd HH:mm:ss.fff'), $text), (New-Object System.Text.UTF8Encoding $false))
    } catch { }
}

# Remember the window size at the start of a run; later checks fail if it changes.
function Set-LayoutBaseline {
    $h = Find-LayoutWindow
    if ($h -eq [IntPtr]::Zero) { throw '找不到"蒙泰自动排版系统"窗口，请先打开它。' }
    if ([MtWin]::IsIconic($h)) { [MtWin]::Activate($h); Start-Sleep -Milliseconds 500 }
    Move-LayoutIntoView $h
    $script:BaselineSize = (Get-WindowBounds $h).Size
    $script:Toolbar = $null
    Update-LayoutScale
    $b = Get-WindowBounds $h; $a = [MtWin]::WorkArea($h)
    Write-RunLog "开始：窗口 $($b.X),$($b.Y) $($b.Width)x$($b.Height)，屏幕 $($a -join ',')，系统缩放 $(Get-SystemScale $h)，采用缩放 $($script:Scale)，工具栏 $(if ($script:Toolbar) { $script:Toolbar.Send -join ',' } else { '没看到' })，标题 '$([MtWin]::Caption($h))'，列表 $([MtWin]::ListCount($h))"
}

# Part of the window can hang over the edge of the screen; then buttons cannot be clicked. Moves it back, same size.
function Move-LayoutIntoView([IntPtr]$h) {
    if ([MtWin]::IsZoomed($h)) { return }
    $b = Get-WindowBounds $h; $a = [MtWin]::WorkArea($h)
    $x = [Math]::Max($a[0], [Math]::Min($b.X, $a[0] + $a[2] - $b.Width))
    $y = [Math]::Max($a[1], [Math]::Min($b.Y, $a[1] + $a[3] - $b.Height))
    if ($x -ne $b.X -or $y -ne $b.Y) { [MtWin]::MoveBy($h, $x - $b.X, $y - $b.Y); Start-Sleep -Milliseconds 300 }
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
    # Another program can take the front for a moment (a chat message, a closing window), so try a few times.
    for ($i = 1; $i -le 5 -and [MtWin]::GetForegroundWindow() -ne $h; $i++) { [MtWin]::Activate($h); Start-Sleep -Milliseconds 200 }
    if ([MtWin]::GetForegroundWindow() -ne $h) { throw '排版窗口没能放到最前面（可能被别的窗口或弹窗挡住）。请点一下排版窗口再重试。' }
    return $h
}

# Rests the mouse on the title bar, so nothing in the window is highlighted or covered by a tip when a picture is taken.
function Move-MouseAway([IntPtr]$h) {
    $b = Get-WindowBounds $h; $s = $script:Scale
    $x = $b.X + [int][Math]::Min($b.Width * 0.66, $b.Width - 160 * $s); $y = $b.Y + [int](12 * $s)
    if ([MtWin]::RootAt($x, $y) -ne $h) { return }
    $now = [System.Windows.Forms.Cursor]::Position
    if ([Math]::Abs($now.X - $x) -le 2 -and [Math]::Abs($now.Y - $y) -le 2) { return }
    [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point $x, $y
    Start-Sleep -Milliseconds 150
}

# A measured rectangle in pixels of this PC, cut off at the window edge.
function Get-LayoutRegion([string]$name) {
    $r = $script:Layout[$name]; $s = $script:Scale
    $size = (Get-WindowBounds (Find-LayoutWindow)).Size
    $x = [int]($r[0] * $s); $y = [int]($r[1] * $s)
    $right = $(if ($name -eq 'Title') { $size.Width - [int](140 * $s) } else { $size.Width })   # not the window buttons
    $w = [Math]::Max(1, [Math]::Min([int]($r[2] * $s), $right - $x))
    $h = [Math]::Max(1, [Math]::Min([int]($r[3] * $s), $size.Height - $y))
    return New-Object System.Drawing.Rectangle $x, $y, $w, $h
}

function Get-ToolbarImage {
    $h = Assert-LayoutReady
    Move-MouseAway $h
    $size = (Get-WindowBounds $h).Size
    $w = [int][Math]::Min($size.Width / 2, 700); $hh = [int][Math]::Min($size.Height / 3, 400)
    return Get-WindowImage $h (New-Object System.Drawing.Rectangle 0, 0, $w, $hh) 'Screen'
}

# Display scaling: from the distance between the buttons, or what Windows reports when they are not found
# (with an empty list some buttons can be grey).
function Update-LayoutScale {
    $script:Scale = Get-SystemScale (Find-LayoutWindow)
    $img = Get-ToolbarImage
    try { $bar = Find-LayoutToolbar $img } finally { $img.Dispose() }
    if ($bar) { $script:Scale = ConvertTo-LayoutScale $bar.Pitch; if ($bar.SendSeen) { $script:Toolbar = $bar } }
}

# Saves the picture and the diary on the desktop so the problem can be looked at. Returns the picture's name.
function Save-ProblemPicture([System.Drawing.Bitmap]$bmp) {
    $name = 'mengtai_problem_' + (Get-Date -Format 'yyyyMMdd_HHmmss') + '.png'
    $file = Join-Path ([Environment]::GetFolderPath('Desktop')) $name
    $bmp.Save($file)
    try { Get-Content -LiteralPath (Join-Path $env:APPDATA 'mengtai_batch\run.log') -Tail 80 -Encoding UTF8 | Set-Content -LiteralPath ($file -replace 'png$', 'txt') -Encoding UTF8 } catch { }
    return $name
}

function Stop-NotFound([IntPtr]$h, [string]$what) {
    Write-RunLog "认不出 $what"
    $img = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Screen'
    try { $file = Save-ProblemPicture $img } finally { $img.Dispose() }
    throw "认不出排版窗口里的$what，没有点。（这台电脑显示缩放 $([int]($script:Scale * 100))%）截图在桌面：$file"
}

# Where to click, relative to the window. Looks at the window right before every click. When a look fails it looks
# again, then uses the place where the same button was seen earlier in this run (the window size has not changed),
# then the measured place if the button is really drawn there. Otherwise it stops and clicks nothing.
function Get-LayoutPoint([string]$name) {
    $fixed = $script:Layout[$name]
    for ($try = 1; $try -le 6; $try++) {
        $h = Assert-LayoutReady
        if ($name -eq 'ListRow') {
            $rows = Get-LayoutRows
            if ($rows.Count -gt 0) { return @([int]($fixed[0] * $script:Scale), $rows[0]) }
        } else {
            $img = Get-ToolbarImage
            try {
                $bar = Find-LayoutToolbar $img
                if ($bar) {
                    $script:Scale = ConvertTo-LayoutScale $bar.Pitch
                    if ($bar.SendSeen) { $script:Toolbar = $bar }
                    if ($name -ne 'Send' -or $bar.SendSeen -or $script:Scale -eq 1) { return $bar[$name] }
                }
                if ($try -ge 3 -and $script:Toolbar) {
                    Write-RunLog "这次没看清 $name，用之前看到的位置 $($script:Toolbar[$name] -join ',')"
                    return $script:Toolbar[$name]
                }
                $x = [int]($fixed[0] * $script:Scale); $y = [int]($fixed[1] * $script:Scale)
                if ($try -ge 3 -and (Test-ButtonLook (Get-BitmapBytes $img) $img.Width $img.Height $name $x $y ([int](17 * $script:Scale)))) { return @($x, $y) }
            } finally { $img.Dispose() }
        }
        if ($script:Scale -eq 1 -and $try -ge 2) { return $fixed }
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
    [MtWin]::ClickAt($x, $y)
    Write-RunLog "点 $name $($p -join ',')"
    Start-Sleep -Milliseconds 80
    Move-MouseAway $h
}

# Middle (y, relative to the window) of the first rows of the file list; empty when the list is empty.
# The header can be higher on another PC (its text wraps), so the rows are searched, not assumed.
function Get-LayoutRows {
    $h = Assert-LayoutReady
    Move-MouseAway $h
    $r = Get-LayoutRegion 'Names'
    $img = Get-WindowImage $h $r 'Screen'
    try { $lines = Find-TextLines $img $script:Scale $r.Y } finally { $img.Dispose() }
    if ($lines.Count -eq 0 -or $lines[0] -gt 115 * $script:Scale) { return , @() }
    return , $lines
}

function Get-LayoutSettingsImage {
    $h = Assert-LayoutReady
    Move-MouseAway $h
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
    # A tip (the yellow box with a path) shows up when the mouse is moved over the panel and is no change of the
    # settings. So look again with the mouse moved away, and stop only when it stays different.
    for ($look = 1; ; $look++) {
        $now = Get-LayoutSettingsImage
        $diff = Compare-Bitmap $script:SettingsBaseline $now
        if ($diff -le 30 -or $look -ge 8) { break }
        $now.Dispose()
        Write-RunLog "设置区有 $diff 个点不一样，可能是提示框挡着，再看一次（$look）"
        Start-Sleep -Milliseconds 1000
        Assert-NotStopped
    }
    if ($diff -gt 30) {
        $dir = Join-Path ([Environment]::GetFolderPath('Desktop')) ('mengtai_settings_changed_' + (Get-Date -Format 'yyyyMMdd_HHmmss'))
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        $script:SettingsBaseline.Save((Join-Path $dir 'before.png'))
        $now.Save((Join-Path $dir 'now.png'))
        # The person looks at the settings now; what they leave there is what the rest of the run is compared with.
        $script:SettingsBaseline.Dispose(); $script:SettingsBaseline = $null
        $now.Dispose()
        Write-RunLog "设置区有 $diff 个点不一样"
        throw "排版窗口左边的设置和开始时不一样了，没有发送。请检查设置，确认没问题再点重试，会按现在的设置继续。对比图在桌面：$(Split-Path -Leaf $dir)"
    }
    $now.Dispose()
}

# On a larger display scaling the title is drawn larger, so it needs less enlargement.
function Get-TitleZoom { if ($script:Scale -le 1.3) { return 2.0 } else { return 2.5 / $script:Scale } }

function Read-LayoutTitle {
    $h = Assert-LayoutReady
    $img = Get-WindowImage $h (Get-LayoutRegion 'Title') 'Screen'
    try { $text = Read-ImageText $img (Get-TitleZoom) } finally { $img.Dispose() }
    $r = ConvertFrom-TitleText $text
    $r.Text = $text
    # Real window text, where Mengtai gives it, is never misread.
    if (-not $r.Exact) {
        $own = ConvertFrom-TitleText ([MtWin]::Caption($h))
        if ($own.Exact) { $r.Images = $own.Images; $r.Copies = $own.Copies; $r.Exact = $true }
        $r.Success = ($r.Success -or $own.Success)
    }
    # With an empty list the title shows no count (and OCR often reads nothing), so look at the first row.
    if ($null -eq $r.Images -and (Get-LayoutRows).Count -eq 0) { $r.Images = 0; $r.Exact = $true }
    return $r
}

# Reads the title in several ways and compares with $expected. Returns State (match, differs, unclear), Images, Copies, Text.
function Read-LayoutCount([int]$expected) {
    $h = Assert-LayoutReady
    $img = Get-WindowImage $h (Get-LayoutRegion 'Title') 'Screen'
    $all = @(); $z = Get-TitleZoom
    try {
        foreach ($way in @(@(1.0, $false), @(1.5, $false), @(1.5, $true), @(2.0, $false), @(1.0, $true), @(2.0, $true))) {
            $text = Read-ImageText $img -zoom ($z * $way[0]) -contrast:($way[1])
            $r = ConvertFrom-TitleText $text; $r.Text = $text
            $all += $r
        }
    } finally { $img.Dispose() }
    # A standard Windows list, where there is one, gives the number itself. It only ever confirms.
    if ([MtWin]::ListCount($h) -eq $expected) { $all += @{ Images = $expected; Copies = $null; Exact = $true; Text = "列表 $expected" } }
    $res = Resolve-CountReadings $all $expected
    $res.Copies = ($all | Where-Object { $null -ne $_.Copies } | Select-Object -First 1).Copies
    $res.Text = (@($all | ForEach-Object { $_.Text }) | Select-Object -Unique) -join ' / '
    Write-RunLog "数量：要 $expected，结果 $($res.State) $($res.Images)，读到 $($res.Text)"
    return $res
}

# One look at the digits themselves (Digits.ps1). Images is $null when they cannot be told for sure.
function Read-LayoutDigits([switch]$searchFonts) {
    $h = Assert-LayoutReady
    $img = Get-WindowImage $h (Get-LayoutRegion 'Title') 'Screen'
    try {
        $d = Read-TitleDigits $img
        if ($searchFonts -and $null -eq $d.Images -and $d.Seen -and (Add-DigitFonts $img)) {
            Write-RunLog "数字的字体不在常见的里面，找到最像的：$($script:DigitFonts[0..2] -join '、')"
            $d = Read-TitleDigits $img
        }
        return $d
    } finally { $img.Dispose() }
}

# Waits until the title shows the expected picture count; returns the last reading, with its State.
# The digits are compared with 0 to 9 first. Text recognition is only asked when that gives no clear number.
function Wait-LayoutCount([int]$expected, [int]$timeoutMs = 8000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    do {
        $d = $null
        if ($expected -gt 0) {
            $d = Read-LayoutDigits -searchFonts:($sw.ElapsedMilliseconds -gt 1500)
            if ($d.Images -eq $expected) {
                Write-RunLog "数量：要 $expected，数字对上了 $($d.Text)"
                return @{ State = 'match'; Images = $expected; Copies = $d.Copies; Exact = $true; Text = $d.Text }
            }
        }
        if ($null -eq $d -or $null -eq $d.Images) {
            $r = Read-LayoutTitle
            if ($r.Images -eq $expected -and $r.Exact) { $r.State = 'match'; return $r }
            if ($expected -gt 0 -and ($null -eq $r.Images -or -not $r.Exact)) {
                $r = Read-LayoutCount $expected
                if ($r.State -eq 'match') { return $r }
            }
        }
        Start-Sleep -Milliseconds 200
    } while ($sw.ElapsedMilliseconds -lt $timeoutMs)
    if ($expected -le 0) { $r.State = 'differs'; return $r }
    $r = Read-LayoutCount $expected
    $d = Read-LayoutDigits
    if ($null -ne $d.Images) {
        if ($d.Images -eq $expected) { $r.State = 'match'; $r.Images = $expected }
        elseif ($r.State -eq 'match') { $r.State = 'unclear'; $r.Images = $null }   # the two ways contradict each other
        else { $r.State = 'differs'; $r.Images = $d.Images }
        if ($null -ne $d.Copies) { $r.Copies = $d.Copies }
    }
    Write-RunLog "数量：要 $expected，最后 $($r.State) $($r.Images)，数字 $($d.Text)"
    if ($r.State -ne 'match') { $r.Picture = Save-CountPicture $expected "$($r.State) $($r.Images)" $r.Text $d.Text }
    return $r
}

# Keeps what the title looked like and what was read from it, newest on top, in one picture on the desktop that can be sent.
# Returns its name, $null when it could not be saved.
function Save-CountPicture([int]$expected, [string]$result, [string]$text, [string]$digits, [string]$dir = [Environment]::GetFolderPath('Desktop')) {
    $name = 'mengtai_problem_读数.png'
    $title = $null; $old = $null; $new = $null; $g = $null; $font = $null
    try {
        $file = Join-Path $dir $name
        $title = Get-WindowImage (Find-LayoutWindow) (Get-LayoutRegion 'Title') 'Screen'
        if (Test-Path -LiteralPath $file) {
            $ms = New-Object System.IO.MemoryStream (, [System.IO.File]::ReadAllBytes($file))
            $old = New-Object System.Drawing.Bitmap $ms
        }
        $wide = 1600; $k = [Math]::Max(1, [int][Math]::Floor($wide / $title.Width)); $strip = $title.Height * $k + 120
        $oldHigh = $(if ($old) { [Math]::Min($old.Height, 2400) } else { 0 })   # about the last ten
        $new = New-Object System.Drawing.Bitmap $wide, ($strip + $oldHigh)
        $g = [System.Drawing.Graphics]::FromImage($new)
        $g.Clear([System.Drawing.Color]::White)
        $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::NearestNeighbor   # the real points, only larger
        $g.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::Half
        $g.DrawImage($title, (New-Object System.Drawing.Rectangle 0, 34, ($title.Width * $k), ($title.Height * $k)), 0, 0, $title.Width, $title.Height, [System.Drawing.GraphicsUnit]::Pixel)
        $font = New-Object System.Drawing.Font 'Microsoft YaHei', 16, ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $black = [System.Drawing.Brushes]::Black
        $g.DrawString("$(Get-Date -Format 'MM-dd HH:mm:ss')  文件夹里 $expected 个，结果 $result，显示缩放 $([int]($script:Scale * 100))%", $font, $black, 4, 6)
        $g.DrawString("认字：$text`n认数字：$digits", $font, $black, (New-Object System.Drawing.RectangleF 4, (38 + $title.Height * $k), ($wide - 8), 78))
        if ($old) { $g.DrawImage($old, (New-Object System.Drawing.Rectangle 0, $strip, $old.Width, $oldHigh), 0, 0, $old.Width, $oldHigh, [System.Drawing.GraphicsUnit]::Pixel) }
        $g.Dispose(); $g = $null
        $new.Save($file, [System.Drawing.Imaging.ImageFormat]::Png)
        return $name
    } catch { Write-RunLog "没存下读数的图：$($_.Exception.Message)"; return $null }
    finally { foreach ($x in $g, $font, $title, $old, $new) { if ($x) { $x.Dispose() } } }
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
    $b = Get-WindowBounds $h; $a = [MtWin]::WorkArea($h)
    # Only the part of the window that is on the screen counts.
    $size = New-Object System.Drawing.Size ([Math]::Min($b.Width, $a[0] + $a[2] - $b.X)), ([Math]::Min($b.Height, $a[1] + $a[3] - $b.Y))
    $dropAt = New-Object System.Drawing.Point ([int]($to[0] * $s)), ([int]($to[1] * $s))
    $dragFrom = New-Object System.Drawing.Point ([Math]::Min([int]($from[0] * $s), $size.Width - 90)), ([Math]::Min([int]($from[1] * $s), $size.Height - 60))
    $ok = Invoke-FileDrop @($folder) $h $dropAt $dragFrom
    Write-RunLog "拖放 $folder ：$ok"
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

function Wait-LayoutSuccess([int]$timeoutMs = 30000) {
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
# Fine when the list is already empty (cleared by hand).
function Clear-LayoutList {
    if ((Get-LayoutRows).Count -eq 0 -and (Read-LayoutTitle).Images -eq 0) { return }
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
        $r = Wait-LayoutCount 0 6000
        if ($r.Images -eq 0) { return }
    }
    throw "清空 3 次后标题栏还不是 总图片数:0（识别到：'$($r.Text)'）。"
}
