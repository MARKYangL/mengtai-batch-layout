# 别的机器排过没有：读统计网页的记录。others.json 是用真的网页代码存出来的记录，里面的单、机器、组密码都是编的。
. (Join-Path $PSScriptRoot '..\src\Update.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Others.ps1')
. (Join-Path $PSScriptRoot 'FakeHub.ps1')

$fix = ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'others.json')))
$realKey = 'g23c7YtGGM9StSVx21elPOAUyd0ap+idVSiMUn8wAxM='
$saved = ([DateTime]::SpecifyKind([DateTime]'2026-12-28 10:00', 'Utc')).ToLocalTime()   # when「6 九组 29-39」of 1号机 was saved
$before = $saved.AddHours(-1); $after = $saved.AddHours(5)
function Pic([int]$n) { return '1_L_D26122800{0:00000000}_AB01_正面_店.psd' -f $n }
function Ord([int]$no, [int]$pack) { return "GOFO-$no，九组多件-2件-$pack【某某仓库】" }
function Wait-ForLaid { Start-Sleep -Milliseconds 20 }
function Show-LaidMarks { $script:Painted++ }
function Update-AutoTicks { $script:Ticked++; return $false }

function New-Hub([string[]]$leave = @()) {
    if ($script:Hub) { $script:Hub.Close() }
    $script:Hub = New-Object FakeHub; [MtShare]::Api = $script:Hub.Url
    foreach ($p in $fix.records.PSObject.Properties) {
        if ($leave -contains $p.Name) { continue }
        $script:Hub.Files["data/$($fix.gid)/$($p.Name.Replace('2026-12-28', (Get-Date).ToString('yyyy-MM-dd')))"] = [string]$p.Value
    }
    Reset-Others; $script:ShareLost = $false; $script:LaidScan = $null
    $script:Share = @{ Repo = 'o/r'; Token = 't'; Gid = [string]$fix.gid; Key = $realKey }
}
function Look { Start-OtherLook; [void]$script:OtherLook.Done.Wait(30000); return (Receive-OtherLook) }
# What the other machines have of one folder with these pictures.
function See([string]$name, [string[]]$pics, [DateTime]$time = $before, [string[]]$tpf = @(), [DateTime[]]$times = @()) {
    $d = "C:\今天\九组\$name"
    return [MtShare]::Compare([string[]]@($d), [string[]]@($pics | ForEach-Object { "$d\$_" }), [DateTime[]]@($time), $tpf, $times)[0]
}

Describe '和网页算得一样' {
    It '组密码算出来的文件夹名和钥匙' { $g = ''; $k = ''; [MtShare]::Derive($fix.pass, [ref]$g, [ref]$k); $g | Should Be $fix.gid; $k | Should Be $realKey }
    foreach ($p in $fix.ids.PSObject.Properties) { It "图的记号：$($p.Name.Substring(0, [Math]::Min(20, $p.Name.Length)))" { [MtShare]::PicId($p.Name) | Should Be $p.Value } }
    It '记录被改过一位、钥匙不对：打不开，不当成空的' {
        $o = ConvertFrom-Json $fix.records.'peers/dA.json'; $iv = [Convert]::FromBase64String($o.iv); $ct = [Convert]::FromBase64String($o.ct); $key = [Convert]::FromBase64String($realKey)
        [Text.Encoding]::UTF8.GetString([MtShare]::Open($key, $iv, $ct)) -like '{"name":"甲"*' | Should Be $true
        $ct[5] = $ct[5] -bxor 1; { [MtShare]::Open($key, $iv, $ct) } | Should Throw
        $ct[5] = $ct[5] -bxor 1; $key[0] = $key[0] -bxor 1; { [MtShare]::Open($key, $iv, $ct) } | Should Throw
    }
    It '认得末尾 6 位随机数的包名' {
        [MtShare]::IsPack((Ord 29 111111)) | Should Be $true; [MtShare]::IsPack('GOFO-29，九组-111111') | Should Be $true
        [MtShare]::IsPack('CBS-1，红组【店 20261228】') | Should Be $false; [MtShare]::IsPack('GOFO-29，九组') | Should Be $false
        [MtShare]::PlanName((Ord 29 111111)) | Should Be 'GOFO-29，九组多件-2件'; [MtShare]::PlanName('GOFO-29，九组【某】') | Should Be 'GOFO-29，九组'
    }
}

