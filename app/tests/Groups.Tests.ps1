# 选总文件夹：认出里面的组、勾组、几个组一起排时的文档名。用编的名字。
. (Join-Path $PSScriptRoot '..\src\Scan.ps1')
. (Join-Path $PSScriptRoot '..\src\Laid.ps1')
. (Join-Path $PSScriptRoot '..\src\Sort.ps1')
. (Join-Path $PSScriptRoot '..\src\Groups.ps1')

$script:World = 0
# Folders below a new place. Every order gets one PSD. Ends in \ = an empty folder.
function New-Day([string]$leaf, [string[]]$paths) {
    $script:World++
    $root = Join-Path (Join-Path $TestDrive "w$($script:World)") $leaf
    [void][IO.Directory]::CreateDirectory($root)
    foreach ($p in $paths) {
        $d = Join-Path $root $p.TrimEnd('\'); [void][IO.Directory]::CreateDirectory($d)
        if (-not $p.EndsWith('\')) { [IO.File]::WriteAllText((Join-Path $d '1.psd'), 'x') }
    }
    return $root
}
$eight = '八组\GOFO-8，八组多件-100001', '八组\GOFO-18，八组多件-100002', '八组\GOFO-28，八组多件-100003'
$nine = '九组\GOFO-9，九组多件-100004', '九组\GOFO-19，九组多件-100005'
$ten = '十组\GOFO-10，十组多件-100006', '十组\GOFO-20，十组多件-100007'
$red = '红组\CBS-1，红组多件-100008', '红组\CBS-3，红组多件-100009', '红组\CBS-5，红组多件-100010'
function Labels($found) { return (@($found.Groups | ForEach-Object { $_.Label }) -join '|') }
function Lefts($found) { return (@($found.Left | ForEach-Object { "$($_.Name)：$($_.Why)" }) -join '|') }

Describe '认出总文件夹里的组' {
    It '六个组：都认出来，按组的顺序，一个单都不少' {
        $f = Find-OrderGroups (New-Day '提前打印12.28' ($red + $ten + $nine + $eight + '白组\CBS-2，白组-1' + '丁组\CBS-丁-1，混款-2'))
        Labels $f | Should Be '八组|九组|十组|丁组|白组|红组'
        $o = @(Get-GroupOrders $f); $o.Count | Should Be 12
        ($o[0..2] | ForEach-Object { $_.Number }) -join ',' | Should Be '8,18,28'
        $o[0].Group.Label | Should Be '八组'; $o[-1].Group.Label | Should Be '红组'
        @($f.Left).Count | Should Be 0
    }
    foreach ($c in @(
        @('单个组', '八组', @('GOFO-8，八组-1', 'GOFO-18，八组-2')),
        @('自己建的混合文件夹', '九组十组混合', @('GOFO-9，九组-1', 'GOFO-10，十组-2')),
        @('单里面有小图文件夹', '八组', @('GOFO-8，八组-1', 'GOFO-8，八组-1\小图')),
        @('空文件夹', '八组', @()),
        @('名字没编号的单', '杂', @('加急的单', '补一张')))) {
        It "$($c[0])：和以前一样，不当成总文件夹" { @((Find-OrderGroups (New-Day $c[1] $c[2])).Groups).Count | Should Be 0 }
    }
    It '组文件夹里另有一个装着单的文件夹：还按单个组，但要说出来' {
        $f = Find-OrderGroups (New-Day '八组' @('GOFO-8，八组-1', '晚上补的\GOFO-18，八组-2', '晚上补的\GOFO-28，八组-3'))
        @($f.Groups).Count | Should Be 0; Get-NestedOrders (Join-Path $f.Root '晚上补的') | Should Be 2; Get-NestedOrders (Join-Path $f.Root 'GOFO-8，八组-1') | Should Be 0
    }
    It '组旁边还有没放进组的单：单独列一组，放最后' {
        $f = Find-OrderGroups (New-Day '12.28' ($eight + 'GOFO-39，九组-9' + 'CBS-7，红组-9'))
        Labels $f | Should Be '八组|没放进组的单'
        (@(Get-GroupOrders $f)[-2..-1] | ForEach-Object { $_.Number }) -join ',' | Should Be '7,39'
    }
    It '组旁边有别的文件夹：说出没列的是哪个、为什么' {
        $f = Find-OrderGroups (New-Day '12.28' ($eight + '素材\' + '下午\九组\GOFO-9，九组-1' + '下午\红组\CBS-1，红组-1'))
        Labels $f | Should Be '八组'
        Lefts $f | Should Be '下午：里面还有 2 个组，要排就单独选它|素材：里面没看到单'
    }
    It '组文件夹是空的：也说出来' { Lefts (Find-OrderGroups (New-Day '12.28' ($eight + '九组\'))) | Should Be '九组：里面没看到单' }
    It '杂的文件夹很多：合成一行' {
        $f = Find-OrderGroups (New-Day '下载' ($eight + (1..9 | ForEach-Object { "杂$_\" })))
        @($f.Left).Count | Should Be 1; $f.Left[0].Name | Should Be '另外 9 个文件夹'
    }
    It '多套了一层：往里再找一层，写明在哪' {
        Labels (Find-OrderGroups (New-Day '12.28' @('下午\八组\GOFO-8，八组-1', '上午\八组\GOFO-18，八组-1', '上午\九组\GOFO-9，九组-1'))) | Should Be '上午\八组|上午\九组|下午\八组'
    }
    It '里面只有一天：直接用这一天的组' { Labels (Find-OrderGroups (New-Day '下载' ($eight | ForEach-Object { "提前打印12.28\$_" }))) | Should Be '提前打印12.28\八组' }
    It '里面有好几天：不列，要人选一天' {
        $f = Find-OrderGroups (New-Day '下载' (@($eight | ForEach-Object { "提前打印12.28\$_" }) + @($nine | ForEach-Object { "12.27\$_" })))
        @($f.Groups).Count | Should Be 0; ($f.Days -join '|') | Should Be '12.27|提前打印12.28'
    }
    It '两个组里编号一样：两个单都在，各归各的组' {
        $o = @(Get-GroupOrders (Find-OrderGroups (New-Day '12.28' @('九组\CBS-1，九组-1', '红组\CBS-1，红组-1'))))
        ($o | ForEach-Object { "$($_.Group.Label)$($_.Number)" }) -join ',' | Should Be '九组1,红组1'
    }
}

Describe '几个组一起排的文档名' {
    $today = [DateTime]'2026-12-27 10:00'
    function Name-Of([string]$root, [string[]]$pick) {
        $o = @(Get-GroupOrders (Find-OrderGroups $root))
        return Get-GroupedName $root $o @($o | Where-Object { $pick -contains "$($_.Group.Label)$($_.Number)" }) $today
    }
    # What the tool writes when just this folder is picked by hand.
    function Name-Alone([string]$dir, [int[]]$nums) {
        $fs = @(Get-GofoFolders $dir); $sel = @($fs | Where-Object { $nums -contains $_.Number })
        return "$(Get-NameGroup $dir $fs $today ([string[]]@($sel | ForEach-Object { Get-OrderGroup $_.Name } | Select-Object -Unique))) $(Get-RangeText @($fs | ForEach-Object { $_.Number }) $nums $fs)"
    }
    foreach ($leaf in '提前打印12.28', '12.28', '12.27', '提前打印12.29', '早上的') {
        It "$($leaf)：只勾一个组，和单独选那个组一模一样" {
            $r = New-Day $leaf ($eight + $red + $nine + '丙8-10\GOFO-丙-8，混款-1' + '丙8-10\GOFO-丙-10，混款-1')
            Name-Of $r @('红组1', '红组3', '红组5') | Should Be (Name-Alone "$r\红组" @(1, 3, 5))
            Name-Of $r @('八组8', '八组28') | Should Be (Name-Alone "$r\八组" @(8, 28))
            Name-Of $r @('丙8-108', '丙8-1010') | Should Be (Name-Alone "$r\丙8-10" @(8, 10))
        }
    }
    It '九组十组一起：和自己建的混合文件夹一样' {
        $r = New-Day '提前打印12.28' ($eight + $nine + $ten + $red)
        Name-Of $r @('九组9', '九组19', '十组10', '十组20') | Should Be '提前打印 九组-十组 9-20'
        $mix = New-Day '提前打印12.28\九组-十组' (($nine + $ten) | ForEach-Object { Split-Path -Leaf $_ })
        Name-Of $r @('九组9', '九组19', '十组10', '十组20') | Should Be (Name-Alone $mix @(9, 10, 19, 20))
    }
    It '今天的：不写提前打印' { Name-Of (New-Day '12.27' ($eight + $red)) @('八组8', '八组18', '八组28', '红组1', '红组3') | Should Be '八组-红组 1、3、8-28' }
    It '编号一样的两个组，只勾一边的：不会把另一边的算进来' {
        $r = New-Day '12.27' ('九组\CBS-1，九组-1', '九组\CBS-3，九组-1', '红组\CBS-1，红组-1', '红组\CBS-2，红组-1', '红组\CBS-3，红组-1')
        Name-Of $r @('红组1', '红组3', '九组3') | Should Be '九组-红组 1、3'
        Name-Of $r @('红组1', '红组2', '九组3') | Should Be '九组-红组 1-2、3'
    }
    It '单的名字没写组：用组文件夹的名字' { Name-Of (New-Day '12.27' ('红组\CBS-1，混款-1', '八组\GOFO-8，多件-1')) @('红组1', '八组8') | Should Be '八组-红组 1、8' }
    It '没放进组的单和组一起勾' { Name-Of (New-Day '提前打印12.28' ($eight + 'CBS-7，红组-9')) @('八组8', '没放进组的单7') | Should Be '提前打印 八组-红组 7、8' }
    It '多套一层的，也写提前打印' { Name-Of (New-Day '下载' (($eight + $nine) | ForEach-Object { "提前打印12.28\$_" })) @('提前打印12.28\八组8', '提前打印12.28\九组9') | Should Be '提前打印 八组-九组 8、9' }
    It '一个都没勾：空的' { Name-Of (New-Day '12.27' $eight) @() | Should Be '' }
    It '跳过的编号按组写' {
        $r = New-Day '12.27' ($eight + $red); $o = @(Get-GroupOrders (Find-OrderGroups $r))
        Get-GroupedSkips $o @($o | Where-Object { "$($_.Group.Label)$($_.Number)" -in '八组8', '八组28', '红组1', '红组5' }) | Should Be '八组 18；红组 3'
    }
}

Describe '勾一个组会勾上哪些单' {
    $g8 = @{ Label = '八组' }; $g9 = @{ Label = '九组' }
    function Order([string]$path, $g, [string]$kind = 'none', [string]$status = 'ok', [string]$twin = '', [bool]$wanted = $true) {
        return [PSCustomObject]@{ Path = $path; Group = $g; Status = $status; LaidKind = $kind; LaidTwin = $twin; Wanted = $wanted; LaidMark = $null }
    }
    foreach ($c in @(@('none', 'ok', $true), @('none', 'warn', $true), @('done', 'ok', $false), @('sent', 'ok', $false), @('again', 'ok', $true), @('part', 'ok', $true), @('none', 'error', $false), @('none', 'nonumber', $false))) {
        It "$($c[0])、$($c[1])：$($c[2])" { Test-GroupTick (Order 'a' $g8 $c[0] $c[1]) $null $false | Should Be $c[2] }
    }
    It '组没勾：什么都不勾' { Test-GroupTick (Order 'a' $g8 'none' 'ok' '' $false) $null $false | Should Be $false }
    It '和同一组的另一个单重复：不勾，跟以前一样' { Test-GroupTick (Order 'b' $g8 'twin' 'ok' 'a') (Order 'a' $g8) $false | Should Be $false }
    It '和别的组的单重复，那边没勾：这边要勾，不能漏' { Test-GroupTick (Order 'b' $g9 'twin' 'ok' 'a') (Order 'a' $g8) $false | Should Be $true }
    It '和别的组的单重复，那边也勾了：只排一个' { Test-GroupTick (Order 'b' $g9 'twin' 'ok' 'a') (Order 'a' $g8) $true | Should Be $false }
    It '和别的组的单重复，那边排过了：不勾' { Test-GroupTick (Order 'b' $g9 'twin' 'ok' 'a') (Order 'a' $g8 'done') $false | Should Be $false }
}

Describe '组那一行写什么' {
    function Row([bool]$pick, [string]$kind = 'none', [string]$status = 'ok', [bool]$sent = $false) {
        return @{ Cells = @{ pick = @{ Value = $pick } }; Tag = [PSCustomObject]@{ Status = $status; LaidKind = $kind; PsdCount = 10; Leftover = @(); MissingPsd = @(); SentNow = $sent } }
    }
    It '全勾上' { $s = Get-GroupState @((Row $true), (Row $true)); $s.Tick | Should Be 'on'; $s.Text | Should Be '勾了 2 个'; $s.Psd | Should Be 20 }
    It '排过的没勾，别的都勾了：算勾满' { $s = Get-GroupState @((Row $true), (Row $false 'done')); $s.Tick | Should Be 'on'; $s.Text | Should Be '勾了 1 个，排过 1 个' }
    It '少勾了一个：半勾' { $s = Get-GroupState @((Row $true), (Row $false)); $s.Tick | Should Be 'part'; $s.Text | Should Be '勾了 1 个' }
    It '都没勾' { $s = Get-GroupState @((Row $false), (Row $false 'sent')); $s.Tick | Should Be 'off'; $s.Text | Should Be '排过 1 个' }
    It '全排过' { (Get-GroupState @((Row $false 'done'), (Row $false 'sent'))).Text | Should Be '都排过了' }
    It '刚刚发送的算排过' { (Get-GroupState @((Row $false 'none' 'ok' $true), (Row $true))).Text | Should Be '勾了 1 个，排过 1 个' }
    It '缺 PSD、没编号的都写出来' {
        $s = Get-GroupState @((Row $true), (Row $false 'none' 'error'), (Row $false 'none' 'nonumber'))
        $s.Status | Should Be 'error'; $s.Text | Should Be '勾了 1 个，缺 PSD 1 个，没编号排不了 1 个'
    }
}

Describe '几个组一起排的先后' {
    function Laid-Order($orders) { return (@(Get-LayRows @($orders | ForEach-Object { @{ Tag = $_ } }) | ForEach-Object { ($_.Tag.Name -split '，')[0] + ($_.Tag.Name -replace '^.*，(..).*$', '$1') }) -join ' ') }
    It '选总文件夹，每个组一个文件夹：按编号，不按组；编号当数字比' {
        Laid-Order (Get-GroupOrders (Find-OrderGroups (New-Day '提前打印12.28' ($ten + $nine + $eight + '八组\GOFO-108，八组多件-1')))) | Should Be 'GOFO-8八组 GOFO-9九组 GOFO-10十组 GOFO-18八组 GOFO-19九组 GOFO-20十组 GOFO-28八组 GOFO-108八组'
    }
    It '几个组的单混在一个文件夹里：一样的先后' {
        Laid-Order (Get-GofoFolders (New-Day '九组十组混合' @('GOFO-59，九组-1', 'GOFO-49，九组-2', 'GOFO-20，十组-3', 'GOFO-50，十组-4', 'GOFO-199，九组-5'))) | Should Be 'GOFO-20十组 GOFO-49九组 GOFO-50十组 GOFO-59九组 GOFO-199九组'
    }
    It '两个组编号一样：按平时组的先后' {
        Laid-Order (Get-GroupOrders (Find-OrderGroups (New-Day '12.28' ($red + '九组\CBS-1，九组-1' + '九组\CBS-3，九组-2' + '白组\CBS-1，白组-3')))) | Should Be 'CBS-1九组 CBS-1白组 CBS-1红组 CBS-3九组 CBS-3红组 CBS-5红组'
    }
    It '没编号的：一个都不丢，放最后' {
        Laid-Order @([PSCustomObject]@{ Name = '加急，九组'; Number = $null }, [PSCustomObject]@{ Name = 'GOFO-9，九组'; Number = 9 }) | Should Be 'GOFO-9九组 加急九组'
    }
    It '只有一个，或者一个都没有' { Laid-Order @([PSCustomObject]@{ Name = 'GOFO-9，九组'; Number = 9 }) | Should Be 'GOFO-9九组'; @(Get-LayRows @()).Count | Should Be 0 }
}
