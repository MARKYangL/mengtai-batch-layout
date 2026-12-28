# 用一台"假电脑"测试整套点击：按不同的显示缩放画出排版窗口，再看程序点中了哪个按钮。
# 图标间距、行高等比例来自两台真实电脑（100% 和 125% 缩放）。
Add-Type -AssemblyName System.Drawing
try { Add-Type -AssemblyName System.Windows.Forms } catch { }
if (-not ('System.Windows.Forms.Cursor' -as [type])) {
    # Lets these tests also run where Windows Forms does not exist.
    Add-Type -ReferencedAssemblies ([System.Drawing.Point].Assembly.Location) -TypeDefinition 'namespace System.Windows.Forms { public static class Cursor { public static System.Drawing.Point Position; } }'
}
if (-not ('MtWin' -as [type])) {
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
public static class MtWin {
    public static int X, Y, W, H;
    public static int[] Screen = { 0, 0, 1920, 1040 };
    public static List<int[]> Clicks = new List<int[]>();
    public static int CtrlACount;
    public static int StolenFocus;
    public static string Title = "";
    public static long List = -1;
    public static bool Covered;
    public static short GetAsyncKeyState(int vk) { return 0; }
    public static bool IsIconic(IntPtr h) { return false; }
    public static bool IsZoomed(IntPtr h) { return false; }
    public static IntPtr GetForegroundWindow() { return new IntPtr(StolenFocus > 0 ? 2 : 1); }
    public static void Activate(IntPtr h) { if (StolenFocus > 0) StolenFocus--; }
    public static IntPtr RootAt(int x, int y) {
        bool screen = x >= Screen[0] && y >= Screen[1] && x < Screen[0] + Screen[2] && y < Screen[1] + Screen[3];
        return (screen && x >= X && y >= Y && x < X + W && y < Y + H) ? new IntPtr(Covered ? 3 : 1) : IntPtr.Zero;
    }
    public static void ClickAt(int x, int y) { Clicks.Add(new int[] { x - X, y - Y }); }
    public static void CtrlA() { CtrlACount++; }
    public static int[] WorkArea(IntPtr h) { return Screen; }
    public static void MoveBy(IntPtr h, int dx, int dy) { X += dx; Y += dy; }
    public static string Caption(IntPtr h) { return Title; }
    public static long ListCount(IntPtr h) { return List; }
}
"@
}
. (Join-Path $PSScriptRoot '..\src\TitleParse.ps1')
. (Join-Path $PSScriptRoot '..\src\ImageCheck.ps1')
$locate = Join-Path $PSScriptRoot '..\src\Locate.ps1'
if (Test-Path -LiteralPath $locate) { . $locate }
. (Join-Path $PSScriptRoot '..\src\Digits.ps1')
. (Join-Path $PSScriptRoot '..\src\Driver.ps1')
. (Join-Path $PSScriptRoot '..\src\Steps.ps1')
function Write-RunLog($text) { }
function Add-SentLog { }
function Set-RowResult($row, $text) { }

# Scale: display scaling. Header: height of the list header at 100% (its text can wrap to more lines).
function New-FakePc([double]$scale, [int]$header = 37, [int]$rows = 5, [double]$systemScale = 0) {
    [MtWin]::Screen = @(0, 0, 3840, 2100); [MtWin]::StolenFocus = 0; [MtWin]::Title = ''; [MtWin]::List = -1; [MtWin]::Covered = $false
    $script:StopRequested = $false; $script:Toolbar = $null
    $script:Pc = @{ Log = @(); AfterSend = ''; Flash = 0; DropAdds = 0; S = $scale; Header = $header; Rows = $rows; Selected = $false; Sent = 0; Deleted = 0; WrongDelete = 0; Missed = @()
        Texts = $null; TextAt = 0; Title = ''; HasToolbar = $true; ToolbarAfter = 0; RedGrey = $false; SystemScale = $(if ($systemScale) { $systemScale } else { $scale }) }
    [MtWin]::X = 300; [MtWin]::Y = 100
    [MtWin]::W = [int](704 * $scale); [MtWin]::H = [int](566 * $scale)
    [MtWin]::Clicks.Clear()
    $script:Scale = 1.0
    $script:BaselineSize = $null
    if ($script:SettingsBaseline) { $script:SettingsBaseline.Dispose() }
    $script:SettingsBaseline = $null
    $script:SavedPictures = 0
}