Describe '一张张对' {
    New-Hub; [void](Look)
    It '读到了' { $script:OtherState | Should Be 'ok'; [MtShare]::Bad | Should Be 0 }
    It '每张图都在：排过，写明机器、时间、文件' {
        $o = See (Ord 29 111111) @((Pic 1), (Pic 2)); $o.Kind | Should Be 'full'; $o.Newer | Should Be $false; $o.Exact | Should Be $true
        Get-OtherText $o $saved | Should Be "1号机排过（$($saved.ToString('H:mm'))）：6 九组 29-39"
    }
    It '这边的图后来又存过：说出来' { $o = See (Ord 29 111111) @((Pic 1), (Pic 2)) $after; $o.Kind | Should Be 'full'; $o.Newer | Should Be $true; (Get-OtherText $o $saved) -like '1号机排过*，这边的图比它新：*' | Should Be $true }
    It '两台电脑各下各的，包名末尾不一样：靠图名里的单号照样认得，写明不是同一个包' { $o = See (Ord 29 999999) @((Pic 1), (Pic 2)); $o.Kind | Should Be 'full'; $o.OtherPack | Should Be $true; (Get-OtherText $o $saved) -like '*那边是另一次打的包*' | Should Be $true; (See (Ord 29 111111) @((Pic 1), (Pic 2))).OtherPack | Should Be $false }
    It '少一张：只排过一部分' { $o = See (Ord 39 111112) @((Pic 3), (Pic 4)); $o.Kind | Should Be 'part'; $o.Hits | Should Be 1; (Get-OtherText $o $saved) -like '*只排过 1/2 张*' | Should Be $true }
    It '只在「故障」文件里：不算排过' { $o = See (Ord 49 111113) @((Pic 5)); $o.Kind | Should Be 'part'; $o.Odd | Should Be $true; (Get-OtherText $o $saved) -like '*「7 故障 九组 49」里有 1/1 张*' | Should Be $true }
    It '两张在平常的文件里、一张只在「故障」里：不写成 3/3' {
        $o = See (Ord 29 111111) @((Pic 1), (Pic 2), (Pic 5)); $o.Kind | Should Be 'part'; (Get-OtherText $o $saved) -like '1号机只排过 2/3 张*，还有 1 张只在补图、重打这类文件里：*' | Should Be $true
    }
    It '网页上手动去掉勾的文件（取消了的）：不算排过' { $o = See (Ord 59 111114) @((Pic 6)); $o.Kind | Should Be 'part'; $o.Odd | Should Be $true }
    It '图名没有单号：同一个包才算' {
        (See (Ord 69 111115) @('1.psd', '2.psd')).Kind | Should Be 'full'
        (See (Ord 69 222222) @('1.psd', '2.psd')).Kind | Should Be 'none'; (See 'GOFO-69，九组' @('1.psd')).Kind | Should Be 'none'
    }
    It '图名里只有货号、没有单号：别的包一律不标，同一个包才算' {
        $script:Hub.Files["data/$($fix.gid)/$((Get-Date).ToString('yyyy-MM-dd'))/3号机.json"] = [string]$fix.itemOnly; [void](Look)
        try {
            $n = @('1_L_69000123456789_正面_店.psd', '2_L_CJ0137300000012345_正面_店.psd')
            (See (Ord 39 666666) $n).Kind | Should Be 'none'; (See 'GOFO-39，九组多件-2件' $n).Kind | Should Be 'none'; (See (Ord 49 666666) @($n[0])).Kind | Should Be 'none'
            (See (Ord 39 666666) @($n[0], (Pic 1))).Hits | Should Be 1
            (See (Ord 39 555555) $n).Kind | Should Be 'full'   # the very same pack, copied from one PC to the other
        } finally { $script:Hub.Files.Remove("data/$($fix.gid)/$((Get-Date).ToString('yyyy-MM-dd'))/3号机.json") | Out-Null; [void](Look) }
    }
    foreach ($c in @(@('1_XL_D2612150000001234_69000_CJ01373_某公司.png', $true), @('D261215000001.psd', $true), @('1_L_69000123456789_店.psd', $false), @('1_1734567890123.psd', $false), @('1_L_D9913451234567890_店.psd', $false), @('1_AD2612150000001234.psd', $false), @('1_D261215.psd', $false))) {
        It "单号还是货号：$($c[0])" { [MtShare]::HasOrderNumber($c[0]) | Should Be $c[1]; [MtLaid]::HasOrderNumber($c[0]) | Should Be $c[1] }
    }
    It '计划名每天一样、单不一样：不会误标' { (See (Ord 29 333333) @((Pic 101), (Pic 102))).Kind | Should Be 'none' }
    It '网页旧版存的记录：要同一个包、张数够' {
        $o = See (Ord 79 111116) @((Pic 7), (Pic 8)); $o.Kind | Should Be 'full'; $o.Exact | Should Be $false; (Get-OtherText $o $saved) -like '2号机排过*，按张数对的：*' | Should Be $true
        (See (Ord 89 111117) @((Pic 9), (Pic 10))).Kind | Should Be 'part'; (See (Ord 79 444444) @((Pic 7), (Pic 8))).Kind | Should Be 'none'
    }
    It '这台电脑自己存的 .tpf 不算别的机器' {
        (See (Ord 29 111111) @((Pic 1), (Pic 2)) $before @('D:\当天打印文件\12.28\6 九组 29-39.tpf') @($saved)).Kind | Should Be 'none'
        (See (Ord 29 111111) @((Pic 1), (Pic 2)) $before @('D:\当天打印文件\12.27\6 九组 29-39.tpf') @($saved.AddDays(-1))).Kind | Should Be 'full'
    }
    It '空文件夹：什么都不说' { (See (Ord 29 111111) @()).Kind | Should Be 'none' }
    It '每台机器有多新：网页开没开、哪台是这台' {
        $m = @([MtShare]::Machines([string[]]@('D:\x\1 九组 79-89.tpf'), [DateTime[]]@($saved.AddMinutes(20)), $saved.AddMinutes(62)))
        ($m | ForEach-Object { $_.Name }) -join ',' | Should Be '1号机,2号机'; $m[0].Open | Should Be $true; $m[0].Files | Should Be 4; $m[0].Mine | Should Be $false; $m[1].Mine | Should Be $true
        @([MtShare]::Machines([string[]]@(), [DateTime[]]@(), $saved.AddHours(9)))[0].Open | Should Be $false
    }
}

