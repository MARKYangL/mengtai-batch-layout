# 什么时候更新：设置、每小时检查、手动检查、排版途中不换、重开后接着用。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')

# 界面那一半用假的顶替（真的在 Main.ps1）。
function Show-Ask([string]$text, [string]$buttons = 'OK') { $script:Asked += $text; if ($buttons -eq 'OK') { return 'OK' }; return $script:Answer }
function Show-Info([string]$text) { [void](Show-Ask $text) }
function Show-NewVersion { }
function Restart-ForUpdate { $script:Restarts++ }
function Get-IdleSeconds { return $script:Idle }

function New-UpdateZip([string]$ver) {
    Add-Type -AssemblyName System.IO.Compression
    $ms = New-Object System.IO.MemoryStream
    $zip = New-Object System.IO.Compression.ZipArchive $ms, ([System.IO.Compression.ZipArchiveMode]::Create), $true
    foreach ($e in @(@('repo-main/version.txt', 'old layout'), @('repo-main/app/version.txt', "$ver`r`n"))) {
        $w = New-Object System.IO.StreamWriter ($zip.CreateEntry($e[0]).Open()); $w.Write($e[1]); $w.Dispose()
    }
    $zip.Dispose()
    return , $ms.ToArray()
}
# 网上现在是 $script:Online 这个版本；空的表示连不上。
function Start-UpdateDownload {
    $script:Downloads++
    if (-not $script:Online) { return @{ IsCompleted = $script:Arrived; Result = $null } }
    return @{ IsCompleted = $script:Arrived; Result = (New-UpdateZip $script:Online) }
}
function Reset-Update([string]$mode, [string]$online) {
    $script:DataDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
    if ($mode) { Set-UpdateMode $mode }
    $script:AppVersion = 'v1'; $script:Online = $online; $script:Arrived = $true
    $script:NewVersion = ''; $script:UpdateTask = $null; $script:UpdateAsked = $false; $script:LastUpdateCheck = Get-Date
    $script:Asked = @(); $script:Answer = 'No'; $script:Restarts = 0; $script:Downloads = 0; $script:Idle = 0
}
function Skip-Hour { $script:LastUpdateCheck = (Get-Date).AddMinutes(-61) }

Describe '更新设置' {
    It '没设置过：和以前一样，打开时检查' { Reset-Update; Get-UpdateMode | Should Be 'open' }
    foreach ($m in 'open', 'hourly', 'manual') { It "记得住选的 $m" { Reset-Update $m; Get-UpdateMode | Should Be $m } }
    It '设置文件坏了：当作打开时检查' { Reset-Update 'manual'; [System.IO.File]::WriteAllText((Join-Path $script:DataDir 'update_mode.txt'), '???'); Get-UpdateMode | Should Be 'open' }
}

Describe '读新版本号' {
    It '读 app 里的 version.txt，不读外面那个' { Get-ZipVersion (New-UpdateZip '2026-12-30.1') | Should Be '2026-12-30.1' }
    It '下载的东西不是压缩包：当作没读到' { Get-ZipVersion ([byte[]](1, 2, 3)) | Should Be $null }
}

Describe '每小时自动检查' {
    It '不到一小时不查' { Reset-Update 'hourly' 'v2'; Invoke-UpdateTick $true; $script:Downloads | Should Be 0 }
    It '到一小时就查，有新版会记下来，不弹窗打扰' {
        Reset-Update 'hourly' 'v2'; Skip-Hour; Invoke-UpdateTick $true; Invoke-UpdateTick $true
        $script:NewVersion | Should Be 'v2'; $script:Asked.Count | Should Be 0; $script:Restarts | Should Be 0
    }
    foreach ($m in 'open', 'manual') { It "选了 $m 就不会每小时查" { Reset-Update $m 'v2'; Skip-Hour; Invoke-UpdateTick $true; $script:Downloads | Should Be 0 } }
    It '有人在用电脑：不换；空闲 5 分钟：自己换' {
        Reset-Update 'hourly' 'v2'; $script:NewVersion = 'v2'
        $script:Idle = 299; Invoke-UpdateTick $true; $script:Restarts | Should Be 0
        $script:Idle = 300; Invoke-UpdateTick $true; $script:Restarts | Should Be 1
    }
    It '正在排版或开着弹窗：不查也不换，等完了再说' {
        Reset-Update 'hourly' 'v2'; $script:NewVersion = 'v2'; $script:Idle = 9999; Skip-Hour
        Invoke-UpdateTick $false; $script:Restarts | Should Be 0; $script:Downloads | Should Be 0
        Invoke-UpdateTick $true; $script:Restarts | Should Be 1
    }
    It '查到一半开始排版：结果等排完再处理' {
        Reset-Update 'hourly' 'v2'; Skip-Hour; Invoke-UpdateTick $true; Invoke-UpdateTick $false
        $script:NewVersion | Should Be ''; Invoke-UpdateTick $true; $script:NewVersion | Should Be 'v2'
    }
    It '连不上网：不出声，过一小时再查' {
        Reset-Update 'hourly' ''; Skip-Hour; 1..5 | ForEach-Object { Invoke-UpdateTick $true }
        $script:Asked.Count | Should Be 0; $script:Downloads | Should Be 1
    }
    It '已经是最新版：不换' { Reset-Update 'hourly' 'v1'; Skip-Hour; $script:Idle = 9999; 1..3 | ForEach-Object { Invoke-UpdateTick $true }; $script:Restarts | Should Be 0 }
    It '上次打不开、退回过的版本：不再自己换上去' {
        Reset-Update 'hourly' 'v2'; $script:NewVersion = 'v2'; $script:Idle = 9999
        [System.IO.File]::WriteAllText((Join-Path $script:DataDir 'bad_version.txt'), "v2`r`n")
        Invoke-UpdateTick $true; $script:Restarts | Should Be 0
    }
}