function New-FakePicture {
    $s = $Pc.S
    if ($Pc.ToolbarAfter -gt 0) { $Pc.ToolbarAfter--; $Pc.HasToolbar = ($Pc.ToolbarAfter -eq 0) }
    $bmp = New-Object System.Drawing.Bitmap ([MtWin]::W), ([MtWin]::H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = 'AntiAlias'
    $g.Clear([System.Drawing.Color]::White)
    $g.ScaleTransform($s, $s)
    $blue = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(150, 210, 245))
    $black = [System.Drawing.Brushes]::Black
    # window icon: pale green, must not be mistaken for the green plus
    $pale = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(170, 205, 130)), 2
    $g.DrawRectangle($pale, 8, 6, 18, 18)
    if ($Pc.Title) {   # a readable title, drawn in the points of the screen like the real one
        $g.ResetTransform(); $g.TextRenderingHint = 'ClearTypeGridFit'
        $f = New-Object System.Drawing.Font $script:TitleFont, ([single][Math]::Round(12 * $s)), ([System.Drawing.FontStyle]::Regular), ([System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString($Pc.Title, $f, $black, ([single](36 * $s)), ([single](6 * $s)), [System.Drawing.StringFormat]::GenericTypographic)
        $f.Dispose(); $g.ScaleTransform($s, $s)
    } else { $g.FillRectangle($black, 40, 11, 230, 2); $g.FillRectangle($black, 40, 17, 230, 2) }
    if ($Pc.HasToolbar) {
        $g.FillRectangle($blue, 0, 32, 262, 42)
        $green = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(60, 140, 0))
        $g.FillRectangle($green, 2, 47.5, 34, 11); $g.FillRectangle($green, 13.5, 36, 11, 34)
        $red = New-Object System.Drawing.Pen ($(if ($Pc.RedGrey) { [System.Drawing.Color]::Gray } else { [System.Drawing.Color]::FromArgb(250, 30, 20) })), 11
        $g.DrawLine($red, 48, 41, 73, 66); $g.DrawLine($red, 73, 41, 48, 66)
        $g.FillPolygon([System.Drawing.Brushes]::White, [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF 84, 54), (New-Object System.Drawing.PointF 120, 36), (New-Object System.Drawing.PointF 113, 69), (New-Object System.Drawing.PointF 99, 62), (New-Object System.Drawing.PointF 96, 69)))
        $line = New-Object System.Drawing.Pen ([System.Drawing.Color]::White), 3
        $g.DrawPolygon($line, [System.Drawing.PointF[]]@(
            (New-Object System.Drawing.PointF 127, 54), (New-Object System.Drawing.PointF 160, 38), (New-Object System.Drawing.PointF 153, 68), (New-Object System.Drawing.PointF 140, 62)))
        $g.FillEllipse($black, 169, 36, 34, 34)
    }
    # list header, its text in the middle of the header height
    $listTop = 31
    $textY = $listTop + $Pc.Header / 2 - 5
    $font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $g.DrawString('名称', $font, $black, 323, ($textY - 3))
    for ($i = 0; $i -lt $Pc.Rows; $i++) {
        $y = $listTop + $Pc.Header + $i * 22
        if ($y -gt 540) { break }
        if ($Pc.Selected) { $g.FillRectangle((New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(205, 232, 255))), 268, $y, 400, 22) }
        $g.DrawString('C:\Users\Administrat...', $font, $black, 323, ($y + 3))
    }
    # a settings button under the mouse is highlighted
    $c = [System.Windows.Forms.Cursor]::Position
    $mx = ($c.X - [MtWin]::X) / $s; $my = ($c.Y - [MtWin]::Y) / $s
    if ($mx -gt 4 -and $mx -lt 260 -and $my -gt 130 -and $my -lt 525) { $g.FillRectangle([System.Drawing.Brushes]::Orange, 10, ([int]($my / 20) * 20), 120, 18) }
    # what may look different after sending
    if ($Pc.WasSent) {
        if ($Pc.AfterSend -eq 'picture') { $g.FillRectangle([System.Drawing.Brushes]::Red, 60, 90, 90, 60); $g.FillRectangle([System.Drawing.Brushes]::Green, 160, 90, 90, 60) }
        if ($Pc.AfterSend -eq 'tip') { $g.FillRectangle([System.Drawing.Brushes]::White, 40, 30, 200, 60) }
    }
    $g.Dispose()
    return $bmp
}