Describe '合到这台的标记里' {
    New-Hub; [void](Look); $none = @{ Kind = 'none'; Text = '' }
    $full = See (Ord 29 111111) @((Pic 1), (Pic 2)); $newer = See (Ord 29 111111) @((Pic 1), (Pic 2)) $after; $part = See (Ord 39 111112) @((Pic 3), (Pic 4)); $pack = See (Ord 29 999999) @((Pic 1), (Pic 2))
    foreach ($c in @(@('none', $full, 'other'), @('none', $newer, 'othernew'), @('none', $pack, 'othernew'), @('none', $part, 'part'), @('part', $full, 'other'), @('changed', $full, 'other'), @('changed', $newer, 'changed'), @('again', $part, 'again'), @('done', $full, 'done'), @('sent', $full, 'sent'), @('twin', $part, 'twin'))) {
        It "这台 $($c[0])，别的机器 $($c[1].Kind)$(if ($c[1].Newer) { '（这边更新）' })：$($c[2])" { (Join-OtherState @{ Kind = $c[0]; Text = 'x' } $c[1] $saved).Kind | Should Be $c[2] }
    }
    foreach ($c in @(@('在别的单里', (See 'GOFO-30，九组多件-3件-111111【某某仓库】' @((Pic 1), (Pic 2))), '*不过是在别的单里*'), @('这边是补图', (See '补图\GOFO-29，九组多件-2件-111111【某某仓库】' @((Pic 1), (Pic 2))), '*这边像是补图*'))) {
        It "图都排过，但$($c[0])：看一眼再照排，不会被跳过" {
            $s = Join-OtherState $none $c[1] $saved; $s.Kind | Should Be 'maybe'; $s.Text -like $c[2] | Should Be $true
            (Get-LaidQuestions @([PSCustomObject]@{ Path = 'a'; LaidKind = $s.Kind })).Unsure.Count | Should Be 1
        }
    }
    It '没连、没对上：原样' { (Join-OtherState $none $null $saved).Text | Should Be ''; (Join-OtherState @{ Kind = 'part'; Text = 'y' } (See 'a' @('b.psd')) $saved).Text | Should Be 'y' }
    It '别的机器排过的，不自己去掉勾' { foreach ($k in 'other', 'othernew') { Test-LaidTick 'ok' $k | Should Be $true } }
    It '开始前问：排全的可以跳过，排了一部分的回去看' {
        $q = Get-LaidQuestions @([PSCustomObject]@{ Path = 'a'; LaidKind = 'other' }, [PSCustomObject]@{ Path = 'b'; LaidKind = 'othernew' }, [PSCustomObject]@{ Path = 'c'; LaidKind = 'part' }, [PSCustomObject]@{ Path = 'd'; LaidKind = 'none' })
        ($q.Again | ForEach-Object { $_.Path }) -join '' | Should Be 'ab'; ($q.Unsure | ForEach-Object { $_.Path }) -join '' | Should Be 'c'
    }
}

