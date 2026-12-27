@echo off
setlocal
set "MT_BAT=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -Command "$t = [IO.File]::ReadAllText($env:MT_BAT, [Text.Encoding]::UTF8); $f = Join-Path $env:TEMP ('mengtai_setup_' + [guid]::NewGuid().ToString('N') + '.ps1'); [IO.File]::WriteAllText($f, $t.Substring($t.IndexOf('# ==== ' + 'setup ====')), (New-Object Text.UTF8Encoding($true))); & $f"
exit /b
# ==== setup ====
# 一个文件装好蒙泰批量排版：下载最新版，放到「用户文件夹\蒙泰批量排版」，生成桌面图标，打开。不需要管理员权限。
# 上面几行把下面这一段存成临时脚本再运行。电脑上已经有的就更新原来那一份再打开，不会多出第二份；正开着就什么都不动。
$ErrorActionPreference = 'Stop'
$url = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'
$name = '蒙泰批量排版'
$work = Join-Path ([IO.Path]::GetTempPath()) ('mengtai_setup_' + [guid]::NewGuid().ToString('N'))
Add-Type -AssemblyName System.Windows.Forms, System.Drawing, System.IO.Compression.FileSystem

$win = New-Object System.Windows.Forms.Form
$win.Text = "安装$name"; $win.FormBorderStyle = 'FixedDialog'; $win.MaximizeBox = $false; $win.MinimizeBox = $false
$win.StartPosition = 'CenterScreen'; $win.TopMost = $true; $win.BackColor = [System.Drawing.Color]::White
$win.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 11); $win.AutoScaleMode = 'Font'
$win.ClientSize = New-Object System.Drawing.Size(460, 110)
$label = New-Object System.Windows.Forms.Label
$label.Dock = 'Fill'; $label.TextAlign = 'MiddleCenter'; $label.Padding = New-Object System.Windows.Forms.Padding(16)
$win.Controls.Add($label)
function Say([string]$text) { $label.Text = $text; [System.Windows.Forms.Application]::DoEvents() }
function Wait-Until([int]$seconds, [scriptblock]$done) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not (& $done)) {
        if ($sw.Elapsed.TotalSeconds -ge $seconds) { return $false }
        [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100
    }
    return $true
}

function Test-Tool([string]$dir) {
    if (-not $dir) { return $false }
    foreach ($f in 'app\start.ps1', 'app\version.txt', 'app\src\Main.ps1') { if (-not (Test-Path -LiteralPath (Join-Path $dir $f))) { return $false } }
    return $true
}
function Read-Place { try { return [IO.File]::ReadAllText((Join-Path $env:APPDATA 'mengtai_batch\install_dir.txt')).Trim() } catch { return '' } }
# 这台电脑上已经有的：工具自己记下的位置、桌面和任务栏上的图标、上次用这个文件装的位置
function Find-Tool([string]$usual) {
    $dirs = @()
    $dirs += Read-Place
    $shell = New-Object -ComObject WScript.Shell
    foreach ($d in [Environment]::GetFolderPath('Desktop'), [Environment]::GetFolderPath('Programs'), (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar')) {
        foreach ($l in @(Get-ChildItem -LiteralPath $d -Filter '*.lnk' -File -ErrorAction SilentlyContinue)) {
            try { $t = $shell.CreateShortcut($l.FullName).TargetPath; if ($t -like "*\$name.exe") { $dirs += Split-Path -Parent $t } } catch { }
        }
    }
    foreach ($d in $dirs + $usual) { if (Test-Tool $d) { return $d } }
    return ''
}
# 工具的窗口：按标题和种类找，同名的文件夹窗口、出错的提示不算
Add-Type -Namespace MtSetup -Name Win -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string cls, string title);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
'@
function Test-Open {
    $h = [IntPtr]::Zero
    while (($h = [MtSetup.Win]::FindWindowEx([IntPtr]::Zero, $h, [NullString]::Value, $name)) -ne [IntPtr]::Zero) {
        $c = New-Object Text.StringBuilder 200; $null = [MtSetup.Win]::GetClassName($h, $c, 200)
        if ([MtSetup.Win]::IsWindowVisible($h) -and "$c" -like 'WindowsForms*') { return $true }
    }
    return $false
}

