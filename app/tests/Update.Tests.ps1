# 自动更新：每小时检查、空闲时自己换、排版途中不换、手动检查、重开后接着用。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')

# 界面那一半用假的顶替（真的在 Main.ps1）。
function Show-Ask([string]$text, [string]$buttons = 'OK') { $script:Asked += $text; if ($buttons -eq 'OK') { return 'OK' }; return $script:Answer }
function Show-Info([string]$text) { [void](Show-Ask $text) }
function Show-Checked { }
function Restart-ForUpdate([bool]$asked = $false) { $script:Restarts++; $script:ByHand = $asked }
function Get-IdleSeconds { return $script:Idle }

function New-UpdateZip([string]$ver) {
    Add-Type -AssemblyName System.IO.Compression
    $ms = New-Object System.IO.MemoryStream
    $zip = New-Object System.IO.Compression.ZipArchive $ms, ([System.IO.Compression.ZipArchiveMode]::Create), $true
    $in = @(@('repo-main/version.txt', 'old layout'), @('repo-main/app/version.txt', "$ver`r`n"))
    if ($script:Rollout) { $in += , @('repo-main/app/rollout.txt', $script:Rollout) }
    foreach ($e in $in) {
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
function Reset-Update([string]$online) {
    $script:DataDir = Join-Path $TestDrive ([guid]::NewGuid().ToString('N'))
    $script:AppVersion = 'v1'; $script:Online = $online; $script:Arrived = $true
    $script:NewVersion = ''; $script:UpdateTask = $null; $script:UpdateAsked = $false; $script:LastUpdateCheck = Get-Date
    $script:Asked = @(); $script:Answer = 'No'; $script:Restarts = 0; $script:Downloads = 0; $script:Idle = 0; $script:Rollout = ''
}
function Skip-Hour { $script:LastUpdateCheck = (Get-Date).AddMinutes(-61) }

Describe '读新版本号' {
    It '读 app 里的 version.txt，不读外面那个' { Get-ZipVersion (New-UpdateZip '2026-12-30.1') | Should Be '2026-12-30.1' }
    It '下载的东西不是压缩包：当作没读到' { Get-ZipVersion ([byte[]](1, 2, 3)) | Should Be $null }
}

Describe '每小时自动检查' {
    It '不到一小时不查' { Reset-Update 'v2'; Invoke-UpdateTick $true; $script:Downloads | Should Be 0 }
    It '到一小时就查，有新版会记下来，不弹窗打扰' {
        Reset-Update 'v2'; Skip-Hour; Invoke-UpdateTick $true; Invoke-UpdateTick $true
        $script:NewVersion | Should Be 'v2'; $script:Asked.Count | Should Be 0; $script:Restarts | Should Be 0
    }
    foreach ($m in 'open', 'manual') { It "以前设成 $m 的电脑，现在也一样每小时查、自己换" {
        Reset-Update 'v2'; Write-DataFile 'update_mode.txt' $m; Skip-Hour; $script:Idle = 9999; 1..3 | ForEach-Object { Invoke-UpdateTick $true }
        $script:Restarts | Should BeGreaterThan 0; $script:Asked.Count | Should Be 0
    } }
    It '有人在用电脑：不换；空闲 5 分钟：自己换' {
        Reset-Update 'v2'; $script:NewVersion = 'v2'
        $script:Idle = 299; Invoke-UpdateTick $true; $script:Restarts | Should Be 0
        $script:Idle = 300; Invoke-UpdateTick $true; $script:Restarts | Should Be 1
    }
    It '正在排版或开着弹窗：不查也不换，等完了再说' {
        Reset-Update 'v2'; $script:NewVersion = 'v2'; $script:Idle = 9999; Skip-Hour
        Invoke-UpdateTick $false; $script:Restarts | Should Be 0; $script:Downloads | Should Be 0
        Invoke-UpdateTick $true; $script:Restarts | Should Be 1
    }
    It '查到一半开始排版：结果等排完再处理' {
        Reset-Update 'v2'; Skip-Hour; Invoke-UpdateTick $true; Invoke-UpdateTick $false
        $script:NewVersion | Should Be ''; Invoke-UpdateTick $true; $script:NewVersion | Should Be 'v2'
    }
    It '连不上网：不出声，过一小时再查' {
        Reset-Update ''; Skip-Hour; 1..5 | ForEach-Object { Invoke-UpdateTick $true }
        $script:Asked.Count | Should Be 0; $script:Downloads | Should Be 1
    }
    It '已经是最新版：不换' { Reset-Update 'v1'; Skip-Hour; $script:Idle = 9999; 1..3 | ForEach-Object { Invoke-UpdateTick $true }; $script:Restarts | Should Be 0 }
    It '上次打不开、退回过的版本：不再自己换上去' {
        Reset-Update 'v2'; $script:NewVersion = 'v2'; $script:Idle = 9999
        Write-DataFile 'bad_version.txt' "v2`r`n"
        Invoke-UpdateTick $true; $script:Restarts | Should Be 0
    }
}

Describe '新版先给一台试' {
    function Ago([double]$hours) { return [long](([DateTime]::UtcNow - (New-Object DateTime 1970, 1, 1, 0, 0, 0, ([DateTimeKind]::Utc))).TotalSeconds - $hours * 3600) }
    function Tick3 { Skip-Hour; $script:Idle = 9999; 1..3 | ForEach-Object { Invoke-UpdateTick $true } }
    It '刚发布：别的电脑先不换，也不弹窗' { Reset-Update 'v2'; $script:Rollout = "v2`r`n$(Ago 1)"; Tick3; $script:Restarts | Should Be 0; $script:Asked.Count | Should Be 0; $script:NewVersion | Should Be '' }
    It '点过「这台先试新版」的：马上换' { Reset-Update 'v2'; $script:Rollout = "v2`r`n$(Ago 1)"; Set-FirstPc $true; Tick3; $script:NewVersion | Should Be 'v2'; Set-FirstPc $false; Test-FirstPc | Should Be $false }
    It '过了一天：别的电脑自己换' { Reset-Update 'v2'; $script:Rollout = "v2`r`n$(Ago 25)"; Tick3; $script:NewVersion | Should Be 'v2' }
    foreach ($t in "v2`r`nall", "v1`r`n9999999999", 'v2', '乱写的') { It "写着 $($t -replace '\s+', ' ')：所有电脑都换" { Reset-Update 'v2'; $script:Rollout = $t; Tick3; $script:NewVersion | Should Be 'v2' } }
    It '已经在等空闲换 v2，又发了先试的 v3：不换了，重开时也要再看一遍规则' {
        Reset-Update 'v2'; Skip-Hour; 1..2 | ForEach-Object { Invoke-UpdateTick $true }; $script:NewVersion | Should Be 'v2'
        $script:Online = 'v3'; $script:Rollout = "v3`r`n$(Ago 1)"; Skip-Hour; 1..2 | ForEach-Object { Invoke-UpdateTick $true }; $script:NewVersion | Should Be ''; $script:Idle = 9999; Invoke-UpdateTick $true; $script:Restarts | Should Be 0
        $script:NewVersion = 'v2'; Invoke-UpdateTick $true; $script:Restarts | Should Be 1; $script:ByHand | Should Be $false
        Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:ByHand | Should Be $true
    }
    It '等着的时候手动点检查更新：马上换' { Reset-Update 'v2'; $script:Rollout = "v2`r`n$(Ago 1)"; Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:Restarts | Should Be 1 }
}

Describe '手动点检查更新' {
    It '有新版：直接换上，不再问' { Reset-Update 'v2'; Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:Restarts | Should Be 1; $script:Asked.Count | Should Be 0 }
    It '已经是最新版：说一声' { Reset-Update 'v1'; Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*最新版*') | Should Be $true }
    It '连不上：说一声，照常能用' { Reset-Update ''; Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*连不上*') | Should Be $true }
    It '还在下载：先等着，不卡住' { Reset-Update 'v2'; $script:Arrived = $false; Start-UpdateCheck $true; Invoke-UpdateTick $true; $script:Asked.Count | Should Be 0 }
    It '自动检查还没回来时点了：同一次结果会告诉人' {
        Reset-Update 'v1'; Skip-Hour; Invoke-UpdateTick $true; Start-UpdateCheck $true; Invoke-UpdateTick $true
        $script:Downloads | Should Be 1; $script:Asked.Count | Should Be 1
    }
    foreach ($a in @(@('No', 0), @('Yes', 1))) { It "退回过的版本：先说明白，答 $($a[0])" {
        Reset-Update 'v2'; Write-DataFile 'bad_version.txt' 'v2'; $script:Answer = $a[0]
        Start-UpdateCheck $true; Invoke-UpdateTick $true; ($script:Asked[0] -like '*退回*') | Should Be $true; $script:Restarts | Should Be $a[1]
    } }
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
    It '文件坏了：当作没有' { Reset-Update; Write-DataFile 'reopen.json' '{坏'; Read-Reopen | Should Be $null }
}