# Copies of one order in the list: letter -> @(what the other machines have of it, hours its pictures are newer, pictures, this PC).
# Returns what became of each: letter:kind, and * for the ones that get a tick by themselves.
function Copies($set, [string]$dir = 'C:\x', [hashtable]$elsewhere = @{}) {
    $folders = @(); $marks = @{}; $others = @{}; $local = @{}; $first = ''
    foreach ($k in @($set.Keys)) {
        $p = Join-Path $(if ($elsewhere[$k]) { $elsewhere[$k] } else { $dir }) $k; if (-not $first) { $first = $p }
        $folders += [PSCustomObject]@{ Path = $p }; $n = $set[$k][2]; if (-not $n) { $n = 2 }; $isTwin = ($p -ne $first)
        $marks[$p] = [PSCustomObject]@{ Kind = 'none'; Twin = $(if ($isTwin) { $first } else { '' }); TwinCount = $(if ($isTwin) { $n } else { 0 }); Total = $n; Newest = $saved.AddHours($set[$k][1]) }
        if ($set[$k][0]) { $others[$p] = $set[$k][0] }
        $local[$p] = $(if ($set[$k][3]) { @{ Kind = $set[$k][3]; Text = '发送过' } } elseif ($isTwin) { @{ Kind = 'twin'; Text = "重复，和「$(Split-Path -Leaf $first)」一样" } } else { @{ Kind = 'none'; Text = '' } })
    }
    $script:Joined = Join-OtherStates $folders $marks $others $local $saved
    return (@($folders | ForEach-Object { $s = $script:Joined[$_.Path]; "$(Split-Path -Leaf $_.Path):$($s.Kind)$(if (Test-LaidTick 'ok' $s.Kind) { '*' })" }) -join ' ')
}
Describe '列表里有几份一样的单' {
    New-Hub; [void](Look)
    $own = See (Ord 29 111111) @((Pic 1), (Pic 2)); $pack = See (Ord 29 999999) @((Pic 1), (Pic 2)); $newer = See (Ord 29 999999) @((Pic 1), (Pic 2)) $after; $part = See (Ord 39 111112) @((Pic 3), (Pic 4))
    foreach ($c in @(
        @('那边排了旧的，又下了一份新的：只勾新的', [ordered]@{ a = @($own, -1); b = @($newer, 3) }, 'a:twin b:othernew*'),
        @('旧的一份、新的两份：只勾最新的一份', [ordered]@{ a = @($own, -1); b = @($newer, 3); c = @($newer, 5) }, 'a:twin b:twin c:othernew*'),
        @('最新的排在中间', [ordered]@{ a = @($own, -1); b = @($newer, 5); c = @($newer, 3) }, 'a:twin b:othernew* c:twin'),
        @('那边排的就是最新的那份', [ordered]@{ a = @($pack, -3); b = @($own, -1) }, 'a:twin b:other*'),
        @('旧记录只认得第一份的包', [ordered]@{ a = @($own, -1); b = @($null, 3) }, 'a:twin b:othernew*'),
        @('后一份只是一部分：两个都勾着，开始前问', [ordered]@{ a = @($own, -1, 2); b = @($newer, 3, 1) }, 'a:other* b:othernew*'),
        @('那边没排全：还是第一份代表', [ordered]@{ a = @($part, -1); b = @($part, 3) }, 'a:part* b:twin'),
        @('那边都没有', [ordered]@{ a = @($null, -1); b = @($null, 3) }, 'a:none* b:twin'),
        @('新的那份这台刚排完：旧的不会自己勾回来', [ordered]@{ a = @($own, -1); b = @($newer, 3, 2, 'sent') }, 'a:twin b:sent'),
        @('三份，最新的刚排完：两份旧的都不勾', [ordered]@{ a = @($own, -1); b = @($newer, 3); c = @($newer, 5, 2, 'done') }, 'a:twin b:twin c:done'),
        @('排完以后又来了一份更新的：勾它', [ordered]@{ a = @($own, -1); b = @($newer, 3, 2, 'sent'); c = @($newer, 5) }, 'a:twin b:sent c:othernew*'),
        @('自己排了旧的一份：新的照样勾', [ordered]@{ a = @($newer, 5); b = @($own, -1, 2, 'sent') }, 'a:othernew* b:sent'))) {
        It "$($c[0])" { Copies $c[1] | Should Be $c[2] }
    }
    It '分不清哪份新：只勾一份，写出来' { Copies ([ordered]@{ a = @($own, 3); b = @($newer, 3) }) | Should Be 'a:twin b:othernew*'; $script:Joined[(Join-Path 'C:\x' 'b')].Text -like '*一样的有 2 份，分不清哪份新，只勾这份' | Should Be $true }
    It '没勾的那份自己打上勾：开始前也问' {
        [void](Copies ([ordered]@{ a = @($own, -1); b = @($newer, 3) })); $p = Join-Path 'C:\x' 'a'
        (Get-LaidQuestions @([PSCustomObject]@{ Path = $p; LaidKind = 'twin'; LaidTwin = $script:Joined[$p].Twin; Group = $null; LaidMark = $null })).Again.Count | Should Be 1
    }
    . (Join-Path $PSScriptRoot '..\src\Groups.ps1')
    It '两份在不同的组：勾了哪个组都不会漏，两个组都勾只勾新的' {
        [void](Copies ([ordered]@{ a = @($own, -1); b = @($newer, 3) }) 'C:\x\一' @{ b = 'C:\x\二' }); $a = $script:Joined[(Join-Path 'C:\x\一' 'a')]; $b = $script:Joined[(Join-Path 'C:\x\二' 'b')]; $a.Text -like '「二」里也有一份，那份更新*' | Should Be $true
        $fa = [PSCustomObject]@{ Path = (Join-Path 'C:\x\一' 'a'); Status = 'ok'; LaidKind = $a.Kind; Wanted = $true; Touched = $false; Group = @{ Label = '一' } }; $fb = [PSCustomObject]@{ Status = 'ok'; LaidKind = $b.Kind; Wanted = $true; Touched = $false; Group = @{ Label = '二' } }
        Test-GroupTick $fa $fb $false | Should Be $false; Test-GroupTick $fb $null $false | Should Be $true
        $fb.Wanted = $false; Test-GroupTick $fa $fb $false | Should Be $true
        $fb.Wanted = $true; $fb.Touched = $true; Test-GroupTick $fa $fb $false | Should Be $true
    }
}

