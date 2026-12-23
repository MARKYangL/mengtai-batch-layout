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

$script:Updated = $false
try { Update-Tool } catch { Write-Host "检查更新失败（$($_.Exception.Message)），使用现有版本。" -ForegroundColor Yellow }

# Start the program in a fresh PowerShell so it loads the files just updated.
$sw = [Diagnostics.Stopwatch]::StartNew()
& powershell -NoProfile -ExecutionPolicy Bypass -STA -File (Join-Path $root 'src\Main.ps1')
$code = $LASTEXITCODE

# A new version that fails within 20 seconds of starting is rolled back to the previous one.
$backup = Join-Path $root '_backup'
if ($script:Updated -and $code -ne 0 -and $sw.Elapsed.TotalSeconds -lt 20 -and (Test-Path -LiteralPath $backup)) {
    Show-Console $true
    Write-Host '新版本打不开，已退回上一个版本。请把上面的红字拍照发给开发者。' -ForegroundColor Yellow
    Get-ChildItem -LiteralPath $backup -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $root -Recurse -Force }
    & powershell -NoProfile -ExecutionPolicy Bypass -STA -File (Join-Path $root 'src\Main.ps1')
    $code = $LASTEXITCODE
}
if ($code -ne 0) { Show-Console $true; Write-Host ''; Write-Host '程序出错退出了。请把上面的红字拍照发给开发者。' -ForegroundColor Yellow }
exit $code
