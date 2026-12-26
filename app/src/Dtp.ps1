# Saves the layout document and makes the print file in the Mengtai main window, without the mouse.
# Needs Win32.ps1 and DtpNames.ps1 first. Menu ids and dialog controls recorded on the work PC on 2026-12-21.

$script:DtpMenu = @{ SaveAs = 104; Print = 140; CloseDoc = 105 }

function Find-DtpMain {
    $kw = '蒙泰彩色电子出版系统'
    foreach ($h in [MtWin]::TopWindows()) {
        if ([MtWin]::IsWindowVisible($h) -and [MtWin]::ClassOf($h) -eq 'OGL_V30_Window' -and [MtWin]::TextOf($h) -like "*$kw*") { return $h }
    }
    throw '找不到蒙泰主窗口（蒙泰彩色电子出版系统）。'
}

function Get-DtpDocName { return Get-DocTitle ([MtWin]::TextOf((Find-DtpMain))) }

# Waits for a visible dialog of the Mengtai main program; $match is a scriptblock given the window handle.
function Wait-DtpDialog([scriptblock]$match, [string]$what, [int]$timeoutMs = 30000) {
    $procId = [MtWin]::PidOf((Find-DtpMain))
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $timeoutMs) {
        foreach ($h in [MtWin]::TopWindows()) {
            if ([MtWin]::IsWindowVisible($h) -and [MtWin]::ClassOf($h) -eq '#32770' -and [MtWin]::PidOf($h) -eq $procId -and (& $match $h)) {
                Start-Sleep -Milliseconds 300
                return $h
            }
        }
        Start-Sleep -Milliseconds 150
    }
    throw "等了 $([int]($timeoutMs / 1000)) 秒，没有出现【$what】窗口。"
}

function Wait-DialogGone([IntPtr]$h, [string]$what, [int]$timeoutMs = 10000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ([MtWin]::IsWindow($h) -and [MtWin]::IsWindowVisible($h)) {
        if ($sw.ElapsedMilliseconds -gt $timeoutMs) { throw "【$what】窗口 $([int]($timeoutMs / 1000)) 秒内没有关闭。" }
        Start-Sleep -Milliseconds 150
    }
}

function Invoke-DialogButton([IntPtr]$dlg, [string]$text) {
    $b = [MtWin]::FindButton($dlg, $text)
    if ($b -eq [IntPtr]::Zero) { throw "窗口里找不到【$text】按钮。" }
    [void][MtWin]::PostButton($b)
}

function Set-FileNameBox([IntPtr]$dlg, [string]$path) {
    $edit = [MtWin]::GetDlgItem($dlg, 1152)
    if ($edit -eq [IntPtr]::Zero) {   # newer style of the Windows save dialog: the box sits inside a combo box
        $combo = [MtWin]::GetDlgItem($dlg, 1148)
        if ($combo -ne [IntPtr]::Zero) { $edit = [MtWin]::FindChildByClass($combo, 'Edit') }
    }
    if ($edit -eq [IntPtr]::Zero) { $edit = [MtWin]::FindChildByClass($dlg, 'Edit') }
    if ($edit -eq [IntPtr]::Zero) { throw '保存窗口里找不到文件名输入栏。' }
    for ($i = 1; $i -le 3; $i++) {
        [void][MtWin]::SetText($edit, $path)
        if ([MtWin]::TextOf($edit) -eq $path) { break }
        Start-Sleep -Milliseconds 300
    }
}

# Text of a box once the program answers again; a busy program answers nothing at first.
function Read-BoxWhenReady([IntPtr]$box, [int]$timeoutMs = 60000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    do {
        $text = [MtWin]::TextOf($box)
        if ($text) { return $text }
        Start-Sleep -Milliseconds 300
    } while ($sw.ElapsedMilliseconds -lt $timeoutMs)
    return ''
}

# 文件 → 存入指定文件 → full path → 保存. Refuses to overwrite.
function Save-DtpDocument([string]$tpfPath) {
    if (Test-Path -LiteralPath $tpfPath) { throw "已经有同名的排版文件：$tpfPath" }
    [void][MtWin]::PostCommand((Find-DtpMain), $script:DtpMenu.SaveAs)
    $dlg = Wait-DtpDialog { param($h) [MtWin]::TextOf($h) -eq '存入指定文件' } '存入指定文件'
    Set-FileNameBox $dlg $tpfPath
    Invoke-DialogButton $dlg '保存'
    Wait-DialogGone $dlg '存入指定文件' 30000
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not (Test-Path -LiteralPath $tpfPath)) {
        if ($sw.ElapsedMilliseconds -gt 60000) { throw "保存后没有找到排版文件：$tpfPath" }
        Start-Sleep -Milliseconds 300
    }
}

# 打印 → 打印机设定 → 自动设置纸张 until the paper size stops changing → 确认 → 打印到文件 → full path → 保存.
# Returns as soon as the file name is accepted; Mengtai keeps writing the .prn in the background.
function Export-DtpPrintFile([string]$prnPath) {
    if (Test-Path -LiteralPath $prnPath) { throw "已经有同名的打印文件：$prnPath" }
    [void][MtWin]::PostCommand((Find-DtpMain), $script:DtpMenu.Print)
    $print = Wait-DtpDialog { param($h) [MtWin]::TextOf($h) -eq '打印' } '打印'

    Invoke-DialogButton $print '打印机设定'
    $setup = Wait-DtpDialog { param($h) [MtWin]::FindButton($h, '自动设置纸张') -ne [IntPtr]::Zero } '打印机设定'
    $sizeBox = [MtWin]::GetDlgItem($setup, 401)
    $last = Read-BoxWhenReady $sizeBox
    $same = 0
    for ($i = 1; $i -le 6 -and $same -lt 2; $i++) {
        Invoke-DialogButton $setup '自动设置纸张'
        Start-Sleep -Milliseconds 900
        $now = Read-BoxWhenReady $sizeBox
        if ($now -eq $last) { $same++ } else { $same = 0; $last = $now }
    }
    $script:LastPaperSize = $last
    Invoke-DialogButton $setup '确认'
    Wait-DialogGone $setup '打印机设定'

    Invoke-DialogButton $print '打印到文件'
    $file = Wait-DtpDialog { param($h) [MtWin]::TextOf($h) -eq '指定打印文件名' } '指定打印文件名'
    Set-FileNameBox $file $prnPath
    Invoke-DialogButton $file '保存'
    Wait-DialogGone $file '指定打印文件名' 30000

    # Mengtai now writes the print file by itself; that can take many minutes and needs no waiting from us.
}

# The small X of the document (文件 → 关闭文件). If it asks to save, answers 是 (it was just saved under our name).
function Close-DtpDocument {
    [void][MtWin]::PostCommand((Find-DtpMain), $script:DtpMenu.CloseDoc)
    try {
        $ask = Wait-DtpDialog { param($h) [MtWin]::FindStaticContaining($h, '已修改过') -ne [IntPtr]::Zero } '是否存文件' 2500
        Invoke-DialogButton $ask '是'
        Wait-DialogGone $ask '是否存文件'
    } catch { }
}