Describe '读的时候' {
    It '没变的不重复读，只用 GET' {
        New-Hub; [void](Look); $n = $script:Hub.Log.Count; Look | Should Be $true; $script:OtherShown = [MtShare]::Version
        $script:Hub.Log.Count | Should Be ($n + 1); Look | Should Be $false
        @($script:Hub.Log | Where-Object { $_ -notlike 'GET /repos/o/r/contents/data/*' }).Count | Should Be 0
    }
    It '多一台机器、删一台机器：都跟着变' {
        New-Hub @('2026-12-28/2号机.json'); [void](Look); (See (Ord 79 111116) @((Pic 7), (Pic 8))).Kind | Should Be 'none'
        $p = "data/$($fix.gid)/$((Get-Date).ToString('yyyy-MM-dd'))/2号机.json"; $script:Hub.Files[$p] = [string]$fix.records.'2026-12-28/2号机.json'
        [void](Look); (See (Ord 79 111116) @((Pic 7), (Pic 8))).Kind | Should Be 'full'
        [void]$script:Hub.Files.Remove($p); [void](Look); (See (Ord 79 111116) @((Pic 7), (Pic 8))).Kind | Should Be 'none'
    }
    It '7 天以前的不读' {
        New-Hub; $old = (Get-Date).AddDays(-8).ToString('yyyy-MM-dd'); $script:Hub.Files["data/$($fix.gid)/$old/3号机.json"] = 'x'; [void](Look)
        @($script:Hub.Log | Where-Object { $_ -like "*$old*" }).Count | Should Be 0; $script:OtherState | Should Be 'ok'
    }
    It '有一份坏了：别的照样，说出有几份读不出来' {
        New-Hub; $script:Hub.Files["data/$($fix.gid)/$((Get-Date).ToString('yyyy-MM-dd'))/3号机.json"] = '{"v":1,"iv":"AAAAAAAAAAAAAAAA","ct":"AAAAAAAAAAAAAAAAAAAAAAAA"}'; [void](Look)
        (See (Ord 29 111111) @((Pic 1), (Pic 2))).Kind | Should Be 'full'; Get-OtherGap (Get-Date) | Should Be '别的机器有 1 份记录读不出来'
    }
    foreach ($c in @(@(401, 'key', '*密钥过期了*'), @(500, 'net', '没连上*'), @(429, 'busy', '没连上*'))) {
        It "GitHub 返回 $($c[0])：之前读到的还在，写明只到几点" {
            New-Hub; [void](Look); $script:Hub.Fail = $c[0]; [void](Look); $script:OtherState | Should Be $c[1]
            (See (Ord 29 111111) @((Pic 1), (Pic 2))).Kind | Should Be 'full'; $g = Get-OtherGap (Get-Date); $g -like $c[2] | Should Be $true; $g -like '*只看到 * 为止的' | Should Be $true
            (Get-OtherLine (Get-Date)).Color | Should Not Be 'grey'
        }
    }
    It '一打开就没网：不说「没排过」，说一条都没看到' { New-Hub; $script:Hub.Close(); [void](Look); $script:OtherState | Should Be 'net'; Get-OtherGap (Get-Date) | Should Be '没连上别的机器的记录，一条都没看到' }
    It 'GitHub 很慢：开始排版最多等几秒' {
        New-Hub; $script:Hub.Delay = 3000; $script:OtherWait = 600
        try { $w = [Diagnostics.Stopwatch]::StartNew(); Wait-OtherLook; $w.ElapsedMilliseconds -lt 2500 | Should Be $true; Get-OtherGap (Get-Date) | Should Be '别的机器的记录还没读完' } finally { $script:OtherWait = 4000; [void]$script:OtherLook.Done.Wait(60000) }
    }
    It '开始前才读到的：这一批的勾不动，排完马上补' {
        New-Hub; $script:Ticked = 0; $script:Painted = 0; $script:LaidShown = $true; $script:LaidScan = @{ Done = @{ IsCompleted = $false } }
        Wait-OtherLook; $script:Ticked | Should Be 0; Invoke-OtherTick; $script:Ticked | Should Be 1; Invoke-OtherTick; $script:Ticked | Should Be 1; $script:LaidScan = $null
    }
    It '没连过的电脑：不读、不等、不提醒' { New-Hub; $script:Share = $null; Wait-OtherLook; Invoke-OtherTick; $script:Hub.Log.Count | Should Be 0; Get-OtherGap (Get-Date) | Should Be ''; (Get-OtherLine (Get-Date)).Color | Should Be 'blue' }
    It '换了组：上一组的记录不留着' { New-Hub; [void](Look); Reset-Others; (See (Ord 29 111111) @((Pic 1), (Pic 2))).Kind | Should Be 'none' }
    It '窗口每秒叫一次：读完就更新列表一次' {
        New-Hub; $script:Painted = 0; $script:LaidShown = $true; $script:LaidScan = @{ Done = @{ IsCompleted = $false } }
        Invoke-OtherTick; [void]$script:OtherLook.Done.Wait(30000); Invoke-OtherTick; Invoke-OtherTick; $script:Painted | Should Be 1; $script:LaidScan = $null
    }
}

