# Drag files into a window like a person would. Needs Win32.ps1 first and an STA thread.

# $relPoint is relative to the window's visible top-left. Returns $true when the window accepted the drop.
function Invoke-FileDrop([string[]]$paths, [IntPtr]$target, [System.Drawing.Point]$relPoint) {
    if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
        throw '拖放需要 STA 模式，请用 .bat 启动程序。'
    }
    $b = Get-WindowBounds $target
    $x = $b.X + $relPoint.X; $y = $b.Y + $relPoint.Y
    if ([MtWin]::RootAt($x, $y) -ne $target) { throw '拖放的位置被别的窗口挡住了（或不在屏幕上），没有拖。' }
    $r = [MtWin]::DropFiles($paths, $target, $x, $y)
    if ($r -eq 'NoSpot') { throw '拖放起点没能放到列表右下角（可能被挡住），没有拖。' }
    if ($r -eq 'Blocked') { throw '拖到一半，目标位置被别的窗口挡住了，已取消这次拖放。' }
    return ($r -ne 'None')
}
