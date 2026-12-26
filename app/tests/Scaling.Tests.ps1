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
    public static List<int[]> Clicks = new List<int[]>();
    public static int CtrlACount;
    public static int[] LastDrop;
    public static short GetAsyncKeyState(int vk) { return 0; }
    public static bool IsIconic(IntPtr h) { return false; }
    public static IntPtr GetForegroundWindow() { return new IntPtr(1); }
    public static void Activate(IntPtr h) { }
    public static IntPtr RootAt(int x, int y) { return (x >= X && y >= Y && x < X + W && y < Y + H) ? new IntPtr(1) : IntPtr.Zero; }
    public static void ClickAt(int x, int y) { Clicks.Add(new int[] { x - X, y - Y }); }
    public static void CtrlA() { CtrlACount++; }
}
"@
}
. (Join-Path $PSScriptRoot '..\src\TitleParse.ps1')
. (Join-Path $PSScriptRoot '..\src\ImageCheck.ps1')
$locate = Join-Path $PSScriptRoot '..\src\Locate.ps1'
if (Test-Path -LiteralPath $locate) { . $locate }
. (Join-Path $PSScriptRoot '..\src\Driver.ps1')

# Scale: display scaling. Header: height of the list header at 100% (its text can wrap to more lines).
function New-FakePc([double]$scale, [int]$header = 37, [int]$rows = 5, [double]$systemScale = 0) {
    $script:Pc = @{ S = $scale; Header = $header; Rows = $rows; Selected = $false; Sent = 0; Deleted = 0; WrongDelete = 0; Missed = @()
        HasToolbar = $true; ToolbarAfter = 0; RedGrey = $false; SystemScale = $(if ($systemScale) { $systemScale } else { $scale }) }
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
    $g.FillRectangle($black, 40, 11, 230, 2); $g.FillRectangle($black, 40, 17, 230, 2)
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
function Read-ImageText($bmp) {
    if ($Pc.Sent -gt 0) { return '排版成功' }
    if ($Pc.Rows -eq 0) { return '' }
    return "蒙泰自动排版系统 (总图片数:$($Pc.Rows) 总份数:$($Pc.Rows))"
}
function Save-ProblemPicture($bmp) { $script:SavedPictures++; return 'test' }
function Invoke-FileDrop([string[]]$paths, [IntPtr]$target, [System.Drawing.Point]$relPoint, [System.Drawing.Point]$from) {
    [MtWin]::LastDrop = @($relPoint.X, $relPoint.Y, $from.X, $from.Y)
    return $true
}

# What the fake program does with a click, by the position in 100% units.
function Update-FakePc {
    foreach ($c in [MtWin]::Clicks) {
        $x = $c[0] / $Pc.S; $y = $c[1] / $Pc.S
        if ($y -ge 36 -and $y -le 70 -and $x -ge 43 -and $x -le 78) { if ($Pc.Selected) { $Pc.Rows = 0; $Pc.Selected = $false; $Pc.Sent = 0; $Pc.Deleted++ } else { $Pc.WrongDelete++ } }
        elseif ($y -ge 36 -and $y -le 70 -and $x -ge 85 -and $x -le 119) { $Pc.Sent++ }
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
            $d = [MtWin]::LastDrop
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
