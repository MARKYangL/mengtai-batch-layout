# 测试程序：验证 文字识别 和 程序拖放 在这台电脑上能不能用。不删除、不修改任何文件。
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'src\Win32.ps1')
. (Join-Path $root 'src\Ocr.ps1')
. (Join-Path $root 'src\DragDrop.ps1')

$stamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$outDir = Join-Path ([Environment]::GetFolderPath('Desktop')) "mengtai_probe_$stamp"
New-Item -ItemType Directory -Path $outDir -Force | Out-Null
$reportPath = Join-Path $outDir 'report.txt'
$utf8 = New-Object System.Text.UTF8Encoding $true
[System.IO.File]::WriteAllText($reportPath, "Mengtai probe $stamp`r`n", $utf8)
function Write-Report($s) { [System.IO.File]::AppendAllText($reportPath, "$s`r`n", $utf8); Write-Host $s }
function Show-Message($text) { [void][System.Windows.Forms.MessageBox]::Show($text, '蒙泰测试程序') }

$titleRegion = New-Object System.Drawing.Rectangle 34, 0, 530, 30
$dropPoint   = New-Object System.Drawing.Point 414, 200

Write-Report "STA: $([System.Threading.Thread]::CurrentThread.GetApartmentState())"

$h = Find-LayoutWindow
if ($h -eq [IntPtr]::Zero) { Show-Message '没找到"蒙泰自动排版系统"窗口，请先打开它再运行。'; exit }
$b = Get-WindowBounds $h
Write-Report "Layout window 0x$('{0:X}' -f [int64]$h) bounds: $($b.X),$($b.Y) $($b.Width)x$($b.Height)"

# 1. OCR languages
try { Write-Report ("OCR languages: " + ((Test-OcrLanguage) -join ', ')) } catch { Write-Report "OCR languages FAILED: $_" }

# 2. Pictures and title recognition speed
Show-Message "第 1 步：请先把排版列表清空。`n点确定后，程序会把排版窗口放到最前面，测一下文字识别（约 10 秒）。期间不要动鼠标。"
try {
    [MtWin]::Activate($h); Start-Sleep -Milliseconds 600
    $full = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Screen'; $full.Save((Join-Path $outDir 'window_screen.png')); $full.Dispose()
    $full = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Print';  $full.Save((Join-Path $outDir 'window_print.png'));  $full.Dispose()
    $t = Get-WindowImage $h $titleRegion 'Screen'; $t.Save((Join-Path $outDir 'title.png'))
    $times = @()
    for ($i = 1; $i -le 20; $i++) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $img = Get-WindowImage $h $titleRegion 'Screen'
        $text = Read-ImageText $img
        $img.Dispose()
        $sw.Stop(); $times += $sw.ElapsedMilliseconds
        Write-Report ("OCR #{0}: {1} ms  '{2}'" -f $i, $sw.ElapsedMilliseconds, $text)
    }
    Write-Report ("OCR average: {0:N0} ms" -f (($times | Measure-Object -Average).Average))
} catch { Write-Report "OCR test FAILED: $_" }

# 3. Drag-and-drop
Show-Message "第 2 步：接下来选一个 GOFO 文件夹（文件少一点的最好）。`n程序会把里面的 PSD 拖进排版列表。拖的时候不要动鼠标。"
try {
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = '选一个 GOFO 文件夹'
    if ($dlg.ShowDialog() -eq 'OK') {
        $psd = @(Get-ChildItem -LiteralPath $dlg.SelectedPath -File | Where-Object { $_.Extension -ieq '.psd' } | ForEach-Object { $_.FullName })
        Write-Report "Folder: $($dlg.SelectedPath)  PSD count: $($psd.Count)"
        [MtWin]::Activate($h); Start-Sleep -Milliseconds 500
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $ok = Invoke-FileDrop $psd $h $dropPoint
        $sw.Stop()
        Write-Report "Drop accepted: $ok  ($($sw.ElapsedMilliseconds) ms)"
        Start-Sleep -Seconds 2
        [MtWin]::Activate($h); Start-Sleep -Milliseconds 400
        $img = Get-WindowImage $h ([System.Drawing.Rectangle]::Empty) 'Screen'; $img.Save((Join-Path $outDir 'after_drop.png')); $img.Dispose()
        $img = Get-WindowImage $h $titleRegion 'Screen'
        Write-Report "Title after drop: '$(Read-ImageText $img)'"
        $img.Dispose()
    } else { Write-Report 'Drop test skipped (no folder chosen).' }
} catch { Write-Report "Drop test FAILED: $_" }

# 4. Success flash
Show-Message "第 3 步：点确定后，请马上点第三个纸飞机（发送到蒙泰）。`n程序会盯着标题栏 15 秒，记录闪出来的字。"
try {
    [MtWin]::Activate($h)
    $last = $null; $n = 0
    $end = (Get-Date).AddSeconds(15)
    while ((Get-Date) -lt $end) {
        $img = Get-WindowImage $h $titleRegion 'Screen'
        $text = Read-ImageText $img
        if ($text -ne $last) {
            $n++
            $img.Save((Join-Path $outDir ("flash_{0:D2}.png" -f $n)))
            Write-Report ("[{0}] title: '{1}'" -f (Get-Date -Format 'HH:mm:ss.fff'), $text)
            $last = $text
        }
        $img.Dispose()
        Start-Sleep -Milliseconds 100
    }
} catch { Write-Report "Flash test FAILED: $_" }

Write-Report 'Done.'
Show-Message "测试完成。请把桌面上的 mengtai_probe_$stamp 文件夹压缩后发给我。`n排版列表请手动清空。"
Start-Process explorer.exe $outDir
