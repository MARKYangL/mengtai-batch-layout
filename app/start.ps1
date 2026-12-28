# 启动器：检查 GitHub 新版本（有就更新）→ 整理安装文件夹 → 打开程序。连不上网就直接用现有版本。
# 安装文件夹里只留：蒙泰批量排版.exe、使用说明.txt、隐藏的 app 文件夹。
# 更新全自动，不问也不弹窗；新版打不开就换回旧版，那个版本以后不再自己装。
# -UpdateNow：人点了「马上检查更新」；以前打不开过的版本也再试一次，也不管是不是先给别的电脑试。
# 程序空闲时自己重开来更新，不带这个：网上可能刚好又换了一版，规则照样要看一遍。
param([switch]$UpdateNow)
$ErrorActionPreference = 'Stop'
$app = $PSScriptRoot                         # ...\<安装文件夹>\app
$base = Split-Path -Parent $app              # ...\<安装文件夹>
$repoZip = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'
$exe = Join-Path $base '蒙泰批量排版.exe'
$dataDir = Join-Path $env:APPDATA 'mengtai_batch'   # shared with src\Update.ps1

Add-Type -AssemblyName System.Windows.Forms
Add-Type -Namespace MtStart -Name Console -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
'@
[void][MtStart.Console]::ShowWindow([MtStart.Console]::GetConsoleWindow(), 0)

function Show-Problem([string]$text) { [void][System.Windows.Forms.MessageBox]::Show($text, '蒙泰批量排版', 'OK', 'Warning') }
function Get-Tail([string]$t) { if (-not $t) { return '' }; $t = $t.Trim(); if ($t.Length -gt 900) { $t = $t.Substring($t.Length - 900) }; return $t }

