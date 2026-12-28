# 启动器换新版：先给一台试、换到一半断电、退回旧版。真的换文件，网上那份用本机的压缩包顶替，不打开程序。
$startText = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\start.ps1'))
$ast = [System.Management.Automation.Language.Parser]::ParseInput($startText, [ref]$null, [ref]$null)
foreach ($n in 'Copy-Tree', 'Read-Data', 'Write-Data', 'Restore-Interrupted', 'Restore-Backup', 'Update-Tool') {
    . ([scriptblock]::Create($ast.FindAll({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq $n }, $true)[0].Extent.Text))
}
function Copy-Item { param([string]$LiteralPath, [string]$Destination, [switch]$Force)
    if ($script:PowerOff -and $Destination.EndsWith($script:PowerOff) -and $Destination -notlike '*_backup*') { throw '断电' }
    Microsoft.PowerShell.Management\Copy-Item -LiteralPath $LiteralPath -Destination $Destination -Force
}
function New-App([string]$dir, [string]$ver, [string[]]$files) { foreach ($f in @('start.ps1', 'version.txt') + $files) { $p = Join-Path $dir $f; [void][System.IO.Directory]::CreateDirectory((Split-Path -Parent $p)); [System.IO.File]::WriteAllText($p, $(if ($f -eq 'version.txt') { $ver } else { "$ver $f" })) } }
function New-Install([string]$ver = 'v1') {
    $root = Join-Path $TestDrive ([guid]::NewGuid().ToString('N')); $script:base = $root; $script:app = Join-Path $root 'app'; $script:dataDir = Join-Path $root 'data'; $script:swapping = Join-Path $script:app 'swapping.txt'
    $env:TEMP = Join-Path $root 'temp'; [void][System.IO.Directory]::CreateDirectory($env:TEMP); New-App $script:app $ver @('src/a.ps1', 'src/z.ps1', 'src/旧的.ps1')
    $script:Updated = $false; $script:UpdateNow = $false; $script:PowerOff = ''
}
# What is online now: version, and the text of rollout.txt.
function Set-Online([string]$ver, [string]$rollout = '') {
    $w = Join-Path $script:base "net-$ver"; New-App (Join-Path $w 'repo-main/app') $ver @('src/a.ps1', 'src/z.ps1', 'src/新的.ps1')
    if ($rollout) { [System.IO.File]::WriteAllText((Join-Path $w 'repo-main/app/rollout.txt'), $rollout) }
    $zip = "$w.zip"; Add-Type -AssemblyName System.IO.Compression.FileSystem; [System.IO.Compression.ZipFile]::CreateFromDirectory($w, $zip); $script:repoZip = 'file:///' + $zip.Replace('\', '/').TrimStart('/')
}
function Start-Once { try { Restore-Interrupted; Update-Tool } catch { } }
# Versions found in the files of a folder: "v1" when it is whole.
function Get-Mix([string]$dir) { return (@(Get-ChildItem -LiteralPath $dir -Recurse -File | Where-Object { $_.FullName -notlike '*_backup*' -and $_.Name -notin 'swapping.txt', 'rollout.txt' } | ForEach-Object { ([System.IO.File]::ReadAllText($_.FullName) -split ' ')[0] } | Sort-Object -Unique) -join '+') }
function Get-BackupMix { return (@(Get-ChildItem -LiteralPath (Join-Path $script:app '_backup') -Recurse -File | ForEach-Object { ([System.IO.File]::ReadAllText($_.FullName) -split ' ')[0] } | Sort-Object -Unique) -join '+') }
$now = [long]([DateTime]::UtcNow - (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc))).TotalSeconds

Describe '换新版' {
    It '平常：换好，旧版备份是整的，不留记号' { New-Install; Set-Online 'v2'; Start-Once; Get-Mix "$app/src" | Should Be 'v1+v2'; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v2'; Get-BackupMix | Should Be 'v1'; Test-Path $swapping | Should Be $false; $script:Updated | Should Be $true }
    It '换的时候出错：退回整的旧版' { New-Install; Set-Online 'v2'; $script:PowerOff = 'z.ps1'; Start-Once; $script:PowerOff = ''; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v2'; Get-BackupMix | Should Be 'v1' }
}
# The PC goes off while the new files are being copied: nothing after that moment runs.
function Stop-HalfWay { New-Install; Copy-Tree $app (Join-Path $app '_backup'); [System.IO.File]::WriteAllText($swapping, ''); foreach ($f in 'src/a.ps1', 'src/新的.ps1') { [System.IO.File]::WriteAllText("$app/$f", "v2 $f") } }
Describe '换到一半断电' {
    It '下次打开、连不上网：先换回整的旧版' { Stop-HalfWay; Get-Mix $app | Should Be 'v1+v2'; $script:repoZip = 'file:///没有.zip'; Start-Once; Get-Mix $app | Should Be 'v1'; Test-Path "$app/src/新的.ps1" | Should Be $false; Test-Path $swapping | Should Be $false }
    It '下次打开、连得上网：重新换好，备份里没有新文件' { Stop-HalfWay; Set-Online 'v3'; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v3'; Get-BackupMix | Should Be 'v1'; Test-Path "$app/_backup/src/新的.ps1" | Should Be $false }
    It '新版又打不开，退回去的是整的旧版' { Stop-HalfWay; Set-Online 'v3'; Start-Once; Restore-Backup (Join-Path $app '_backup'); Get-Mix $app | Should Be 'v1'; Test-Path "$app/src/新的.ps1" | Should Be $false }
    It '换回旧版时又断电：再打开接着换回' { Stop-HalfWay; $script:PowerOff = 'z.ps1'; Start-Once; Test-Path $swapping | Should Be $true; $script:PowerOff = ''; $script:repoZip = 'file:///没有.zip'; Start-Once; Get-Mix $app | Should Be 'v1' }
    It '另一个窗口正在换：什么都不动' { Stop-HalfWay; Set-Online 'v3'; $h = [System.IO.File]::Open($swapping, 'Open', 'ReadWrite', 'None'); try { Start-Once } finally { $h.Dispose() }; Get-Mix $app | Should Be 'v1+v2'; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v1' }
}
Describe '先给一台试' {
    It '程序自己重开时，网上刚好换成了先试的更新版：不换' { New-Install; Set-Online 'v3' "v3`r`n$now"; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v1' }
    It '先试的那台：换' { New-Install; Write-Data 'first_pc.txt' '1'; Set-Online 'v3' "v3`r`n$now"; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v3' }
    It '过了一天：换' { New-Install; Set-Online 'v3' "v3`r`n$($now - 90000)"; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v3' }
    It '人点了马上检查更新：换' { New-Install; $script:UpdateNow = $true; Set-Online 'v3' "v3`r`n$now"; Start-Once; [System.IO.File]::ReadAllText("$app/version.txt") | Should Be 'v3' }
}