try {
    $win.Show(); $win.BringToFront(); $win.Activate()
    Say '正在看这台电脑上装过没有…'
    $usual = Join-Path ([Environment]::GetFolderPath('UserProfile')) $name
    $base = Find-Tool $usual
    $new = -not $base
    if (Test-Open) {
        Say "已经装好了，$name 正开着，在任务栏上点它就行。"
        $null = Wait-Until 6 { $win.IsDisposed }
        return
    }
    if ($new) {
        Say '正在下载最新版…'
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        $get = (New-Object Net.WebClient).DownloadDataTaskAsync($url)
        if (-not (Wait-Until 120 { $get.IsCompleted }) -or $get.IsFaulted -or $get.IsCanceled) { throw '连不上 GitHub，没下载成。看看网络，过一会儿再双击一次' }
        Say '正在安装…'
        $null = New-Item -ItemType Directory -Force -Path $work
        [IO.File]::WriteAllBytes((Join-Path $work 'main.zip'), $get.Result)
        try { [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $work 'main.zip'), (Join-Path $work 'new'), [Text.Encoding]::UTF8) } catch { throw '下载的文件不完整，再双击一次' }
        $src = @(Get-ChildItem -LiteralPath (Join-Path $work 'new') -Directory)[0].FullName
        if (-not (Test-Tool $src)) { throw '下载的文件不完整，再双击一次' }
        # 那个位置已经有别的东西就换个名字
        $base = $usual
        for ($i = 2; (Test-Path -LiteralPath $base) -and @(Get-ChildItem -LiteralPath $base -Force).Count; $i++) { $base = "$usual$i" }
        # 先在旁边放齐，再一次改成正式的名字：断电也不会留下半份
        $half = "$usual.installing"
        if (Test-Path -LiteralPath $half) { Remove-Item -LiteralPath $half -Recurse -Force }
        $null = New-Item -ItemType Directory -Force -Path $half
        Copy-Item -LiteralPath (Join-Path $src 'app') -Destination $half -Recurse -Force
        $guide = Join-Path $src '使用说明.txt'
        if (Test-Path -LiteralPath $guide) { Copy-Item -LiteralPath $guide -Destination $half -Force }
        if (Test-Path -LiteralPath $base) { Remove-Item -LiteralPath $base -Force }
        [IO.Directory]::Move($half, $base)
    }
    Say $(if ($new) { '正在生成桌面图标，马上就打开…' } else { '这台电脑已经装过，正在换成最新版并打开…' })
    Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "{0}" -UpdateNow' -f (Join-Path $base 'app\start.ps1'))
    $win.TopMost = $false   # 出错的提示不能被挡住
    # 工具打开时会记下自己的位置；光有窗口可能是出错的提示
    $open = Wait-Until 60 { (Test-Open) -and (Read-Place) -eq $base }
    $exe = Join-Path $base "$name.exe"; $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) "$name.lnk"
    if ((Test-Path -LiteralPath $exe) -and -not (Test-Path -LiteralPath $lnk)) {
        try { . (Join-Path $base 'app\src\Taskbar.ps1'); [MtTaskbar]::NewShortcut($lnk, $exe, $base, $script:AppId) } catch { }
    }
    $how = $(if (Test-Path -LiteralPath $lnk) { "以后点桌面上的「$name」打开。" } else { "以后到这里打开：$base" })
    Say $(if ($open) { "装好了。$how" } else { "文件都放好了，但还没看到它打开。$how" })
    $null = Wait-Until $(if ($open) { 4 } else { 15 }) { $win.IsDisposed }
} catch {
    $win.Hide()
    [void][System.Windows.Forms.MessageBox]::Show("没有装好：$($_.Exception.Message)。", "安装$name", 'OK', 'Warning')
} finally {
    $win.Dispose()
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
}