# Copies every file under $from into $to, keeping sub folders (never nests a folder into itself).
function Copy-Tree([string]$from, [string]$to, [string[]]$skip = @()) {
    # version.txt last: when the PC goes off half way, the old number is still there and the next start does it again.
    $all = @(Get-ChildItem -LiteralPath $from -Recurse -File -Force); $last = Join-Path $from 'version.txt'
    @(@($all | Where-Object { $_.FullName -ne $last }) + @($all | Where-Object { $_.FullName -eq $last })) | ForEach-Object {
        $rel = $_.FullName.Substring($from.Length).TrimStart('\')
        foreach ($s in $skip) { if ($rel -like $s) { return } }
        $dest = Join-Path $to $rel
        $dir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    }
}

function Read-Data([string]$name) { try { return [System.IO.File]::ReadAllText((Join-Path $dataDir $name)).Trim() } catch { return '' } }
function Write-Data([string]$name, [string]$text) {
    try { if (-not (Test-Path -LiteralPath $dataDir)) { New-Item -ItemType Directory -Path $dataDir -Force | Out-Null }; [System.IO.File]::WriteAllText((Join-Path $dataDir $name), $text) } catch { }
}

# While the files are being changed, swapping.txt says so. Found at a start: the PC went off half way, the app folder is a
# mix of two versions and _backup is the whole old one. It is put back before anything else, also without a network.
# The file is kept open while changing, so a second start at that moment leaves everything alone.
$swapping = Join-Path $app 'swapping.txt'
function Restore-Interrupted {
    if (-not (Test-Path -LiteralPath $swapping)) { return }
    $hold = [System.IO.File]::Open($swapping, 'Open', 'ReadWrite', 'None')
    try { $backup = Join-Path $app '_backup'; if (Test-Path -LiteralPath (Join-Path $backup 'version.txt')) { Restore-Backup $backup } } finally { $hold.Dispose() }
    Remove-Item -LiteralPath $swapping -Force
}
# The old version exactly as it was: files that only the new one has go away too.
function Restore-Backup([string]$backup) {
    Copy-Tree $backup $app
    foreach ($d in 'src', 'tests') {
        $dir = Join-Path $app $d
        if (-not (Test-Path -LiteralPath $dir) -or -not (Test-Path -LiteralPath (Join-Path $backup $d))) { continue }
        Get-ChildItem -LiteralPath $dir -Recurse -File -Force | Where-Object { -not (Test-Path -LiteralPath (Join-Path $backup $_.FullName.Substring($app.Length).TrimStart('\'))) } | ForEach-Object { try { Remove-Item -LiteralPath $_.FullName -Force } catch { } }
    }
}

$script:Updated = $false
function Update-Tool {
    $verFile = Join-Path $app 'version.txt'
    $localVer = ''; if (Test-Path -LiteralPath $verFile) { $localVer = (Get-Content -LiteralPath $verFile -Raw).Trim() }
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path $env:TEMP ('mengtai_update_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        $zip = Join-Path $tmp 'main.zip'
        $req = [System.Net.WebRequest]::Create($repoZip); $req.Timeout = 8000
        $resp = $req.GetResponse()
        try { $fs = [System.IO.File]::Create($zip); try { $resp.GetResponseStream().CopyTo($fs) } finally { $fs.Dispose() } } finally { $resp.Dispose() }
        Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
        $src = (Get-ChildItem -LiteralPath $tmp -Directory | Select-Object -First 1).FullName
        $newApp = Join-Path $src 'app'
        $newVerFile = Join-Path $newApp 'version.txt'
        if (-not (Test-Path -LiteralPath $newVerFile)) { return }
        $newVer = (Get-Content -LiteralPath $newVerFile -Raw).Trim()
        if ($newVer -eq $localVer) { return }
        if (-not $UpdateNow -and $newVer -eq (Read-Data 'bad_version.txt')) { return }
        # A release that one PC tries first: the others wait a day (same rule as Get-HoldUntil in src\Update.ps1).
        if (-not $UpdateNow -and -not (Test-Path -LiteralPath (Join-Path $dataDir 'first_pc.txt'))) {
            $r = Join-Path $newApp 'rollout.txt'; $at = 0L
            if (Test-Path -LiteralPath $r) {
                $l = @([System.IO.File]::ReadAllLines($r) | ForEach-Object { $_.Trim() } | Where-Object { $_ })
                if ($l.Count -ge 2 -and $l[0] -eq $newVer -and [long]::TryParse($l[1], [ref]$at) -and [DateTime]::UtcNow -lt (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc)).AddSeconds($at).AddHours(24)) { return }
            }
        }

        $backup = Join-Path $app '_backup'
        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
        Copy-Tree $app $backup @('_backup\*', 'swapping.txt')
        $hold = [System.IO.File]::Open($swapping, 'CreateNew', 'Write', 'None')   # only after _backup is whole
        try { try { Copy-Tree $newApp $app } catch { Restore-Backup $backup; throw } } finally { $hold.Dispose() }   # never leave half of a new version
        Remove-Item -LiteralPath $swapping -Force
        $guide = Join-Path $src '使用说明.txt'
        if (Test-Path -LiteralPath $guide) { Copy-Item -LiteralPath $guide -Destination (Join-Path $base '使用说明.txt') -Force }
        $script:Updated = $true
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# Removes files left in the install folder by the older layout, and hides the app folder.
function Clear-OldLayout {
    foreach ($n in @('src', 'tests', 'probe', '_backup', 'start.ps1', 'version.txt', 'app.ico', 'README.txt', 'run_tests.bat', '.gitignore', 'run_batch_layout.bat', '安装蒙泰批量排版.bat')) {
        $p = Join-Path $base $n
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $d = Get-Item -LiteralPath $app -Force
    if (-not ($d.Attributes -band [IO.FileAttributes]::Hidden)) { $d.Attributes = $d.Attributes -bor [IO.FileAttributes]::Hidden }
}

# Builds 蒙泰批量排版.exe in the install folder (C# compiler that comes with Windows) and a desktop shortcut.
function Install-Launcher {
    $marker = Join-Path $app 'launcher-2.txt'   # bump the name when the launcher code changes
    if ((Test-Path -LiteralPath $exe) -and (Test-Path -LiteralPath $marker)) { return }
    if (Test-Path -LiteralPath $exe) { Start-Sleep -Milliseconds 800; Remove-Item -LiteralPath $exe -Force }
    $code = @'
using System;
using System.Diagnostics;
using System.IO;
static class MengtaiLauncher {
    static void Main() {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        var psi = new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(dir, "app", "start.ps1") + "\"");
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WorkingDirectory = dir;
        Process.Start(psi);
    }
}
'@
    $cp = New-Object System.CodeDom.Compiler.CompilerParameters
    $cp.GenerateExecutable = $true
    $cp.OutputAssembly = $exe
    $cp.CompilerOptions = ('/target:winexe /win32icon:"{0}"' -f (Join-Path $app 'app.ico'))
    [void]$cp.ReferencedAssemblies.Add('System.dll')
    Add-Type -TypeDefinition $code -CompilerParameters $cp
    Set-Content -LiteralPath $marker -Value 'ok'

    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) '蒙泰批量排版.lnk'
    try {
        $shell = New-Object -ComObject WScript.Shell
        $sc = $shell.CreateShortcut($lnk)
        $sc.TargetPath = $exe; $sc.WorkingDirectory = $base; $sc.IconLocation = "$exe,0"
        $sc.Save()
        if ($shell.CreateShortcut($lnk).TargetPath -ne $exe) { throw 'wrong target' }
    } catch {   # a Windows that is not set to Chinese: WScript.Shell cannot write these names
        . (Join-Path $app 'src\Taskbar.ps1')
        [MtTaskbar]::NewShortcut($lnk, $exe, $base, $script:AppId)
    }
}

try { Restore-Interrupted; Update-Tool } catch { }
try { Install-Launcher } catch { Show-Problem "生成桌面启动图标失败：$($_.Exception.Message)" }
try { Clear-OldLayout } catch { }

function Start-Main {
    $ErrorActionPreference = 'Continue'   # stderr from the child must not stop this script
    $script:MainOutput = & powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File (Join-Path $app 'src\Main.ps1') 2>&1 | Out-String
    return $LASTEXITCODE
}
$sw = [Diagnostics.Stopwatch]::StartNew()
$code = Start-Main

# A new version that fails within 20 seconds of starting is rolled back to the previous one.
$backup = Join-Path $app '_backup'
if ($script:Updated -and $code -ne 0 -and $sw.Elapsed.TotalSeconds -lt 20 -and (Test-Path -LiteralPath $backup)) {
    $first = $script:MainOutput
    # Remembered, so the same version is not put back by itself. The window says it in one line (Show-RolledBack in Main.ps1).
    Write-Data 'bad_version.txt' ([System.IO.File]::ReadAllText((Join-Path $app 'version.txt')).Trim())
    Write-Data 'rolled_back.txt' ("$(Get-Date -Format 'yyyy-MM-dd HH:mm') $(Read-Data 'bad_version.txt')`r`n" + (Get-Tail $first))
    Restore-Backup $backup
    $code = Start-Main
}
if ($code -ne 0) { Show-Problem ("程序出错退出了。请把这个窗口拍照发给开发者：`n`n" + (Get-Tail $script:MainOutput)) }
exit $code