function Find-LayoutWindow { return [IntPtr]1 }
function Get-WindowBounds([IntPtr]$h) { return New-Object System.Drawing.Rectangle ([MtWin]::X), ([MtWin]::Y), ([MtWin]::W), ([MtWin]::H) }
function Get-SystemScale { return $Pc.SystemScale }
function Get-WindowImage([IntPtr]$h, [System.Drawing.Rectangle]$region, [string]$method = 'Screen') {
    $full = New-FakePicture
    if ($region.IsEmpty) { return $full }
    $bmp = New-Object System.Drawing.Bitmap $region.Width, $region.Height
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.DrawImage($full, (New-Object System.Drawing.Rectangle 0, 0, $region.Width, $region.Height), $region, [System.Drawing.GraphicsUnit]::Pixel)
    $g.Dispose(); $full.Dispose()
    return $bmp
}
# Like the real title: shows the count, 成功 after sending, and nothing readable when the list is empty.
function Read-ImageText($bmp, [double]$zoom = 2, [switch]$contrast) {
    if ($Pc.Texts) { $t = $Pc.Texts[[Math]::Min($Pc.TextAt, $Pc.Texts.Count - 1)]; $Pc.TextAt++; return $t }
    if ($Pc.Flash -gt 0) { $Pc.Flash--; return '排版成功' }
    if ($Pc.Rows -eq 0) { return '' }
    return "蒙泰自动排版系统 (总图片数:$($Pc.Rows) 总份数:$($Pc.Rows))"
}
$script:TitleFont = @('Microsoft YaHei UI', 'Microsoft YaHei', 'SimSun', 'Noto Sans CJK SC', 'WenQuanYi Zen Hei' | Where-Object { try { [void](New-Object System.Drawing.FontFamily $_); $true } catch { $false } })[0]
$script:DigitFonts = @($script:DigitFonts + $script:TitleFont | Select-Object -Unique)
${function:Save-CountPictureReal} = ${function:Save-CountPicture}
function Save-CountPicture { $script:SavedPictures++; return 'test' }
function Save-ProblemPicture($bmp) { $script:SavedPictures++; return 'test' }
function Invoke-FileDrop([string[]]$paths, [IntPtr]$target, [System.Drawing.Point]$relPoint, [System.Drawing.Point]$from) {
    $Pc.LastDrop = @($relPoint.X, $relPoint.Y, $from.X, $from.Y)
    $Pc.Rows += $Pc.DropAdds; $Pc.Selected = ($Pc.DropAdds -gt 0); $Pc.Log += "放$($Pc.DropAdds)"
    return $true
}

