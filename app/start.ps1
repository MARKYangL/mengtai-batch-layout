# 启动器：检查 GitHub 新版本（有就更新）→ 整理安装文件夹 → 打开程序。连不上网就直接用现有版本。
# 安装文件夹里只留：蒙泰批量排版.exe、使用说明.txt、隐藏的 app 文件夹。
# -UpdateNow：程序自己要求更新后重开（设置里选了「只手动」也更新）。
param([switch]$UpdateNow)
$ErrorActionPreference = 'Stop'
$app = $PSScriptRoot                         # ...\<安装文件夹>\app
$base = Split-Path -Parent $app              # ...\<安装文件夹>
$repoZip = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'
$exe = Join-Path $base '蒙泰批量排版.exe'
$dataDir = Join-Path $env:APPDATA 'mengtai_batch'   # settings, shared with src\Update.ps1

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
    Get-ChildItem -LiteralPath $from -Recurse -File -Force | ForEach-Object {
        $rel = $_.FullName.Substring($from.Length).TrimStart('\')
        foreach ($s in $skip) { if ($rel -like $s) { return } }
        $dest = Join-Path $to $rel
        $dir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    }
}

# The setting made in the window. Anything but 'manual' means: look when the tool opens.
function Test-WantUpdate([string]$dir, [bool]$now) {
    if ($now) { return $true }
    try { return ([System.IO.File]::ReadAllText((Join-Path $dir 'update_mode.txt')).Trim() -ne 'manual') } catch { return $true }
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
        if ((Get-Content -LiteralPath $newVerFile -Raw).Trim() -eq $localVer) { return }

        $backup = Join-Path $app '_backup'
        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
        Copy-Tree $app $backup @('_backup\*')
        try { Copy-Tree $newApp $app } catch { Copy-Tree $backup $app; throw }   # never leave half of a new version
        $guide = Join-Path $src '使用说明.txt'
        if (Test-Path -LiteralPath $guide) { Copy-Item -LiteralPath $guide -Destination (Join-Path $base '使用说明.txt') -Force }
        $script:Updated = $true
    } finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

# Removes files left in the install folder by the older layout, and hides the app folder.
function Clear-OldLayout {
    foreach ($n in @('src', 'tests', 'probe', '_backup', 'start.ps1', 'version.txt', 'app.ico', 'README.txt', 'run_tests.bat', '.gitignore', 'run_batch_layout.bat')) {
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
    $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
    $sc.TargetPath = $exe; $sc.WorkingDirectory = $base; $sc.IconLocation = "$exe,0"
    $sc.Save()
}

if (Test-WantUpdate $dataDir $UpdateNow) { try { Update-Tool } catch { } }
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
    # Remembered, so the hourly update does not put the same version back by itself.
    try { if (-not (Test-Path -LiteralPath $dataDir)) { New-Item -ItemType Directory -Path $dataDir -Force | Out-Null }; Copy-Item -LiteralPath (Join-Path $app 'version.txt') -Destination (Join-Path $dataDir 'bad_version.txt') -Force } catch { }
    Copy-Tree $backup $app
    Show-Problem ("新版本打不开，已经退回上一个版本，点确定继续用旧版。`n请把这个窗口拍照发给开发者：`n`n" + (Get-Tail $first))
    $code = Start-Main
}
if ($code -ne 0) { Show-Problem ("程序出错退出了。请把这个窗口拍照发给开发者：`n`n" + (Get-Tail $script:MainOutput)) }
exit $code