Describe '只选没排过的' {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\src\OthersUi.ps1'), [ref]$null, [ref]$null)
    . ([scriptblock]::Create($ast.Find({ param($x) $x -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $x.Name -eq 'Select-NotLaid' }, $true).Extent.Text))
    function Get-OrderRows { return $script:Rows }
    function Get-LaidLines($folders) { return (@($folders | ForEach-Object { $_.Path }) -join ',') }
    function Select-Rows([scriptblock]$want) { foreach ($r in $script:Rows) { $r.Tick = [bool](& $want $r) } }
    function Show-Ask([string]$text) { $script:Said = $text; $script:Questions++; foreach ($p in $script:Meanwhile.Keys) { @($script:Rows | Where-Object { $_.Tag.Path -eq $p })[0].Tag.LaidKind = $script:Meanwhile[$p] }; return $script:Answer }
    # $kinds: order -> what is known when the link is pressed; $meanwhile: what comes in while the question is open.
    function Press([string]$answer, $kinds, [hashtable]$meanwhile = @{}) {
        $script:Running = $false; $script:Answer = $answer; $script:Meanwhile = $meanwhile; $script:Questions = 0; $script:Said = ''
        $script:Rows = @($kinds.Keys | ForEach-Object { [PSCustomObject]@{ Tick = $true; Tag = [PSCustomObject]@{ Path = $_; Status = 'ok'; LaidKind = $kinds[$_] } } })
        Select-NotLaid
        return (@($script:Rows | Where-Object { $_.Tick } | ForEach-Object { $_.Tag.Path }) -join ' ')
    }
    $all = [ordered]@{ a = 'none'; b = 'othernew'; c = 'other'; d = 'done'; e = 'part' }
    It '【否】不勾列出来的，【是】勾上；那边排过同一个包的都不勾' { Press 'No' $all | Should Be 'a e'; $script:Said -like "*`n`nb`n`n*" | Should Be $true; Press 'Yes' $all | Should Be 'a b e' }
    It '没有要问的就不问' { Press 'No' ([ordered]@{ a = 'none'; c = 'other' }) | Should Be 'a'; $script:Questions | Should Be 0 }
    foreach ($late in 'othernew', 'other') {
        It "问的时候别的机器又来了新记录（$late）：没列出来的单不会被去掉，开始前再问" {
            foreach ($answer in 'No', 'Yes') {
                Press $answer $all @{ a = $late } | Should Be $(if ($answer -eq 'No') { 'a e' } else { 'a b e' })
                (Get-LaidQuestions @($script:Rows[0].Tag)).Again.Count | Should Be 1
            }
        }
    }
    It '问的时候列出来的那单又变了：答案还是算它的' { Press 'No' $all @{ b = 'other' } | Should Be 'a e'; Press 'Yes' $all @{ b = 'other' } | Should Be 'a b e' }
    It '问的时候这台排完了、或者有了更新的一份：不勾' { Press 'No' $all @{ a = 'done' } | Should Be 'e'; Press 'Yes' $all @{ b = 'twin' } | Should Be 'a e' }
}

