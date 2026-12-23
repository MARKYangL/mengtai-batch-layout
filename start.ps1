# 启动器：先从 GitHub 检查新版本（有就自动更新），再打开程序。连不上网就直接用现有版本。
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repoZip = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'

# Hide the black command window while everything is fine; it comes back only if something goes wrong.
Add-Type -Namespace MtStart -Name Console -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
'@
function Show-Console([bool]$visible) { [void][MtStart.Console]::ShowWindow([MtStart.Console]::GetConsoleWindow(), $(if ($visible) { 5 } else { 0 })) }
Show-Console $false

function Update-Tool {
    $localVer = ''
    $verFile = Join-Path $root 'version.txt'
    if (Test-Path -LiteralPath $verFile) { $localVer = (Get-Content -LiteralPath $verFile -Raw).Trim() }

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path $env:TEMP ('mengtai_update_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    try {
        $zip = Join-Path $tmp 'main.zip'
        $req = [System.Net.WebRequest]::Create($repoZip)
        $req.Timeout = 8000
        $resp = $req.GetResponse()
        try {
            $fs = [System.IO.File]::Create($zip)
            try { $resp.GetResponseStream().CopyTo($fs) } finally { $fs.Dispose() }
        } finally { $resp.Dispose() }

        Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
        $src = Get-ChildItem -LiteralPath $tmp -Directory | Select-Object -First 1
        $newVerFile = Join-Path $src.FullName 'version.txt'
        if (-not (Test-Path -LiteralPath $newVerFile)) { return }
        $newVer = (Get-Content -LiteralPath $newVerFile -Raw).Trim()
        if ($newVer -eq $localVer) { Write-Host "已是最新版本 $localVer"; return }

        # Keep a copy of the current version, so a broken update can be rolled back.
        $backup = Join-Path $root '_backup'
        if (Test-Path -LiteralPath $backup) { Remove-Item -LiteralPath $backup -Recurse -Force }
        New-Item -ItemType Directory -Path $backup -Force | Out-Null
        Get-ChildItem -LiteralPath $root -Force | Where-Object { $_.Name -ne '_backup' -and $_.Extension -ine '.bat' } |
            ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $backup -Recurse -Force }
        $script:Updated = $true

        # Replace program files. .bat files are skipped: one of them is running right now.
        Get-ChildItem -LiteralPath $src.FullName -Recurse -File | Where-Object { $_.Extension -ine '.bat' } | ForEach-Object {
            $rel = $_.FullName.Substring($src.FullName.Length).TrimStart('\')
            $dest = Join-Path $root $rel
            $dir = Split-Path -Parent $dest
            if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
        }
        Write-Host "已更新到新版本 $newVer" -ForegroundColor Green
    } finally {
        Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# Builds 蒙泰批量排版.exe next to this file (C# compiler that comes with Windows) and a desktop shortcut,
# so the tool starts with one double-click and no black window.
function Install-Launcher {
    $exe = Join-Path $root '蒙泰批量排版.exe'
    $ico = Join-Path $root 'app.ico'
    if (-not (Test-Path -LiteralPath $exe)) {
        $src = @'
using System;
using System.Diagnostics;
using System.IO;
static class MengtaiLauncher {
    static void Main() {
        string dir = AppDomain.CurrentDomain.BaseDirectory;
        var psi = new ProcessStartInfo("powershell.exe",
            "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + Path.Combine(dir, "start.ps1") + "\"");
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
        $cp.CompilerOptions = '/target:winexe'
        if (Test-Path -LiteralPath $ico) { $cp.CompilerOptions += (' /win32icon:"{0}"' -f $ico) }
        [void]$cp.ReferencedAssemblies.Add('System.dll')
        Add-Type -TypeDefinition $src -CompilerParameters $cp
    }
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) '蒙泰批量排版.lnk'
    if ((Test-Path -LiteralPath $exe) -and -not (Test-Path -LiteralPath $lnk)) {
        $sh = New-Object -ComObject WScript.Shell
        $sc = $sh.CreateShortcut($lnk)
        $sc.TargetPath = $exe; $sc.WorkingDirectory = $root; $sc.IconLocation = "$exe,0"
        $sc.Save()
    }
}

function Show-Problem([string]$text) {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show($text, '蒙泰批量排版', 'OK', 'Warning')
}

$script:Updated = $false
try { Update-Tool } catch { Write-Host "检查更新失败（$($_.Exception.Message)），使用现有版本。" -ForegroundColor Yellow }

try { Install-Launcher } catch { Write-Host "生成启动程序失败：$($_.Exception.Message)" -ForegroundColor Yellow }

# Start the program in a fresh PowerShell so it loads the files just updated; keep its error text.
function Get-Tail([string]$t) { if (-not $t) { return '' }; $t = $t.Trim(); if ($t.Length -gt 900) { $t = $t.Substring($t.Length - 900) }; return $t }
function Start-Main {
    $ErrorActionPreference = 'Continue'   # stderr from the child must not stop this script
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -STA -File (Join-Path $root 'src\Main.ps1') 2>&1 | Out-String
    $script:MainOutput = $out
    return $LASTEXITCODE
}
$sw = [Diagnostics.Stopwatch]::StartNew()
$code = Start-Main

# A new version that fails within 20 seconds of starting is rolled back to the previous one.
$backup = Join-Path $root '_backup'
if ($script:Updated -and $code -ne 0 -and $sw.Elapsed.TotalSeconds -lt 20 -and (Test-Path -LiteralPath $backup)) {
    $firstError = $script:MainOutput
    # Copy the contents back (copying a folder onto an existing folder would nest it).
    Get-ChildItem -LiteralPath $backup -Recurse -File -Force | ForEach-Object {
        $dest = Join-Path $root $_.FullName.Substring($backup.Length).TrimStart('\')
        $dir = Split-Path -Parent $dest
        if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
    }
    Show-Problem ("新版本打不开，已经退回上一个版本，点确定继续用旧版。`n请把这个窗口拍照发给开发者：`n`n" + (Get-Tail $firstError))
    $code = Start-Main
}
if ($code -ne 0) { Show-Problem ("程序出错退出了。请把这个窗口拍照发给开发者：`n`n" + (Get-Tail $script:MainOutput)) }
exit $code
