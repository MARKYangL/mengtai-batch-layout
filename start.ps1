# 启动器：先从 GitHub 检查新版本（有就自动更新），再打开程序。连不上网就直接用现有版本。
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$repoZip = 'https://codeload.github.com/MARKYangL/mengtai-batch-layout/zip/refs/heads/main'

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

try { Update-Tool } catch { Write-Host "检查更新失败（$($_.Exception.Message)），使用现有版本。" -ForegroundColor Yellow }

# Start the program in a fresh PowerShell so it loads the files just updated.
& powershell -NoProfile -ExecutionPolicy Bypass -STA -File (Join-Path $root 'src\Main.ps1')
exit $LASTEXITCODE