# What the fake program does with a click, by the position in 100% units.
function Update-FakePc {
    foreach ($c in [MtWin]::Clicks) {
        $x = $c[0] / $Pc.S; $y = $c[1] / $Pc.S
        if ($y -ge 36 -and $y -le 70 -and $x -ge 43 -and $x -le 78) { if ($Pc.Selected) { $Pc.Rows = 0; $Pc.Selected = $false; $Pc.WasSent = $false; $Pc.Deleted++; $Pc.Log += '清空' } else { $Pc.WrongDelete++ } }
        elseif ($y -ge 36 -and $y -le 70 -and $x -ge 85 -and $x -le 119) { $Pc.Sent++; $Pc.WasSent = $true; $Pc.Flash = 4; $Pc.Log += "发送$($Pc.Rows)" }
        elseif ($y -ge (31 + $Pc.Header) -and $y -lt (31 + $Pc.Header + 22 * $Pc.Rows) -and $x -ge 268 -and $x -le 668) { $Pc.RowClicked = $true }
        else { $Pc.Missed += "$([int]$x),$([int]$y)" }
    }
    [MtWin]::Clicks.Clear()
    if ([MtWin]::CtrlACount -gt 0) { if ($Pc.RowClicked) { $Pc.Selected = $true }; [MtWin]::CtrlACount = 0 }
}
function Start-Sleep { param([int]$Milliseconds, [int]$Seconds) Update-FakePc }

Describe '不同缩放的电脑' {
    foreach ($case in @(
        @{ S = 1.0; H = 37 }, @{ S = 1.0; H = 54 }, @{ S = 1.25; H = 37 }, @{ S = 1.25; H = 54 },
        @{ S = 1.5; H = 37 }, @{ S = 1.5; H = 54 }, @{ S = 1.75; H = 54 }, @{ S = 2.0; H = 37 })) {
        $label = "缩放 $([int]($case.S * 100))%，表头高 $($case.H)"
        It "$label：点中发送" {
            New-FakePc $case.S $case.H
            Set-LayoutBaseline; Save-LayoutSettings
            Send-Layout; Update-FakePc
            "$($Pc.Sent) $($Pc.WrongDelete) $($Pc.Missed.Count)" | Should Be '1 0 0'
        }
        It "$label：全选后点红叉，列表清空" {
            New-FakePc $case.S $case.H
            Set-LayoutBaseline
            Clear-LayoutList
            "$($Pc.Rows) $($Pc.Deleted) $($Pc.WrongDelete) $($Pc.Missed.Count)" | Should Be '0 1 0 0'
        }
        It "$label：空列表读成 0，有文件时不读成 0" {
            New-FakePc $case.S $case.H 0
            Set-LayoutBaseline
            (Read-LayoutTitle).Images | Should Be 0
            $Pc.Rows = 3
            Mock Read-ImageText { '' }
            ($null -eq (Read-LayoutTitle).Images) | Should Be $true
        }
        It "$label：只有一个文件也能清空" {
            New-FakePc $case.S $case.H 1
            Set-LayoutBaseline
            Clear-LayoutList
            "$($Pc.Rows) $($Pc.Deleted) $($Pc.WrongDelete)" | Should Be '0 1 0'
        }
        It "$label：拖放的起点和终点都在文件列表里" {
            New-FakePc $case.S $case.H 0
            Set-LayoutBaseline
            Add-FilesToLayout @('a.psd') 'C:\x'
            $d = $Pc.LastDrop
            foreach ($i in 0, 2) {
                ($d[$i] -gt 268 * $case.S -and $d[$i] -lt 704 * $case.S) | Should Be $true
                ($d[$i + 1] -gt 86 * $case.S -and $d[$i + 1] -lt 566 * $case.S) | Should Be $true
            }
        }
    }
}