Describe '手动点检查更新' {
    foreach ($m in 'open', 'hourly', 'manual') {
        It "$m：有新版先问，点是才换" {
            Reset-Update $m 'v2'; $script:Answer = 'Yes'; Start-UpdateCheck $true; Invoke-UpdateTick $true
            ($script:Asked[0] -like '*v2*') | Should Be $true; $script:Restarts | Should Be 1
        }
    }
    It '点否就不换，但记得有新版' { Reset-Update 'open' 'v2'; Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:Restarts | Should Be 0; $script:NewVersion | Should Be 'v2' }
    It '已经是最新版：说一声' { Reset-Update 'manual' 'v1'; Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*最新版*') | Should Be $true }
    It '连不上：说一声，照常能用' { Reset-Update 'manual' ''; Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*连不上*') | Should Be $true }
    It '还在下载：先等着，不卡住' { Reset-Update 'manual' 'v2'; $script:Arrived = $false; Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:Asked.Count | Should Be 0 }
    It '自动检查还没回来时点了：同一次结果会告诉人' {
        Reset-Update 'hourly' 'v1'; Skip-Hour; Invoke-UpdateTick $true; Start-UpdateCheck $true; Invoke-UpdateTick $true
        $script:Downloads | Should Be 1; $script:Asked.Count | Should Be 1
    }
    It '退回过的版本：问的时候说明白' {
        Reset-Update 'manual' 'v2'; Set-UpdateMode 'manual'; [System.IO.File]::WriteAllText((Join-Path $script:DataDir 'bad_version.txt'), 'v2')
        Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*退回*') | Should Be $true
    }
}

Describe '重开后接着用' {
    $state = @{ Folder = 'C:\图\12.23\八组'; Name = '5 八组 18-28'; Rows = @(@{ Path = 'a'; Pick = $true; Result = '' }, @{ Path = 'b'; Pick = $false; Result = '✓ 已发送' }) }
    It '文件夹、勾选、结果、文档名都在' {
        Reset-Update; Save-Reopen $state; $r = Read-Reopen
        $r.Folder | Should Be $state.Folder; $r.Name | Should Be $state.Name; $r.From | Should Be 'v1'
        @($r.Rows).Count | Should Be 2; $r.Rows[0].Pick | Should Be $true; $r.Rows[1].Result | Should Be '✓ 已发送'
    }
    It '只有一个文件夹也行' { Reset-Update; Save-Reopen @{ Folder = 'x'; Name = ''; Rows = @(@{ Path = 'a'; Pick = $true; Result = '' }) }; @((Read-Reopen).Rows).Count | Should Be 1 }
    It '用过就清掉，下次正常打开是空的' { Reset-Update; Save-Reopen $state; Clear-Reopen; Read-Reopen | Should Be $null }
    It '很久以前留下的不用' {
        Reset-Update; Save-Reopen $state; $f = Join-Path $script:DataDir 'reopen.json'
        [System.IO.File]::SetLastWriteTime($f, (Get-Date).AddHours(-13)); Read-Reopen | Should Be $null
    }
    It '文件坏了：当作没有' { Reset-Update 'open'; [System.IO.File]::WriteAllText((Join-Path $script:DataDir 'reopen.json'), '{坏'); Read-Reopen | Should Be $null }
}

Describe '启动时要不要更新（start.ps1）' {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\start.ps1'), [ref]$null, [ref]$null)
    $fn = $ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Test-WantUpdate' }, $true)
    It '有这个判断' { ($null -ne $fn) | Should Be $true }
    if ($fn) { . ([scriptblock]::Create($fn.Extent.Text)) }
    foreach ($c in @(@('', $false, $true), @('open', $false, $true), @('hourly', $false, $true), @('manual', $false, $false), @('manual', $true, $true))) {
        It "设置[$($c[0])] 马上更新[$($c[1])]" {
            Reset-Update $c[0]; Test-WantUpdate $script:DataDir $c[1] | Should Be $c[2]
        }
    }
}
