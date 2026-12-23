# 测试程序 2：记录蒙泰主窗口的菜单，以及"存文件"、"打印"等弹窗里的按钮和输入框。只读，不点任何东西。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\Win32.ps1')

Add-Type -TypeDefinition @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public static class MtMenu {
    [DllImport("user32.dll")] public static extern IntPtr GetMenu(IntPtr h);
    [DllImport("user32.dll")] public static extern int GetMenuItemCount(IntPtr m);
    [DllImport("user32.dll")] public static extern uint GetMenuItemID(IntPtr m, int pos);
    [DllImport("user32.dll")] public static extern IntPtr GetSubMenu(IntPtr m, int pos);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetMenuString(IntPtr m, uint item, StringBuilder s, int max, uint flags);
    [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
    public static string Text(IntPtr m, int pos) { var sb = new StringBuilder(256); GetMenuString(m, (uint)pos, sb, 256, 0x400); return sb.ToString(); }
}
"@

$stamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$outDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "mengtai_probe2_$stamp"
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$reportPath = Join-Path $outDir 'report.txt'
$utf8 = New-Object System.Text.UTF8Encoding $true
[System.IO.File]::WriteAllText($reportPath, "Mengtai probe2 $stamp`r`n", $utf8)
function Write-Report($s) { [System.IO.File]::AppendAllText($reportPath, "$s`r`n", $utf8); Write-Host $s }

function Write-Menu([IntPtr]$m, [int]$depth) {
    $n = [MtMenu]::GetMenuItemCount($m)
    for ($i = 0; $i -lt $n; $i++) {
        $id = [MtMenu]::GetMenuItemID($m, $i)
        Write-Report ("{0}[{1}] id={2} '{3}'" -f ('  ' * $depth), $i, [int64]$id, [MtMenu]::Text($m, $i))
        $sub = [MtMenu]::GetSubMenu($m, $i)
        if ($sub -ne [IntPtr]::Zero -and $depth -lt 3) { Write-Menu $sub ($depth + 1) }
    }
}

function Write-Window([IntPtr]$h, [string]$tag) {
    $b = Get-WindowBounds $h
    Write-Report ("{0} 0x{1:X} class={2} title='{3}' [{4},{5} {6}x{7}]" -f $tag, [int64]$h, [MtWin]::ClassOf($h), [MtWin]::TextOf($h), $b.X, $b.Y, $b.Width, $b.Height)
    foreach ($c in [MtWin]::Children($h)) {
        if (-not [MtWin]::IsWindowVisible($c)) { continue }
        $cb = Get-WindowBounds $c
        Write-Report ("    child 0x{0:X} {1} id={2} [{3},{4} {5}x{6}] '{7}'" -f [int64]$c, [MtWin]::ClassOf($c), [MtMenu]::GetDlgCtrlID($c), ($cb.X - $b.X), ($cb.Y - $b.Y), $cb.Width, $cb.Height, ([MtWin]::TextOf($c) -replace "`r|`n", ' '))
    }
}

# Main DTP window
$kw = [string]([char]0x8499) + [char]0x6CF0
$main = [IntPtr]::Zero
foreach ($h in [MtWin]::TopWindows()) {
    if ([MtWin]::IsWindowVisible($h) -and [MtWin]::ClassOf($h) -eq 'OGL_V30_Window' -and [MtWin]::TextOf($h) -like "*$kw*") { $main = $h }
}
if ($main -eq [IntPtr]::Zero) { [void][System.Windows.Forms.MessageBox]::Show('没找到蒙泰主窗口（蒙泰彩色电子出版系统），请先打开。'); exit }
$procId = [MtWin]::PidOf($main)
Write-Report "Main window:"
Write-Window $main 'MAIN'
$img = Get-WindowImage $main ([System.Drawing.Rectangle]::Empty) 'Print'; $img.Save((Join-Path $outDir 'main.png')); $img.Dispose()
$menu = [MtMenu]::GetMenu($main)
Write-Report ("Menu handle: 0x{0:X}" -f [int64]$menu)
if ($menu -ne [IntPtr]::Zero) { Write-Menu $menu 0 }

[void][System.Windows.Forms.MessageBox]::Show("点确定后，接下来 3 分钟里请在蒙泰主窗口依次打开（看到弹窗就行，然后点取消）：`n1. 存文件`n2. 打印 → 打印机设定（取消）→ 打印到文件（取消）→ 取消`n`n程序只记录弹窗，不会点任何东西。", '蒙泰测试程序 2')

$known = @{}
foreach ($h in [MtWin]::TopWindows()) { $known[[int64]$h] = $true }
$n = 0
$end = (Get-Date).AddMinutes(3)
while ((Get-Date) -lt $end) {
    foreach ($h in [MtWin]::TopWindows()) {
        $k = [int64]$h
        if ($known.ContainsKey($k)) { continue }
        if (-not [MtWin]::IsWindowVisible($h) -or [MtWin]::PidOf($h) -ne $procId) { continue }
        $known[$k] = $true
        Start-Sleep -Milliseconds 500
        $n++
        Write-Report ""
        Write-Window $h ("[{0}] NEW {1}" -f (Get-Date -Format 'HH:mm:ss'), $n)
        try { $img = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Print'; $img.Save((Join-Path $outDir ("dialog_{0:D2}.png" -f $n))); $img.Dispose() } catch {}
    }
    Start-Sleep -Milliseconds 300
}
Write-Report 'Done.'
[void][System.Windows.Forms.MessageBox]::Show("记录完成。请把桌面上的 mengtai_probe2_$stamp 文件夹压缩发给我。", '蒙泰测试程序 2')
Start-Process explorer.exe $outDir