Describe '认不出按钮时' {
    It '100% 的电脑：退回原来量好的位置' {
        New-FakePc 1.0; $Pc.RedGrey = $true
        Set-LayoutBaseline
        Invoke-LayoutClick 'Send'; Update-FakePc
        $Pc.Sent | Should Be 1
    }
    It '别的缩放：不点，报错并存截图' {
        New-FakePc 1.25; $Pc.HasToolbar = $false
        Set-LayoutBaseline
        $msg = ''; try { Invoke-LayoutClick 'Send' } catch { $msg = $_.Exception.Message }
        ($msg -like '*认不出*' -and $msg -like '*125%*') | Should Be $true
        "$([MtWin]::Clicks.Count) $script:SavedPictures" | Should Be '0 1'
    }
    It '按钮晚一点才画出来：等一下再点' {
        New-FakePc 1.25
        Set-LayoutBaseline
        $Pc.HasToolbar = $false; $Pc.ToolbarAfter = 3
        Invoke-LayoutClick 'Send'; Update-FakePc
        $Pc.Sent | Should Be 1
    }
    It '系统报的缩放和窗口实际大小不一样时，按窗口里看到的按钮来' {
        New-FakePc 1.5 37 5 1.0
        Set-LayoutBaseline
        Send-Layout; Update-FakePc
        "$($Pc.Sent) $($Pc.WrongDelete)" | Should Be '1 0'
    }
    It '列表空、红叉是灰的，也能开始（用系统缩放）' {
        New-FakePc 1.25 54 0; $Pc.RedGrey = $true
        Set-LayoutBaseline
        (Read-LayoutTitle).Images | Should Be 0
    }
}

Describe '核对数量' {
    function T($n) { return "蒙泰自动排版系统 (总图片数:$n 总份数:$n)" }
    It '100 被读成 IOO：换几种读法后算对上' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Texts = @((T 'IOO'))
        (Wait-LayoutCount 100 300).State | Should Be 'match'
    }
    It '第一种读法不行，别的读法读清楚了' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Texts = @((T '1開'), (T '1開'), (T '100'), (T '1開'))
        (Wait-LayoutCount 100 300).State | Should Be 'match'
    }
    It '一直读不清：报读不清，不算对上' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Texts = @((T '1開'))
        $r = Wait-LayoutCount 100 300
        "$($r.State) $($r.Images)" | Should Be 'unclear '
    }
    It '真的少一个文件：报数量不一样' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Texts = @((T '99'))
        $r = Wait-LayoutCount 100 300
        "$($r.State) $($r.Images)" | Should Be 'differs 99'
    }
    It '少一个而且读成字母（IO9 对 110）：也不算对上' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Texts = @((T 'IO9'))
        (Wait-LayoutCount 110 300).State | Should Be 'differs'
    }
}