Describe '连上这台电脑' {
    $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"r":"o/r","t":"t"}'))
    It '认得邀请链接，前后有别的字也行' {
        foreach ($t in "https://x.test/p/#join=$b64", "点这个 https://x.test/p/#join=$([Uri]::EscapeDataString($b64)) 谢谢") { $k = ConvertFrom-InviteLink $t; $k.Repo | Should Be 'o/r'; $k.Token | Should Be 't' }
        foreach ($t in '', 'https://x.test/p/', 'https://x.test/p/#join=abc', "#join=$([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"r":"../x y","t":"t"}')))") { ConvertFrom-InviteLink $t | Should Be $null }
    }
    It '密码对：连上' { New-Hub; $l = [MtShare]::Connect('o/r', 't', $fix.pass).Result; $l.Problem | Should Be ''; $l.Gid | Should Be $fix.gid; $l.Key | Should Be $realKey }
    foreach ($c in @(@('o/r', 't', '错的', 'pass'), @('o/r', 'bad', 'x', 'key'), @('o/none', 't', 'x', 'gone'))) {
        It "连不上要说清楚：$($c[3])" { New-Hub; $l = [MtShare]::Connect($c[0], $c[1], $c[2]).Result; $l.Problem | Should Be $c[3]; $l.Key | Should Be ''; Get-LinkProblem $c[3] | Should Not Be '' }
    }
    It '存下来，重开还在；文件里看不到密钥；断开就删掉' {
        $script:DataDir = Join-Path $TestDrive 'data'; Set-Share 'o/r' 'github_pat_SECRET' @{ Gid = $fix.gid; Key = $realKey }; $script:Share = $null
        $f = Join-Path $script:DataDir 'share.dat'; $t = [IO.File]::ReadAllText($f); ($t -match 'SECRET' -or $t.Contains($realKey)) | Should Be $false
        Read-Share; $script:Share.Token | Should Be 'github_pat_SECRET'; $script:Share.Key | Should Be $realKey
        Clear-Share; Test-Path -LiteralPath $f | Should Be $false; Read-Share; $script:Share | Should Be $null; $script:ShareLost | Should Be $false
    }
    It '文件坏了、是别的 Windows 用户存的：说要重新连，不当成没连过' {
        $script:DataDir = Join-Path $TestDrive 'data2'; New-Item -ItemType Directory -Path $script:DataDir | Out-Null; [IO.File]::WriteAllText((Join-Path $script:DataDir 'share.dat'), '01000000abcd')
        Read-Share; $script:ShareLost | Should Be $true; Get-OtherGap (Get-Date) | Should Be '别的机器的记录要重新连一次才看得到'
    }
}
if ($script:Hub) { $script:Hub.Close() }
[MtShare]::Api = 'https://api.github.com'; [MtShare]::Forget()