Describe '数字按样子认' {
    function T($n) { return "蒙泰自动排版系统 (总图片数:$n 总份数:$n)" }
    foreach ($s in 1.0, 1.25, 1.5, 2.0) {
        It "缩放 $([int]($s * 100))%：文字识别把 44、100 读成字母也能对上" {
            foreach ($n in 44, 100) {
                New-FakePc $s 37 5; Set-LayoutBaseline
                $Pc.Title = (T $n); $Pc.Texts = @((T 'AA'))
                $r = Wait-LayoutCount $n 300
                "$($r.State) $($r.Images) $($r.Copies)" | Should Be "match $n $n"
            }
        }
    }
    It '真的少一个：报不一样，存一张图' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Title = (T 43); $Pc.Texts = @((T 'AA'))
        $r = Wait-LayoutCount 44 300
        "$($r.State) $($r.Images) $($r.Picture) $($script:SavedPictures)" | Should Be 'differs 43 test 1'
    }
    It '两种认法说的不一样：不算对上，让人看一眼' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Title = (T 43); $Pc.Texts = @((T '44'))
        $r = Wait-LayoutCount 44 300
        "$($r.State) $($r.Images)" | Should Be 'unclear '
    }
    It '文件一张张进来：等到数对了才算' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        $Pc.Title = (T 43); $Pc.Texts = @((T 'AA')); $script:Looks = 0
        Mock Read-LayoutDigits { $script:Looks++; @{ Images = 40 + $script:Looks; Copies = $null; Seen = $true; Text = '' } }
        "$((Wait-LayoutCount 44 20000).State) $($script:Looks)" | Should Be 'match 4'
    }
    It '停住时存的图：最新的在最上面，存多了不会一直变大' {
        New-FakePc 1.25 37 5; Set-LayoutBaseline; $Pc.Title = (T 44)
        $dir = Join-Path ([System.IO.Path]::GetTempPath()) ('count_' + [Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $dir | Out-Null
        try {
            $high = @(1..16 | ForEach-Object {
                $name = Save-CountPictureReal 44 'unclear' '识别到的字' '认数字' $dir
                $b = New-Object System.Drawing.Bitmap (Join-Path $dir $name); $b.Height; $b.Dispose()
            })
            ($high[1] -gt $high[0]) | Should Be $true
            $high[15] | Should Be $high[14]
            @(Get-ChildItem -LiteralPath $dir).Count | Should Be 1
        } finally { Remove-Item -LiteralPath $dir -Recurse -Force }
    }
}

Describe '整套流程连着跑' {
    # Runs folders through all steps without a person. Returns what the fake program received, in order.
    function Invoke-Run([int[]]$counts) {
        Set-LayoutBaseline; Save-LayoutSettings
        $script:AddMethod = 'Drop'
        foreach ($n in $counts) {
            $Pc.DropAdds = $n
            $f = [PSCustomObject]@{ Name = "GOFO-$n"; Path = "C:\x\$n"; PsdCount = $n; PsdFiles = @() }
            $failed = Invoke-FolderSteps ([PSCustomObject]@{ Tag = $f }) 0
            if ($failed -ge 0) { $Pc.Log += "停在$($script:LastStepName)：$($script:LastError)"; break }
        }
        return ($Pc.Log -join ' ')
    }
    $good = '放61 发送61 清空 放100 发送100 清空 放1 发送1 清空'
    foreach ($s in 1.0, 1.25, 1.5, 1.75, 2.0, 2.25, 2.5, 3.0) {
        foreach ($after in '', 'picture', 'tip') {
            It "缩放 $([int]($s * 100))%，发送后画面$(if ($after) { "多出东西（$after）" } else { '不变' })：三个文件夹从头到尾" {
                New-FakePc $s 54 0; $Pc.AfterSend = $after
                Invoke-Run @(61, 100, 1) | Should Be $good
            }
        }
    }
    It '列表空的时候红叉是灰的' {
        New-FakePc 1.25 54 0; $Pc.RedGrey = $true; Set-LayoutBaseline
        $script:Scale | Should Be 1.25
    }
    It '放在左边第二块屏幕（坐标是负数），两块屏幕缩放不同' {
        New-FakePc 1.5 37 0 1.5; [MtWin]::Screen = @(-2560, -200, 2560, 1400); [MtWin]::X = -2000; [MtWin]::Y = -100
        Invoke-Run @(61, 100, 1) | Should Be $good
    }
    It '1366x768 小屏幕，窗口有一半在屏幕外：先移回来' {
        New-FakePc 1.0 37 0; [MtWin]::Screen = @(0, 0, 1366, 728); [MtWin]::X = 1000; [MtWin]::Y = 400
        Invoke-Run @(61, 100, 1) | Should Be $good
        "$([MtWin]::X + [MtWin]::W) $([MtWin]::Y + [MtWin]::H)" | Should Be '1366 728'
    }
    It '窗口比屏幕还高：起拖点还在屏幕里' {
        New-FakePc 1.5 37 0; [MtWin]::Screen = @(0, 0, 1366, 728); [MtWin]::X = 200; [MtWin]::Y = 0
        Invoke-Run @(61, 100, 1) | Should Be $good
        ($Pc.LastDrop[3] -lt 700) | Should Be $true
    }
    It '中途别的程序抢到前面：等一下拿回来' {
        New-FakePc 1.25 54 0; Set-LayoutBaseline; [MtWin]::StolenFocus = 3
        (Assert-LayoutReady) | Should Be ([IntPtr]1)
    }
    It '按钮被别的窗口盖住：不点' {
        New-FakePc 1.25 54 5; Set-LayoutBaseline; [MtWin]::Covered = $true
        $msg = ''; try { Invoke-LayoutClick 'Send' } catch { $msg = $_.Exception.Message }
        ($msg -like '*挡住*') | Should Be $true
        [MtWin]::Clicks.Count | Should Be 0
    }
    It '鼠标停在设置区上：不会误报设置变了' {
        New-FakePc 1.25 54 3; Set-LayoutBaseline; Save-LayoutSettings
        [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point 350, 400
        Assert-LayoutSettingsUnchanged
        [System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point 350, 500
        { Assert-LayoutSettingsUnchanged } | Should Not Throw
    }
    It '列表已经手动清空：清空这一步直接通过' {
        New-FakePc 1.25 54 0; Set-LayoutBaseline
        Clear-LayoutList
        "$($Pc.Missed.Count) $($Pc.WrongDelete)" | Should Be '0 0'
    }
    It '窗口标题能直接拿到文字时，不靠识别' {
        New-FakePc 1.0 37 5; Set-LayoutBaseline
        [MtWin]::Title = '蒙泰自动排版系统 (总图片数:100 总份数:100)'; $Pc.Texts = @('乱码')
        (Wait-LayoutCount 100 300).State | Should Be 'match'
    }
}

Describe '少文件' {
    It '少放了一个文件：停住，不发送' {
        New-FakePc 1.25 54 0
        Set-LayoutBaseline; Save-LayoutSettings
        $Pc.DropAdds = 99
        $f = [PSCustomObject]@{ Name = 'x'; Path = 'C:\x'; PsdCount = 100; PsdFiles = @() }
        Mock Wait-LayoutCount { Read-LayoutCount $expected }
        Invoke-FolderSteps ([PSCustomObject]@{ Tag = $f }) 0 | Should Be 1
        "$($script:CountUnclear) $($Pc.Sent)" | Should Be 'False 0'
        (Get-StepQuestion 1 $f).Buttons | Should Be 'RetryCancel'
    }
}

Describe 'Get-StepQuestion' {
    $f = [PSCustomObject]@{ PsdCount = 100 }
    It '读不清时可以看一眼确认后继续' {
        $script:CountUnclear = $true
        $q = Get-StepQuestion 1 $f
        "$($q.Yes) $($q.No) $($q.Confirmed)" | Should Be '2 1 True'
        $script:CountUnclear = $false
    }
    It '手动发送过就去清空，不会再发一次' { (Get-StepQuestion 2 $f).Yes | Should Be 4; (Get-StepQuestion 3 $f).Yes | Should Be 4 }
}

Describe 'Get-MiniSpot' {
    function Rect($x, $y, $w, $h) { return New-Object System.Drawing.Rectangle $x, $y, $w, $h }
    $size = New-Object System.Drawing.Size 446, 140
    It '放在不碰排版窗口的角上' {
        foreach ($c in @(@(990, 120, 880, 708), @(0, 0, 880, 708), @(500, 200, 704, 566))) {
            $l = Rect $c[0] $c[1] $c[2] $c[3]
            $p = Get-MiniSpot (Rect 0 0 1920 1020) $l $size 1.0
            (Rect $p.X $p.Y 446 140).IntersectsWith($l) | Should Be $false
        }
    }
    It '排版窗口最大化：只放在用不到的地方' {
        $p = Get-MiniSpot (Rect 0 0 1920 1040) (Rect 0 0 1920 1040) $size 1.0
        $null -eq $p | Should Be $true
    }
}
